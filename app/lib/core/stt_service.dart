import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'metrics.dart';

/// Nhận dạng giọng nói tiếng Việt (mục 12.1). Không giữ micro mở liên tục (tiết kiệm pin).
///
/// Trên Android: LUÔN tự ghi âm lúc bé giữ nút, thả tay thì nhờ máy chủ chép lời ([cloud], [cloudMode]) –
/// không phụ thuộc ứng dụng Google / tài khoản Google (tắt app Google, xóa tài khoản → dịch vụ nhận giọng nói
/// của máy hỏng, bé "không nói được"). Ghi AAC nén (nhẹ ~8 lần WAV → gửi nhanh). Âm thanh không lưu lại.
/// Bản web (thử trên trình duyệt) vẫn dùng nhận giọng nói của trình duyệt.
class SttService {
  final _stt = SpeechToText();
  bool _ready = false;
  // Android dùng dạng vi_VN; trình duyệt (bản web chạy thử) cần dạng BCP-47 vi-VN.
  String _localeId = kIsWeb ? 'vi-VN' : 'vi_VN';
  String _enLocaleId = kIsWeb ? 'en-US' : 'en_US'; // đảo Tiếng Anh
  final level = ValueNotifier<double>(0); // âm lượng – vẽ sóng âm
  final listening = ValueNotifier<bool>(false);
  String? lastError;

  /// Đang chờ máy chủ chép lời (sau khi bé thả nút) – nút micro hiện "Einstein đang nghe…".
  final transcribing = ValueNotifier<bool>(false);

  /// true = máy không có dịch vụ nhận giọng nói → ghi âm + máy chủ chép lời.
  bool cloudMode = false;

  /// Máy chủ chép lời (gắn trong main.dart): (âm thanh, 'vi' | 'en', tên file .m4a/.wav) → chữ, lỗi → null.
  Future<String?> Function(Uint8List audio, String lang, String filename)? cloud;

  bool get ready => _ready;

  Future<bool> init() async {
    if (_ready) return true;
    if (!kIsWeb && cloud != null) {
      cloudMode = true;
      _ready = true;
      return true;
    }
    try {
      _ready = await _stt.initialize(
        onError: (SpeechRecognitionError e) {
          lastError = e.errorMsg;
          listening.value = false;
        },
        onStatus: (s) => listening.value = s == 'listening',
      );
      if (_ready) {
        final locales = await _stt.locales();
        final vi = locales.where((l) => l.localeId.toLowerCase().startsWith('vi'));
        if (vi.isNotEmpty && !kIsWeb) _localeId = vi.first.localeId;
        final en = locales.where((l) => l.localeId.toLowerCase().replaceAll('-', '_').startsWith('en_us'));
        final anyEn = locales.where((l) => l.localeId.toLowerCase().startsWith('en'));
        if (!kIsWeb && (en.isNotEmpty || anyEn.isNotEmpty)) {
          _enLocaleId = (en.isNotEmpty ? en.first : anyEn.first).localeId;
        }
      }
    } catch (e) {
      debugPrint('STT init lỗi: $e');
      _ready = false;
    }
    if (!_ready && !kIsWeb && cloud != null) {
      cloudMode = true;
      _ready = true;
      debugPrint('STT: máy không có dịch vụ nhận giọng nói → ghi âm, máy chủ chép lời');
    }
    return _ready;
  }

  /// Bắt đầu nghe. onResult(text, isFinal) được gọi liên tục khi có chữ mới.
  /// [english] = nghe tiếng Anh (đảo Tiếng Anh).
  Future<void> listen(void Function(String text, bool isFinal) onResult, {bool english = false}) async {
    if (!await init()) return;
    lastError = null;
    if (cloudMode) {
      await _startRecording(onResult, english);
      return;
    }
    await _stt.listen(
      localeId: english ? _enLocaleId : _localeId,
      listenFor: const Duration(seconds: 20),
      pauseFor: const Duration(seconds: 4),
      onSoundLevelChange: (l) => level.value = l,
      listenOptions: SpeechListenOptions(
        partialResults: true,
        cancelOnError: true,
        listenMode: ListenMode.dictation,
      ),
      onResult: (r) => onResult(r.recognizedWords, r.finalResult),
    );
    listening.value = true;
  }

  Future<void> stop() async {
    if (cloudMode) return _finishRecording(send: true);
    await _stt.stop();
    listening.value = false;
    level.value = 0;
  }

  Future<void> cancel() async {
    if (cloudMode) return _finishRecording(send: false);
    await _stt.cancel();
    listening.value = false;
    level.value = 0;
  }

