import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../models/tutor_models.dart';
import 'http_tuning_stub.dart' if (dart.library.io) 'http_tuning_io.dart';

/// Mất mạng / không tới được máy chủ → app chuyển sang chế độ offline (FR-70).
class ApiOffline implements Exception {
  final String message;

  /// true = yêu cầu chưa tới được máy chủ (an toàn để thử địa chỉ khác).
  final bool notReached;
  ApiOffline(this.message, {this.notReached = false});
  @override
  String toString() => 'ApiOffline($message)';
}

class ApiError implements Exception {
  final int status;
  final String message;
  ApiError(this.status, this.message);
  @override
  String toString() => 'ApiError($status, $message)';
}

/// Gọi backend "Einstein Brain". App KHÔNG có khóa AI và KHÔNG bao giờ nhận đáp án.
class ApiClient {
  /// [aiHeaders]: khóa AI riêng của phụ huynh (x-ai-provider, x-ai-key, x-ai-model) – gửi kèm qua HTTPS,
  /// máy chủ chỉ dùng trong yêu cầu đó, không lưu.
  ApiClient(String baseUrl, String appSecret, {Map<String, String> aiHeaders = const {}})
      : _primary = baseUrl,
        _dio = Dio(BaseOptions(
          baseUrl: baseUrl,
          // Không tới được máy chủ thì báo nhanh (≈5 giây) thay vì để bé chờ lâu.
          connectTimeout: const Duration(seconds: 4),
          sendTimeout: const Duration(seconds: 20),
          receiveTimeout: const Duration(seconds: 45),
          headers: {'x-app-secret': appSecret, ...aiHeaders},
        )) {
    tuneDio(_dio);
    // Máy chủ gửi KÈM tiếng câu đầu (owl.audio / audio) → cất vào bộ đệm giọng, Einstein nói ngay khi hiện chữ.
    _dio.interceptors.add(InterceptorsWrapper(onResponse: (r, h) {
      _takeVoice(r.data);
      h.next(r);
    }));
  }

  /// Gắn trong main.dart: (câu, byte WAV) → bộ đệm giọng của TtsService.
  static void Function(String sentence, Uint8List wav)? voiceSeed;

  static void _takeVoice(Object? data) {
    if (data is! Map) return;
    final owl = data['owl'];
    final src = owl is Map ? owl : data;
    final audio = src['audio'], text = src['audio_text'];
    if (audio is String && audio.isNotEmpty && text is String && text.isNotEmpty) {
      try {
        voiceSeed?.call(text, base64Decode(audio));
      } catch (e) {
        debugPrint('Tiếng gửi kèm lỗi: $e');
      }
      src.remove('audio'); // khỏi giữ ~100 KB trong bộ nhớ
    }
  }

  final Dio _dio;
  final String _primary;

  /// Đường cáp USB: máy tính chạy `adb reverse tcp:8090 tcp:8090` thì 127.0.0.1:8090 trên tablet
  /// chính là máy chủ trên máy tính – dùng được cả khi Wi-Fi không cho hai máy thấy nhau.
  static const usbUrl = 'http://127.0.0.1:8090';

  /// Địa chỉ đang dùng (để Góc phụ huynh hiển thị).
  String get currentBaseUrl => _dio.options.baseUrl;

  // ------------------------------------------------------------------ tiện ích
  /// Gửi yêu cầu; không tới được địa chỉ đang dùng thì thử địa chỉ còn lại (Wi-Fi ↔ cáp USB)
  /// và nhớ địa chỉ chạy được cho các lần sau.
  Future<Response> _send(Future<Response> Function() f, {int times = 2}) async {
    try {
      return await _sendOnce(f, times: times);
    } on ApiOffline catch (e) {
      if (kIsWeb || !e.notReached || _primary == usbUrl) rethrow;
      final current = _dio.options.baseUrl;
      _dio.options.baseUrl = current == usbUrl ? _primary : usbUrl;
      try {
        return await _sendOnce(f, times: 1);
      } on ApiOffline {
        _dio.options.baseUrl = current;
        rethrow;
      }
    }
  }

  /// FR-71: tự thử lại khi mạng chập chờn (chỉ lỗi kết nối – yêu cầu chưa tới máy chủ).
  /// 2 lần × 4 giây: đủ vượt một lần chập chờn mà bé không phải chờ lâu khi máy chủ tắt.
  Future<Response> _sendOnce(Future<Response> Function() f, {int times = 2}) async {
    for (var i = 0;; i++) {
      try {
        return await f();
      } on DioException catch (e) {
        final connection = e.type == DioExceptionType.connectionError ||
            e.type == DioExceptionType.connectionTimeout ||
            e.type == DioExceptionType.sendTimeout;
        if (connection && i < times - 1) {
          await Future.delayed(const Duration(milliseconds: 500));
          continue;
        }
        if (connection || e.type == DioExceptionType.unknown) {
          throw ApiOffline(e.message ?? e.type.name, notReached: true);
        }
        if (e.type == DioExceptionType.receiveTimeout) {
          throw ApiOffline(e.message ?? e.type.name); // đã tới máy chủ – không gửi lại kẻo trùng lượt
        }
        final status = e.response?.statusCode ?? 0;
        final data = e.response?.data;
        final msg = data is Map && data['detail'] != null ? data['detail'].toString() : (e.message ?? 'lỗi');
        throw ApiError(status, msg);
      }
    }
  }

