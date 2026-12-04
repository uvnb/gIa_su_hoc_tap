import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'kiosk.dart';

enum UpdatePhase { idle, checking, upToDate, downloading, ready, error }

class UpdateState {
  final UpdatePhase phase;
  final int latest; // số bản mới nhất trên GitHub (0 = chưa biết)
  final double progress; // 0..1 khi đang tải
  final String message;
  const UpdateState({this.phase = UpdatePhase.idle, this.latest = 0, this.progress = 0, this.message = ''});

  /// Câu ngắn cho Góc phụ huynh / trang theo dõi.
  String get label => switch (phase) {
        UpdatePhase.idle => 'Chưa kiểm tra',
        UpdatePhase.checking => 'Đang kiểm tra bản mới…',
        UpdatePhase.upToDate => 'Đang dùng bản mới nhất',
        UpdatePhase.downloading => 'Đang tải bản #$latest (${(progress * 100).round()}%)',
        UpdatePhase.ready => 'Bản #$latest đã tải xong – sẵn sàng cập nhật',
        UpdatePhase.error => 'Lỗi: $message',
      };
}

/// ⬆️ Cập nhật app từ xa (không cần cáp): CI phát hành cu-to-mo.apk + version.json ({build, sha256, size}).
/// App tự kiểm tra (1 phút sau khi mở, rồi 6 giờ một lần), tải dần từng phần 4 MB (tạm ngừng khi bé đang học –
/// không giành mạng với Einstein), kiểm tra SHA-256, rồi báo trong Góc phụ huynh. Bố mẹ bấm "Cập nhật" →
/// Android hỏi "Cài đặt?" → cài đè (cùng khóa ký cố định → giữ nguyên hồ sơ bé).
class Updater extends StateNotifier<UpdateState> {
  Updater() : super(const UpdateState()) {
    _boot();
  }

  /// Số bản đang chạy (CI truyền --dart-define=BUILD_NUMBER=<số lần build>). 0 = bản chạy thử → không cập nhật.
  static const currentBuild = int.fromEnvironment('BUILD_NUMBER');
  static const _base = 'https://github.com/uvnb/gIa_su_hoc_tap/releases/download/latest-apk';

  /// true khi bé đang dùng (Einstein vừa nói…) → tạm ngừng tải. Gắn trong main.dart.
  static bool Function() isBusy = () => false;

  final _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 90),
    followRedirects: true,
  ));
  Timer? _timer;
  bool _busy = false;

  bool get enabled => Kiosk.supported && currentBuild > 0;

  void _boot() {
    if (!enabled) return;
    Future.delayed(const Duration(seconds: 60), check);
    _timer = Timer.periodic(const Duration(hours: 6), (_) => check());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> check() async {
    if (!enabled || _busy || state.phase == UpdatePhase.ready) return;
    _busy = true;
    try {
      state = UpdateState(phase: UpdatePhase.checking, latest: state.latest);
      final dir = await Kiosk.updatesDir();
      if (dir == null) throw 'không có chỗ lưu bản cập nhật';
      _cleanup(dir);
      final r = await _dio.get<String>('$_base/version.json', options: Options(responseType: ResponseType.plain));
      final v = jsonDecode(r.data ?? '{}') as Map;
      final build = (v['build'] as num?)?.toInt() ?? 0;
      final sha = '${v['sha256'] ?? ''}';
      final size = (v['size'] as num?)?.toInt() ?? 0;
      if (build <= currentBuild || sha.length != 64 || size <= 0) {
        state = UpdateState(phase: UpdatePhase.upToDate, latest: build);
        return;
      }
      final file = File('$dir/app-$build.apk');
      if (!(file.existsSync() && file.lengthSync() == size)) await _download(file, size, build);
      state = UpdateState(phase: UpdatePhase.downloading, latest: build, progress: 1, message: 'kiểm tra tệp');
      if (await _sha256(file.path) != sha) {
        file.deleteSync();
        throw 'tệp tải về bị hỏng, sẽ tải lại';
      }
      state = UpdateState(phase: UpdatePhase.ready, latest: build, progress: 1);
      debugPrint('Cập nhật: bản #$build đã tải xong, chờ bố mẹ bấm cài');
    } catch (e) {
      debugPrint('Cập nhật lỗi: $e');
      state = UpdateState(phase: UpdatePhase.error, latest: state.latest, message: '$e'.split('\n').first);
    } finally {
      _busy = false;
    }
  }

  Future<void> _download(File file, int size, int build) async {
    const chunk = 4 << 20;
    var have = file.existsSync() ? file.lengthSync() : 0;
    if (have > size) {
      file.deleteSync();
      have = 0;
    }
    while (have < size) {
      while (isBusy()) {
        await Future.delayed(const Duration(seconds: 15)); // bé đang học → nhường mạng cho Einstein
      }
      final end = math.min(have + chunk, size) - 1;
      final r = await _dio.get<List<int>>('$_base/cu-to-mo.apk',
          options: Options(responseType: ResponseType.bytes, headers: {'range': 'bytes=$have-$end'}));
      final bytes = r.data ?? const <int>[];
      if (bytes.isEmpty) throw 'tải bị gián đoạn';
      if (r.statusCode == 200) {
        // máy chủ bỏ qua "range" → trả cả tệp
        file.writeAsBytesSync(bytes, flush: true);
        have = bytes.length;
      } else {
        file.writeAsBytesSync(bytes, mode: FileMode.append, flush: true);
        have += bytes.length;
      }
      state = UpdateState(phase: UpdatePhase.downloading, latest: build, progress: math.min(1, have / size));
    }
  }

  /// SHA-256 của tệp (luồng riêng – không làm giật giao diện trên máy yếu).
  static Future<String> _sha256(String path) =>
      Isolate.run(() async => (await sha256.bind(File(path).openRead()).first).toString());

  void _cleanup(String dir) {
    try {
      for (final f in Directory(dir).listSync().whereType<File>()) {
        final m = RegExp(r'app-(\d+)\.apk$').firstMatch(f.path);
        if (m == null || int.parse(m.group(1)!) <= currentBuild) f.deleteSync();
      }
    } catch (_) {}
  }

  /// Bố mẹ bấm "Cập nhật": trả null nếu đã mở trình cài đặt, hoặc câu hướng dẫn nếu cần làm thêm.
  Future<String?> install() async {
    if (state.phase != UpdatePhase.ready) return 'Chưa có bản mới đã tải xong.';
    if (!await Kiosk.canInstall()) {
      await Kiosk.openInstallPermission();
      return 'Bật "Cho phép từ nguồn này" cho Albert Einstein, rồi quay lại bấm Cập nhật lần nữa nhé.';
    }
    final dir = await Kiosk.updatesDir();
    final ok = await Kiosk.installApk('$dir/app-${state.latest}.apk');
    return ok ? null : 'Không mở được trình cài đặt của Android.';
  }
}

final updaterProvider = StateNotifierProvider<Updater, UpdateState>((ref) => Updater());
