import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

/// Giữ kết nối tới máy chủ lâu hơn (mặc định 15 giây): mạng nhà tới máy chủ cloud có lúc "bắt tay" TLS
/// mất tới 5 giây, giữ sẵn kết nối thì câu hỏi sau gửi đi ngay.
void tuneDio(Dio dio) {
  dio.httpClientAdapter = IOHttpClientAdapter(
    createHttpClient: () => HttpClient()
      ..idleTimeout = const Duration(minutes: 3)
      ..maxConnectionsPerHost = 6
      ..connectionTimeout = const Duration(seconds: 6),
  );
}