  Map<String, dynamic> _map(Response r) => Map<String, dynamic>.from(r.data as Map);

  // ------------------------------------------------------------------ thiết bị
  Future<(String, String)> registerDevice() async {
    final r = await _send(() => _dio.post('/v1/device/register'));
    final m = _map(r);
    return (m['device_id'] as String, m['parent_token'] as String);
  }

  /// Bố mẹ bấm "Lưu & kiểm tra": thử khóa AI (không dùng khóa đang lưu, dùng khóa vừa nhập).
  /// Trả (ok, model, lỗi dễ hiểu).
  Future<(bool, String, String)> checkAiKey(String provider, String key) async {
    try {
      final r = await _send(() => _dio.post('/v1/ai/check',
          options: Options(
            headers: {'x-ai-provider': provider, 'x-ai-key': key, 'x-ai-model': ''},
            receiveTimeout: const Duration(seconds: 60),
          )));
      final m = r.data as Map;
      return (m['ok'] == true, '${m['model'] ?? ''}', '${m['error'] ?? ''}');
    } on ApiOffline {
      return (false, '', 'Không kết nối được máy chủ. Kiểm tra mạng rồi thử lại.');
    } catch (e) {
      return (false, '', 'Máy chủ chưa kiểm tra được khóa ($e).');
    }
  }

