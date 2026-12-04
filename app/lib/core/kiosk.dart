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

  /// Mở Cài đặt Android (bỏ ghim trước – lúc ghim thì không mở được app khác).
  static Future<void> openSettings() async {
    await unlock();
    await _call('openSettings');
  }

  /// Chọn ứng dụng màn hình chính (đặt / bỏ Albert Einstein làm màn hình chính).
  static Future<void> openHomeSettings() async {
    await unlock();
    await _call('openHomeSettings');
  }
}
