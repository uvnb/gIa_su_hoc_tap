import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_router.dart';
import 'core/api_client.dart';
import 'core/common_phrases.g.dart';
import 'core/kiosk.dart';
import 'core/metrics.dart';
import 'core/telemetry.dart';
import 'core/updater.dart';
import 'features/exam/exam_service.dart';
import 'core/local_store.dart';
import 'core/music_service.dart';
import 'core/parent_voice_service.dart';
import 'core/providers.dart';
import 'core/sound_service.dart';
import 'core/tts_service.dart';
import 'theme/app_theme.dart';
import 'theme/portal_transition.dart';
import 'widgets/space/space_art.dart';
import 'widgets/parent_voice_banner.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Bố cục ngang là chính (màn 1280×800, trẻ cầm ngang).
  await SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

  final store = LocalStore();
  await store.init();
  final settings = store.settings();

  final tts = TtsService();
  final sound = SoundService()..enabled = settings.soundEffects;
  // Không chờ TTS/âm thanh để mở app nhanh (NFR-01 < 3 giây). Lỗi ở đây không được làm dừng app.
  tts
      .init(
          rate: settings.ttsRate, pitch: settings.ttsPitch, voice: settings.voiceName, neuralVoice: settings.neuralVoice)
      .catchError((Object e) => debugPrint('TTS: $e'));
  sound.init().catchError((Object e) => debugPrint('Âm thanh: $e'));
  final music = MusicService()..enabled = settings.gameMusic;
  music.init().catchError((Object e) => debugPrint('Nhạc: $e'));
  // Einstein nói → nhạc nền nhỏ lại cho bé nghe rõ.
  tts.speaking.addListener(() => music.duck(tts.speaking.value));
  final parentVoice = ParentVoiceService(store, tts, music);
  ApiClient.voiceSeed = tts.seed; // tiếng câu đầu gửi kèm câu trả lời → phát ngay
  // Bắt mọi lỗi → trang theo dõi từ xa (chỉ dòng lỗi, không có nội dung học)
  FlutterError.onError = (d) {
    FlutterError.presentError(d);
    Metrics.error(d.exception);
  };
  PlatformDispatcher.instance.onError = (e, st) {
    Metrics.error(e);
    return true;
  };
  // Bé đang học (Einstein vừa nói trong 60 giây) → tạm ngừng tải bản cập nhật, khỏi giành mạng
  Updater.isBusy = () =>
      ExamService.inExam || DateTime.now().difference(tts.lastSayAt) < const Duration(seconds: 60);
  // Tạo sẵn giọng cho các câu cố định (chạy nền khi app đã mở xong) → lần sau Einstein nói là phát ngay,
  // chữ và tiếng ra cùng lúc. Đổi giọng trong Góc phụ huynh thì tự tạo lại.
  tts.warmPhrases = [
    ...kCommonPhrases,
    for (final p in voyagePlanets) '${p.name}! ${p.fact}',
    for (final c in store.profiles()) 'Chào ${c.nickname}! Hôm nay mình học gì nào?',
  ];
  Future.delayed(const Duration(seconds: 8), tts.warmUp);

  // 🔒 Khóa máy cho bé: ghim app khi mở và mỗi lần quay lại app (bố mẹ tắt trong Góc phụ huynh).
  if (settings.kioskMode) Future.delayed(const Duration(seconds: 3), Kiosk.lock);
  _lifecycle = AppLifecycleListener(onResume: () {
    if (store.settings().kioskMode) Future.delayed(const Duration(milliseconds: 800), Kiosk.lock);
  });

  runApp(ProviderScope(
    overrides: [
      localStoreProvider.overrideWithValue(store),
      ttsProvider.overrideWithValue(tts),
      soundProvider.overrideWithValue(sound),
      musicProvider.overrideWithValue(music),
      parentVoiceProvider.overrideWithValue(parentVoice),
    ],
    child: const CuToMoApp(),
  ));
}

// giữ tham chiếu để bộ nghe vòng đời app không bị thu hồi
// ignore: unused_element
AppLifecycleListener? _lifecycle;

class CuToMoApp extends ConsumerWidget {
  const CuToMoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    // Giọng Einstein tự nhiên: xin máy chủ đọc từng câu (luôn dùng địa chỉ máy chủ đang chọn).
    ref.read(ttsProvider).cloud =
        (text, speed, pitch, voice) => ref.read(apiProvider).tts(text, speed: speed, pitch: pitch, voice: voice);
    // Micro "Giữ để nói": ghi âm rồi máy chủ chép lời – không phụ thuộc ứng dụng / tài khoản Google.
    ref.read(sttProvider).cloud =
        (audio, lang, filename) => ref.read(apiProvider).stt(audio, lang: lang, filename: filename);
    ref.read(warmerProvider); // giữ kết nối máy chủ luôn sẵn sàng
    ref.read(updaterProvider); // ⬆️ tự kiểm tra + tải bản mới (bố mẹ bấm cài trong Góc phụ huynh)
    ref.read(telemetryProvider); // 📡 tình trạng máy cho trang theo dõi từ xa
    SpaceArt.load(); // ảnh vũ trụ (giải mã nền) cho trang chủ & các trang nền sao
    return MaterialApp.router(
      title: 'Albert Einstein',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      routerConfig: router,
      // Chữ to sẵn; không cho cỡ chữ hệ thống phóng quá lớn làm vỡ bố cục.
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: mq.textScaler.clamp(minScaleFactor: 1.0, maxScaleFactor: 1.15)),
          // Băng "💌 Lời nhắn của bố mẹ" nổi trên mọi màn khi đang phát ghi âm của bố mẹ.
          // Ghi chỗ chạm cuối cùng → tâm hiệu ứng "cổng không gian" khi mở trang mới.
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (e) => TapTracker.record(e.position),
            child: Stack(children: [child!, const ParentVoiceBanner()]),
          ),
        );
      },
    );
  }
}