  // ------------------------------------------------------------------ ghi âm + máy chủ chép lời
  AudioRecorder? _rec;
  StreamSubscription<Amplitude>? _amp;
  String? _recPath;
  bool _recEnglish = false;
  void Function(String, bool)? _onResult;
  Timer? _maxTimer;
  bool _starting = false; // đang mở micro
  double _peak = -160; // tiếng to nhất trong lần ghi (dBFS) – quá nhỏ = bé chưa nói gì
  final _recClock = Stopwatch();
  String _recExt = 'm4a';
  static bool _aacBroken = false; // máy không ghi được AAC → dùng WAV
  bool? _stopWhenStarted; // bé thả tay trước khi micro mở xong → dừng (true = vẫn gửi chép lời)

  Future<void> _startRecording(void Function(String, bool) onResult, bool english) async {
    _onResult = onResult;
    _recEnglish = english;
    _starting = true;
    _stopWhenStarted = null;
    try {
      final rec = _rec ??= AudioRecorder();
      final dir = await getTemporaryDirectory();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      String path;
      // AAC 16 kHz mono 32 kbps (~4 KB/giây – gửi nhanh); máy không ghi được AAC → WAV 16 kHz (32 KB/giây).
      try {
        if (_aacBroken) throw StateError('aac');
        path = '${dir.path}/stt_$stamp.m4a';
        await rec.start(
          const RecordConfig(
            encoder: AudioEncoder.aacLc,
            sampleRate: 16000,
            bitRate: 32000,
            numChannels: 1,
            androidConfig:
                AndroidRecordConfig(useLegacy: true, manageBluetooth: false, audioSource: AndroidAudioSource.mic),
          ),
          path: path,
        );
        _recExt = 'm4a';
      } catch (e) {
        if (!_aacBroken) debugPrint('Ghi AAC lỗi ($e) → dùng WAV');
        _aacBroken = true;
        path = '${dir.path}/stt_$stamp.wav';
        await rec.start(
          const RecordConfig(
            encoder: AudioEncoder.wav,
            sampleRate: 16000,
            numChannels: 1,
            androidConfig: AndroidRecordConfig(manageBluetooth: false, audioSource: AndroidAudioSource.mic),
          ),
          path: path,
        );
        _recExt = 'wav';
      }
      _peak = -160;
      _recClock
        ..reset()
        ..start();
      _recPath = path;
      await _amp?.cancel();
      _amp = rec
          .onAmplitudeChanged(const Duration(milliseconds: 120))
          .listen((a) {
        if (a.current > _peak) _peak = a.current;
        level.value = ((a.current + 50) / 5).clamp(0.0, 10.0).toDouble();
      });
      listening.value = true;
      _maxTimer?.cancel();
      _maxTimer = Timer(const Duration(seconds: 20), () => _finishRecording(send: true)); // tối đa 20 giây
      _starting = false;
      final pending = _stopWhenStarted;
      if (pending != null) await _finishRecording(send: pending);
    } catch (e) {
      _starting = false;
      debugPrint('Ghi âm (nhận giọng nói) lỗi: $e');
      lastError = '$e';
      listening.value = false;
      _onResult = null;
      onResult('', true);
    }
  }

  Future<void> _finishRecording({required bool send}) async {
    if (_starting) {
      _stopWhenStarted = send; // micro chưa mở xong – dừng ngay khi mở xong
      return;
    }
    _maxTimer?.cancel();
    final rec = _rec, path = _recPath, cb = _onResult;
    _recPath = null;
    _onResult = null;
    await _amp?.cancel();
    _amp = null;
    listening.value = false;
    level.value = 0;
    if (rec == null || path == null) return;
    try {
      await rec.stop();
    } catch (_) {}
    final f = File(path);
    Uint8List? bytes;
    if (send && cb != null) {
      try {
        bytes = await f.readAsBytes();
      } catch (_) {}
    }
    try {
      if (f.existsSync()) f.deleteSync(); // không giữ lại giọng của bé
    } catch (_) {}
    final heldMs = _recClock.elapsedMilliseconds;
    _recClock.stop();
    if (!send || cb == null) return;
    if (bytes == null || bytes.length < 600 || heldMs < 350) {
      cb('', true); // chưa tới ~0,35 giây – bé chưa nói gì
      return;
    }
    if (_peak < -45) {
      // cả đoạn gần như im lặng → khỏi gửi (máy chủ hay "bịa" chữ khi không nghe thấy gì)
      debugPrint('STT: im lặng (to nhất ${_peak.toStringAsFixed(0)} dB, $heldMs ms) → không gửi');
      cb('', true);
      return;
    }
    transcribing.value = true;
    String? text;
    final sw = Stopwatch()..start();
    try {
      text = await cloud?.call(bytes, _recEnglish ? 'en' : 'vi', 'speech.$_recExt');
    } finally {
      transcribing.value = false;
    }
    debugPrint('STT: ${bytes.length ~/ 1024} KB ($heldMs ms ghi, $_recExt) → "${text ?? '(lỗi)'}" sau ${sw.elapsedMilliseconds} ms');
    if (text != null) Metrics.add('stt', sw.elapsedMilliseconds);
    cb(text ?? '', true);
  }
}
