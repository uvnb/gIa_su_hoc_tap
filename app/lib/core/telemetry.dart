import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_router.dart';
import 'kiosk.dart';
import 'metrics.dart';
import 'providers.dart';
import 'updater.dart';

/// 📡 Gửi TÌNH TRẠNG MÁY lên máy chủ mỗi phút khi app đang mở (và một lần khi tắt màn hình) → trang theo dõi
/// từ xa của bố mẹ (/monitor). Chỉ: phiên bản, pin, có ghim không, đang ở trang nào, tốc độ, lỗi.
/// KHÔNG gửi nội dung học, câu hỏi, ảnh hay giọng nói của bé.
class Telemetry with WidgetsBindingObserver {
  Telemetry(this._ref) {
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  final Ref _ref;
  final _clock = Stopwatch()..start();
  Timer? _timer;

  void _start() {
    _timer?.cancel();
    unawaited(_send(true));
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => unawaited(_send(true)));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _start();
    } else if (state == AppLifecycleState.paused) {
      _timer?.cancel();
      _timer = null;
      unawaited(_send(false));
    }
  }

  String _screen() {
    try {
      final cfg = _ref.read(routerProvider).routerDelegate.currentConfiguration;
      return cfg.isEmpty ? '' : cfg.last.matchedLocation;
    } catch (_) {
      return '';
    }
  }

  Future<void> _send(bool foreground) async {
    try {
      final id = await _ref.read(deviceServiceProvider).ensureRegistered();
      if (id == null) return;
      final bat = await Kiosk.battery();
      final upd = _ref.read(updaterProvider);
      await _ref.read(apiProvider).heartbeat({
        'device_id': id,
        'build': Updater.currentBuild,
        'battery': bat?.level ?? -1,
        'charging': bat?.charging ?? false,
        'pinned': await Kiosk.isLocked(),
        'foreground': foreground,
        'screen': _screen(),
        'uptime_s': _clock.elapsed.inSeconds,
        'update': upd.phase == UpdatePhase.idle ? '' : upd.label,
        'perf': Metrics.medians(),
        'errors': Metrics.takeErrors(),
      });
    } catch (_) {}
  }
}

final telemetryProvider = Provider<Telemetry>((ref) => Telemetry(ref));
