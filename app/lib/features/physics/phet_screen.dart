import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/providers.dart';
import '../../theme/app_theme.dart';
import 'phet_sims.dart';

/// 🔬 Chạy một mô phỏng PhET (HTML5, tiếng Việt) NGAY TRÊN MÁY – file nằm trong app, không cần mạng.
/// Chặn mọi đường dẫn ra Internet (bé không lạc sang trang web khác).
class PhetScreen extends ConsumerStatefulWidget {
  const PhetScreen({super.key, required this.simId});
  final String simId;

  @override
  ConsumerState<PhetScreen> createState() => _PhetScreenState();
}

class _PhetScreenState extends ConsumerState<PhetScreen> {
  WebViewController? _web;
  bool _loading = true;
  bool _triedPlain = false;
  late final StudyTimer _timer;

  PhetSim get _sim => phetSims.firstWhere((s) => s.id == widget.simId, orElse: () => phetSims.first);

  @override
  void initState() {
    super.initState();
    _timer = ref.read(studyTimerProvider.notifier);
    _timer.enter(); // thời gian làm thí nghiệm tính là thời gian học
    if (!kIsWeb) {
      _web = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.black)
        ..setNavigationDelegate(NavigationDelegate(
          onPageFinished: (_) {
            if (!mounted || !_loading) return;
            setState(() => _loading = false);
            ref.read(ttsProvider).say(_sim.say); // mở xong mới hướng dẫn cách chơi
          },
          // máy không mở được kiểu có tham số → mở file thường (vẫn chạy, chỉ chậm hơn)
          onWebResourceError: (e) {
            if (_triedPlain || !(e.isForMainFrame ?? true)) return;
            _triedPlain = true;
            _web?.loadFlutterAsset(_sim.asset);
          },
          // chỉ cho chạy file trong app; link ra web (Giới thiệu PhET…) bị chặn
          onNavigationRequest: (r) => r.url.startsWith('file:') || r.url.startsWith('about:') || r.url.startsWith('data:')
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
        ))
        // screens=1: chỉ dựng màn đầu tiên (máy yếu dựng mọi màn mất ~18 giây) và vào thẳng thí nghiệm,
        // không qua trang chọn màn; allowLinks=false: tắt link ra Internet trong mô phỏng.
        ..loadRequest(Uri.parse('file:///android_asset/flutter_assets/${_sim.asset}?screens=1&allowLinks=false'));
    }
    WidgetsBinding.instance.addPostFrameCallback(
        (_) => ref.read(ttsProvider).say('${_sim.title}! Phòng thí nghiệm đang mở, bạn chờ Einstein một chút nhé!'));
  }

  @override
  void dispose() {
    _timer.leave();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final web = _web;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(children: [
          Container(
            height: 54,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            color: const Color(0xFF12153A),
            child: Row(children: [
              TextButton(
                onPressed: () => context.canPop() ? context.pop() : context.go('/physics'),
                style: TextButton.styleFrom(backgroundColor: Colors.white, minimumSize: const Size(90, 42)),
                child: Text('← Về', style: bodyStyle(20, AppColors.ink, FontWeight.w800)),
              ),
              const SizedBox(width: 12),
              Text('${_sim.emoji} ${_sim.title}', style: titleStyle(24, Colors.white)),
              const Spacer(),
              IconButton(
                tooltip: 'Einstein gợi ý',
                onPressed: () => ref.read(ttsProvider).say(_sim.say),
                icon: const Text('🔊', style: TextStyle(fontSize: 24)),
              ),
              Flexible(
                child: Text('PhET · ĐH Colorado Boulder · CC BY 4.0',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: bodyStyle(12, Colors.white54, FontWeight.w600)),
              ),
            ]),
          ),
          Expanded(
            child: Stack(children: [
              if (web != null)
                Positioned.fill(child: WebViewWidget(controller: web))
              else
                Center(
                  child: Text('Mô phỏng chạy trên máy tính bảng nhé!', style: titleStyle(26, Colors.white)),
                ),
              if (_loading && web != null)
                Positioned.fill(
                  child: ColoredBox(
                    color: const Color(0xFF12153A),
                    child: Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(_sim.emoji, style: const TextStyle(fontSize: 72)),
                        const SizedBox(height: 12),
                        Text('Đang mở phòng thí nghiệm…', style: titleStyle(26, Colors.white)),
                        const SizedBox(height: 16),
                        const SizedBox(width: 220, child: LinearProgressIndicator()),
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}
