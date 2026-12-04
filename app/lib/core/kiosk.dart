import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 🔒 Khóa máy chỉ dùng Albert Einstein: app là màn hình chính của máy (bật máy / bấm Home là vào app)
/// + "Ghim ứng dụng" của Android (bé không kéo được thanh thông báo, không chuyển sang app khác).
/// Thoát ghim: Góc phụ huynh (mã PIN), hoặc giữ Quay lại + Tổng quan rồi vẽ hình mở khóa của máy.
/// Kênh native: MainActivity.kt (tool/patch_android.py).
class Kiosk {
  static const _ch = MethodChannel('vn.dmtlab/kiosk');
  static DateTime _lastAsk = DateTime.fromMillisecondsSinceEpoch(0);

  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<bool> _call(String method) async {
    if (!supported) return false;
    try {
      return (await _ch.invokeMethod<bool>(method)) ?? false;
    } catch (e) {
      debugPrint('Khóa máy ($method): $e');
      return false;
    }
  }

  static Future<bool> isLocked() => _call('isLocked');
  static Future<bool> isHome() => _call('isHome');

  /// Ghim app. Lần đầu sau khi bật máy Android có thể hỏi "Ghim ứng dụng?" – bố mẹ bấm "Đã hiểu".
  /// Không hỏi lại trong 20 giây (tránh hỏi dồn).
  static Future<void> lock() async {
    if (await isLocked()) return;
    if (DateTime.now().difference(_lastAsk) < const Duration(seconds: 20)) return;
    _lastAsk = DateTime.now();
    await _call('lock');
  }

  static Future<void> unlock() => _call('unlock');

  /// 📝 Đang làm bài thi: giữ màn hình luôn sáng (bé đọc bài lâu không chạm vẫn không tắt màn).
  static Future<void> keepScreenOn(bool on) async {
    if (!supported) return;
    try {
      await _ch.invokeMethod<bool>('keepOn', {'on': on});
    } catch (e) {
      debugPrint('Giữ màn hình sáng: $e');
    }
  }

  /// Mở Cài đặt Android (bỏ ghim trước – lúc ghim thì không mở được app khác).
  static Future<void> openSettings() async {
    await unlock();
    await _call('openSettings');
  }

  /// Pin (%) và đang sạc – cho trang theo dõi từ xa. Lỗi → null.
  static Future<({int level, bool charging})?> battery() async {
    if (!supported) return null;
    try {
      final m = await _ch.invokeMapMethod<String, dynamic>('battery');
      if (m == null) return null;
      return (level: (m['level'] as num?)?.toInt() ?? -1, charging: m['charging'] == true);
    } catch (_) {
      return null;
    }
  }

  /// Thư mục chứa bản cập nhật tải về (files/updates – chia sẻ cho trình cài đặt qua FileProvider).
  static Future<String?> updatesDir() async {
    if (!supported) return null;
    try {
      return await _ch.invokeMethod<String>('updatesDir');
    } catch (_) {
      return null;
    }
  }

  /// Android đã cho phép app này cài bản cập nhật chưa ("Cài ứng dụng không rõ nguồn" – bật một lần).
  static Future<bool> canInstall() => _call('canInstall');

  /// Mở trang cho phép cài bản cập nhật (bỏ ghim trước).
  static Future<void> openInstallPermission() => _call('openInstallPermission');

  /// Mở trình cài đặt của Android cho tệp APK (bỏ ghim trước) – Android hỏi bố mẹ "Cài đặt?".
  static Future<bool> installApk(String path) async {
    if (!supported) return false;
    try {
      return (await _ch.invokeMethod<bool>('installApk', {'path': path})) ?? false;
    } catch (e) {
      debugPrint('Cài bản cập nhật: $e');
      return false;
    }
  }

  /// Chọn ứng dụng màn hình chính (đặt / bỏ Albert Einstein làm màn hình chính).
  static Future<void> openHomeSettings() async {
    await unlock();
    await _call('openHomeSettings');
  }
}