  Future<bool> health() async {
    try {
      final r = await _dio.get('/v1/health');
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // ------------------------------------------------------------------ phiên học
  Future<StartResult> startSession({
    Uint8List? jpeg,
    String questionText = '',
    required int grade,
    required String subject,
    required String nickname,
    String deviceId = '',
    String childId = '',
    String provider = '',
    String tier = '',
  }) async {
    final r = await _send(() {
      final form = FormData.fromMap({
        'grade': grade,
        'subject': subject,
        'child_nickname': nickname,
        'question_text': questionText,
        'device_id': deviceId,
        'child_id': childId,
        if (provider.isNotEmpty) 'provider': provider,
        if (tier.isNotEmpty) 'tier': tier,
        if (jpeg != null) 'image': MultipartFile.fromBytes(jpeg, filename: 'q.jpg'),
      });
      return _dio.post('/v1/session/start', data: form);
    });
    return StartResult.fromJson(_map(r));
  }

  Future<StartResult> selectProblem(String sessionId, int problemId) async {
    final r =
        await _send(() => _dio.post('/v1/session/select', data: {'session_id': sessionId, 'problem_id': problemId}));
    return StartResult.fromJson(_map(r));
  }

  Future<TurnResult> confirm(String sessionId) async {
    final r = await _send(() => _dio.post('/v1/session/confirm', data: {'session_id': sessionId}));
    return TurnResult.fromJson(_map(r));
  }

  Future<TurnResult> turn(String sessionId, String input, String mode) async {
    final r = await _send(
        () => _dio.post('/v1/session/turn', data: {'session_id': sessionId, 'child_input': input, 'input_mode': mode}));
    return TurnResult.fromJson(_map(r));
  }

  Future<TurnResult> scratch(String sessionId, Uint8List image) async {
    final r = await _send(() => _dio.post('/v1/session/scratch',
        data: FormData.fromMap({
          'session_id': sessionId,
          'image': MultipartFile.fromBytes(image, filename: 'nhap.png'),
        })));
    return TurnResult.fromJson(_map(r));
  }

  Future<StartResult> challenge(String sessionId) async {
    final r = await _send(() => _dio.post('/v1/session/challenge', data: {'session_id': sessionId}));
    return StartResult.fromJson(_map(r));
  }

  Future<Map<String, dynamic>> mysteryBox(int grade) async {
    final r = await _send(() => _dio.get('/v1/mystery-box', queryParameters: {'grade': grade}));
    return _map(r);
  }

  // ------------------------------------------------------------------ 📝 Luyện thi
  /// Một đề (không kèm đáp án). Đề có sẵn trong kho → tức thì; Einstein soạn mới → khoảng 20–40 giây.
  Future<Map<String, dynamic>> examNew(
      {required String deviceId, required int grade, required String subject, required String term, bool fresh = false}) async {
    final r = await _send(
        () => _dio.post('/v1/exam/new',
            data: {'device_id': deviceId, 'grade': grade, 'subject': subject, 'term': term, 'fresh': fresh},
            options: Options(receiveTimeout: const Duration(seconds: 150))),
        times: 1);
    return _map(r);
  }

  /// Nộp bài → điểm, đáp án và lời giải từng câu.
  Future<Map<String, dynamic>> examSubmit(
      {required String examId, required String deviceId, required Map<String, String> answers, required int seconds}) async {
    final r = await _send(
        () => _dio.post('/v1/exam/submit',
            data: {'exam_id': examId, 'device_id': deviceId, 'answers': answers, 'seconds': seconds},
            options: Options(receiveTimeout: const Duration(seconds: 90))),
        times: 2);
    return _map(r);
  }

  // ------------------------------------------------------------------ Góc phụ huynh
  Options _parent(String token) => Options(headers: {'x-parent-token': token});

  /// 💛 Góc tâm sự: gửi lời bé + vài câu gần nhất (máy chủ không lưu nội dung).
  /// "Gõ cửa" máy chủ (rất nhẹ): giữ kết nối mở và máy chủ luôn sẵn sàng → bé hỏi là Einstein trả lời ngay.
  Future<void> ping() async {
    try {
      await _dio.get('/v1/ping', options: Options(receiveTimeout: const Duration(seconds: 8)));
    } catch (_) {}
  }

  /// 📡 Tình trạng máy cho trang theo dõi từ xa (lỗi mạng thì thôi, lần sau gửi tiếp).
  Future<void> heartbeat(Map<String, dynamic> body) async {
    try {
      await _dio.post('/v1/telemetry/heartbeat',
          data: body, options: Options(receiveTimeout: const Duration(seconds: 10)));
    } catch (_) {}
  }

  /// 🎤 Chép lời bé nói thành chữ (máy tính bảng không có dịch vụ nhận giọng nói). Lỗi → null.
  Future<String?> stt(Uint8List audio, {String lang = 'vi', String filename = 'speech.wav'}) async {
    try {
      final r = await _dio.post<Map<String, dynamic>>(
        '/v1/stt',
        data: FormData.fromMap({
          'lang': lang,
          'audio': MultipartFile.fromBytes(audio, filename: filename),
        }),
        options: Options(receiveTimeout: const Duration(seconds: 25), sendTimeout: const Duration(seconds: 20)),
      );
      return (r.data?['text'] as String?)?.trim();
    } catch (e) {
      debugPrint('STT máy chủ lỗi: $e');
      return null;
    }
  }

  /// Giọng Einstein tự nhiên (Piper vais1000) do máy chủ đọc một câu → byte WAV; lỗi/mất mạng → null.
  /// Không thử lại: app sẽ tự tạo giọng trên máy.
  Future<Uint8List?> tts(String text, {double speed = 1.0, double pitch = 1.0, String voice = 'f'}) async {
    try {
      final r = await _dio.post<List<int>>(
        '/v1/tts',
        data: {'text': text, 'speed': speed, 'pitch': pitch, 'voice': voice},
        options: Options(responseType: ResponseType.bytes, receiveTimeout: const Duration(seconds: 12)),
      );
      final b = r.data;
      return b == null || b.length < 100 ? null : Uint8List.fromList(b);
    } catch (_) {
      return null;
    }
  }

  Future<FriendReply> friendChat({
    required String message,
    required List<Map<String, String>> history,
    String mood = '',
    String nickname = 'bạn',
    int grade = 1,
    String deviceId = '',
    String childId = '',
    String provider = '',
    String tier = '',
  }) async {
    final r = await _send(() => _dio.post('/v1/friend/chat', data: {
          'message': message,
          'history': history,
          'mood': mood,
          'nickname': nickname,
          'grade': grade,
          'device_id': deviceId,
          'child_id': childId,
          if (provider.isNotEmpty) 'provider': provider,
          if (tier.isNotEmpty) 'tier': tier,
        }));
    return FriendReply.fromJson(_map(r));
  }

  Future<ParentReport> parentReport(String deviceId, String childId, String token, {String period = 'day'}) async {
    final r = await _send(() => _dio.get('/v1/parent/report',
        queryParameters: {'device_id': deviceId, 'child_id': childId, 'period': period}, options: _parent(token)));
    return ParentReport.fromJson(_map(r));
  }

  Future<Map<String, dynamic>> parentAnswer(String sessionId, String token) async {
    final r = await _send(
        () => _dio.get('/v1/parent/answer', queryParameters: {'session_id': sessionId}, options: _parent(token)));
    return _map(r);
  }

  Future<void> deleteChild(String deviceId, String childId, String token) async {
    await _send(() => _dio.delete('/v1/parent/child',
        queryParameters: {'device_id': deviceId, 'child_id': childId}, options: _parent(token)));
  }
}
