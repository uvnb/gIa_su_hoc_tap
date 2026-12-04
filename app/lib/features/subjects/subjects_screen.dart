import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/owl_view.dart';
import '../../widgets/sky_background.dart';
import '../home/home_screen.dart' show currentSubjectProvider;

class _Subject {
  final String key, emoji, title;
  final List<Color> colors;
  const _Subject(this.key, this.emoji, this.title, this.colors);
}

const _subjects = [
  _Subject('math', '🔢', 'Toán', [Color(0xFF42A5F5), Color(0xFF1E3A8A)]),
  _Subject('vietnamese', '📖', 'Tiếng Việt', [Color(0xFFEC407A), Color(0xFF6A1B9A)]),
  _Subject('english', '🔤', 'Tiếng Anh', [Color(0xFF26C6DA), Color(0xFF00695C)]),
  _Subject('vietnam', '🇻🇳', 'Việt Nam', [Color(0xFFEF5350), Color(0xFFB71C1C)]),
  _Subject('physics', '⚛️', 'Vật lý', [Color(0xFF7C4DFF), Color(0xFF311B92)]),
  _Subject('science', '🔭', 'Khám phá', [Color(0xFF66BB6A), Color(0xFF1B5E20)]),
  _Subject('friend', '💛', 'Tâm sự', [Color(0xFFFFCA28), Color(0xFFE65100)]),
  _Subject('exam', '📝', 'Luyện thi', [Color(0xFFFF7043), Color(0xFFBF360C)]),
  _Subject('practice', '🧩', 'Luyện tập', [Color(0xFF8D6E63), Color(0xFF3E2723)]),
];

/// 📚 Trang Môn học: mọi môn ở một chỗ (trang chủ chỉ còn một nút "Môn học").
class SubjectsScreen extends ConsumerWidget {
  const SubjectsScreen({super.key});

  void _open(BuildContext context, WidgetRef ref, _Subject s) {
    ref.read(soundProvider).pop();
    switch (s.key) {
      case 'english':
        ref.read(currentSubjectProvider.notifier).state = 'english';
        context.push('/english');
      case 'vietnam':
        context.push('/vietnam');
      case 'physics':
        context.push('/physics');
      case 'friend':
        context.push('/friend');
      case 'exam':
        context.push('/exam');
      case 'practice':
        final st = ref.read(studyTimerProvider);
        if (st.bedtime || st.limitReached) {
          context.push('/sleep', extra: st.bedtime ? 'bedtime' : 'limit');
        } else {
          context.push('/practice', extra: 'math');
        }
      default:
        // Toán / Tiếng Việt / Khám phá: chọn môn rồi về trang chủ để Chụp bài hoặc Hỏi Einstein
        ref.read(currentSubjectProvider.notifier).state = s.key;
        ref.read(ttsProvider).say('Môn ${s.title} nhé! Bạn bấm Chụp bài hoặc Hỏi Einstein.');
        context.pop();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final compact = isCompact(context);
    final current = ref.watch(currentSubjectProvider);
    return Scaffold(
      body: SkyBackground(
        theme: SkyTheme.space,
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.all(compact ? 12 : 20),
            child: Column(children: [
              Row(children: [
                OutlinedButton(
                  onPressed: () => context.pop(),
                  style: OutlinedButton.styleFrom(backgroundColor: Colors.white),
                  child: const Text('← Về'),
                ),
                const SizedBox(width: 14),
                Text('📚 Môn học', style: titleStyle(compact ? 32 : 40, Colors.white)),
                const Spacer(),
                const OwlView(mood: 'asking', size: 74, stage: 2),
              ]),
              const SizedBox(height: 12),
              Expanded(
                child: GridView.count(
                  crossAxisCount: 4,
                  mainAxisSpacing: 14,
                  crossAxisSpacing: 14,
                  childAspectRatio: compact ? 1.45 : 1.5,
                  children: [
                    for (final s in _subjects)
                      PressBounce(
                        child: GestureDetector(
                          onTap: () => _open(context, ref, s),
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                  colors: s.colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
                              borderRadius: BorderRadius.circular(26),
                              border: Border.all(
                                  color: current == s.key ? AppColors.sun : Colors.white.withValues(alpha: 0.25),
                                  width: current == s.key ? 5 : 2),
                              boxShadow: [
                                BoxShadow(
                                    color: s.colors.first.withValues(alpha: 0.45), blurRadius: 16, offset: const Offset(0, 6)),
                              ],
                            ),
                            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              Text(s.emoji, style: TextStyle(fontSize: compact ? 46 : 56)),
                              const SizedBox(height: 4),
                              FittedBox(child: Text(s.title, style: titleStyle(compact ? 24 : 28, Colors.white))),
                            ]),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
