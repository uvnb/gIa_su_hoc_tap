import 'dart:async';

import 'package:flutter/widgets.dart';

import 'api_client.dart';

/// Giữ đường tới máy chủ luôn "ấm" khi app đang mở: gõ cửa máy chủ ngay lúc mở app / quay lại app,
/// rồi 45 giây một lần. Nhờ vậy câu hỏi của bé không phải chờ bắt tay kết nối (có lúc tới 5 giây)
/// và máy chủ cloud không phải khởi động lại từ đầu.
class ConnectionWarmer with WidgetsBindingObserver {
  ConnectionWarmer(this._api) {
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  final ApiClient Function() _api;
  Timer? _timer;

  void _start() {
    _timer?.cancel();
    unawaited(_api().ping());
    _timer = Timer.periodic(const Duration(seconds: 45), (_) => unawaited(_api().ping()));
  }

  /// Gọi khi bé sắp hỏi Einstein (mở màn hình học, Góc tâm sự…).
  void nudge() => unawaited(_api().ping());

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _start();
    } else if (state == AppLifecycleState.paused) {
      _timer?.cancel();
      _timer = null;
    }
  }
}
