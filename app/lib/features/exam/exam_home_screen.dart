import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/owl_view.dart';
import '../../widgets/sky_background.dart';
import 'exam_models.dart';
import 'exam_service.dart';

const _subjectColors = {
  'math': [Color(0xFF42A5F5), Color(0xFF1E3A8A)],
  'vietnamese': [Color(0xFFEC407A), Color(0xFF6A1B9A)],
  'english': [Color(0xFF26C6DA), Color(0xFF00695C)],
  'science': [Color(0xFF66BB6A), Color(0xFF1B5E20)],
  'history_geo': [Color(0xFFFFA726), Color(0xFFBF360C)],
};

/// 📝 Luyện thi: chọn môn + kì → đề kiểm tra định kì đúng cấu trúc Bộ GD&ĐT (TT27), bấm giờ như thi thật.
class ExamHomeScreen extends ConsumerStatefulWidget {
  const ExamHomeScreen({super.key});

  @override
  ConsumerState<ExamHomeScreen> createState() => _ExamHomeScreenState();
}

class _ExamHomeScreenState extends ConsumerState<ExamHomeScreen> {
  late List<ExamSubject> _subjects;
  late ExamSubject _subject;
  late String _term;
  Timer? _prefetchTimer;
  bool _loading = false;

  int get _grade => ref.read(activeChildProvider)?.grade ?? 1;
  ExamService get _svc => ref.read(examServiceProvider);

  @override
  void initState() {
    super.initState();
    _subjects = examSubjects(_grade);
    _subject = _subjects.first;
    _term = currentTerm(_subject.terms);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(ttsProvider).say('Luyện thi nào! Bạn chọn môn rồi bấm Bắt đầu làm bài nhé.');
      _schedulePrefetch();
    });
  }

  @override
  void dispose() {
    _prefetchTimer?.cancel();
    super.dispose();
  }

  /// Bé dừng ở môn/kì nào 2 giây → tải sẵn đề đó (đề có trong kho thì tức thì, không thì Einstein soạn trước).
  void _schedulePrefetch() {
    _prefetchTimer?.cancel();
    _prefetchTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) _svc.prefetch(_grade, _subject.key, _term);
    });
  }

  void _pick(ExamSubject s) {
    ref.read(soundProvider).pop();
    setState(() {
      _subject = s;
      if (!s.terms.contains(_term)) _term = currentTerm(s.terms);
    });
    final tts = ref.read(ttsProvider);
    switch (s.key) {
      case 'math':
        tts.say('Môn Toán.');
      case 'vietnamese':
        tts.say('Môn Tiếng Việt.');
      case 'english':
        tts.say('Môn Tiếng Anh.');
      case 'science':
        tts.say('Môn Khoa học.');
      default:
        tts.say('Môn Lịch sử và Địa lí.');
    }
    _schedulePrefetch();
  }

  void _pickTerm(String t) {
    ref.read(soundProvider).pop();
    setState(() => _term = t);
    _schedulePrefetch();
  }

  Future<void> _start({bool fresh = false}) async {
    final st = ref.read(studyTimerProvider);
    if (st.bedtime || st.limitReached) {
      context.push('/sleep', extra: st.bedtime ? 'bedtime' : 'limit');
      return;
    }
    final child = ref.read(activeChildProvider);
    if (child == null) return;
    setState(() => _loading = true);
    final ready = _svc.isReady(_grade, _subject.key, _term);
    if (!ready) ref.read(ttsProvider).say('Einstein đang soạn đề cho bạn, chờ một chút nhé!');
    try {
      final exam = await _svc.take(_grade, _subject.key, _term, fresh: fresh);
      if (!mounted) return;
      final now = DateTime.now();
      final draft = ExamDraft(exam, {}, now, now.add(Duration(minutes: exam.minutes)), 0);
      await _svc.saveDraft(child.id, draft);
      if (!mounted) return;
      setState(() => _loading = false);
      await context.push('/exam/take', extra: draft);
      if (mounted) setState(() {}); // cập nhật lịch sử / bài dở
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      final offline = e is ApiOffline;
      final msg = offline
          ? 'Chưa có mạng nên Einstein chưa lấy được đề. Bạn kiểm tra Wi-Fi rồi thử lại nhé!'
          : 'Einstein đang bận soạn đề, bạn thử lại sau ít phút nhé!';
      ref.read(ttsProvider).say(msg);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg, style: bodyStyle(20, Colors.white))));
    }
  }

  Future<void> _resume(ExamDraft d) async {
    ref.read(soundProvider).pop();
    await context.push('/exam/take', extra: d);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final compact = isCompact(context);
    final child = ref.watch(activeChildProvider);
    final draft = child == null ? null : _svc.draft(child.id);
    final history = child == null ? const <ExamHistoryEntry>[] : _svc.history(child.id);
    return Scaffold(
      body: SkyBackground(
        theme: SkyTheme.space,
        child: SafeArea(
          child: Stack(children: [
            Padding(
              padding: EdgeInsets.all(compact ? 12 : 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  OutlinedButton(
                    onPressed: () => context.pop(),
                    style: OutlinedButton.styleFrom(backgroundColor: Colors.white),
                    child: const Text('← Về'),
                  ),
                  const SizedBox(width: 14),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text('📝 Luyện thi lớp $_grade', style: titleStyle(compact ? 32 : 40, Colors.white)),
                    ),
                  ),
                  const Spacer(),
                  const OwlView(mood: 'asking', size: 74, stage: 2),
                ]),
                const SizedBox(height: 10),
                if (draft != null) _draftBanner(draft),
                Expanded(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Expanded(flex: 7, child: _chooser(compact)),
                    const SizedBox(width: 16),
                    Expanded(flex: 4, child: _historyCard(history)),
                  ]),
                ),
              ]),
            ),
            if (_loading) _loadingOverlay(),
          ]),
        ),
      ),
    );
  }

  Widget _draftBanner(ExamDraft d) {
    final left = d.left;
    final over = left.isNegative;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: AppColors.sun,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => _resume(d),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            child: Row(children: [
              const Text('⏳', style: TextStyle(fontSize: 32)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  over
                      ? 'Bài ${d.exam.title.replaceFirst('Đề kiểm tra ', '')} đã hết giờ – bấm để nộp bài'
                      : 'Bạn đang làm dở: ${d.exam.title.replaceFirst('Đề kiểm tra ', '')} '
                          '(còn ${left.inMinutes} phút)',
                  style: bodyStyle(20, AppColors.ink, FontWeight.w800),
                ),
              ),
              Text(over ? 'Nộp bài →' : 'Làm tiếp →', style: titleStyle(24, AppColors.ink)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _chooser(bool compact) {
    final minutes = _subject.minutes;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(26),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('1. Chọn môn', style: titleStyle(compact ? 20 : 24)),
          const SizedBox(height: 8),
          Wrap(spacing: 12, runSpacing: 12, children: [
            for (final s in _subjects)
              PressBounce(
                child: GestureDetector(
                  onTap: () => _pick(s),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: compact ? 100 : 170,
                    height: compact ? 84 : 116,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: _subjectColors[s.key]!),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                          color: _subject.key == s.key ? AppColors.sun : Colors.transparent, width: 5),
                      boxShadow: [
                        if (_subject.key == s.key)
                          BoxShadow(color: AppColors.sun.withValues(alpha: 0.6), blurRadius: 16),
                      ],
                    ),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(s.emoji, style: TextStyle(fontSize: compact ? 28 : 38)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: FittedBox(child: Text(s.name, style: titleStyle(compact ? 18 : 22, Colors.white))),
                      ),
                    ]),
                  ),
                ),
              ),
          ]),
          SizedBox(height: compact ? 10 : 16),
          Text('2. Chọn bài kiểm tra', style: titleStyle(compact ? 20 : 24)),
          const SizedBox(height: 8),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final t in _subject.terms)
              ChoiceChip(
                label: Text(termNames[t] ?? t,
                    style: bodyStyle(compact ? 17 : 20, _term == t ? Colors.white : AppColors.ink)),
                selected: _term == t,
                showCheckmark: false,
                selectedColor: AppColors.orange,
                backgroundColor: AppColors.softSky,
                padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 14, vertical: compact ? 4 : 10),
                onSelected: (_) => _pickTerm(t),
              ),
          ]),
          SizedBox(height: compact ? 10 : 16),
          Container(
            width: double.infinity,
            padding: EdgeInsets.all(compact ? 10 : 14),
            decoration: BoxDecoration(color: AppColors.softSky, borderRadius: BorderRadius.circular(18)),
            child: Text(
              '⏱ $minutes phút · thang điểm 10 · bấm giờ như thi thật\n'
              '📋 Cấu trúc theo Thông tư 27 của Bộ GD&ĐT: câu hỏi Mức 1 (nhận biết), Mức 2 (kết nối), '
              'Mức 3 (vận dụng); trắc nghiệm + tự luận.\n'
              '🦉 Mỗi lần là một đề mới do Einstein soạn và kiểm tra đáp án.',
              style: bodyStyle(compact ? 15 : 18),
            ),
          ),
            ]),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: compact ? 64 : 76,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.orange,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            ),
            onPressed: _loading ? null : () => _start(),
            child: Text('▶  Bắt đầu làm bài', style: titleStyle(compact ? 26 : 30, Colors.white)),
          ),
        ),
      ]),
    );
  }

  Widget _historyCard(List<ExamHistoryEntry> history) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(26),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('🏅 Điểm các lần thi', style: titleStyle(24)),
        const SizedBox(height: 6),
        if (history.isEmpty)
          Expanded(
            child: Center(
              child: Text('Chưa có bài nào.\nBạn làm đề đầu tiên nhé! 💪',
                  textAlign: TextAlign.center, style: bodyStyle(20, Colors.black54)),
            ),
          )
        else
          Expanded(
            child: ListView.separated(
              itemCount: history.length,
              separatorBuilder: (_, __) => const Divider(height: 10),
              itemBuilder: (_, i) {
                final h = history[i];
                final subj = examSubjects(5).firstWhere((s) => s.key == h.subject,
                    orElse: () => const ExamSubject('?', '?', '📝', [], 40));
                return Row(children: [
                  Text(subj.emoji, style: const TextStyle(fontSize: 28)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${subj.name} · ${termNames[h.term] ?? h.term}', style: bodyStyle(17, AppColors.ink, FontWeight.w800)),
                      Text(
                          '${h.at.day}/${h.at.month} · ${h.seconds ~/ 60} phút · ${'⭐' * h.stars}',
                          style: bodyStyle(15, Colors.black54)),
                    ]),
                  ),
                  Container(
                    width: 56,
                    height: 56,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: h.official >= 9
                          ? AppColors.success
                          : h.official >= 7
                              ? AppColors.sky
                              : h.official >= 5
                                  ? AppColors.orange
                                  : const Color(0xFFE57373),
                    ),
                    child: Text('${h.official}', style: titleStyle(28, Colors.white)),
                  ),
                ]);
              },
            ),
          ),
      ]),
    );
  }

  Widget _loadingOverlay() {
    return Positioned.fill(
      child: Container(
        color: Colors.black.withValues(alpha: 0.55),
        alignment: Alignment.center,
        child: Container(
          width: 560,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(28)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const OwlView(mood: 'thinking', size: 130, stage: 2),
            const SizedBox(height: 10),
            Text('Einstein đang soạn đề…', style: titleStyle(30)),
            const SizedBox(height: 6),
            Text('Đề mới đúng cấu trúc bài kiểm tra của Bộ GD&ĐT,\nEinstein còn tự giải lại để kiểm tra đáp án.',
                textAlign: TextAlign.center, style: bodyStyle(18, Colors.black54)),
            const SizedBox(height: 16),
            const _Elapsed(),
          ]),
        ),
      ),
    );
  }
}

/// Thanh chờ + số giây (soạn đề mới mất khoảng 20–40 giây).
class _Elapsed extends StatefulWidget {
  const _Elapsed();
  @override
  State<_Elapsed> createState() => _ElapsedState();
}

class _ElapsedState extends State<_Elapsed> {
  final _sw = Stopwatch()..start();
  late final Timer _t = Timer.periodic(const Duration(milliseconds: 250), (_) => setState(() {}));

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = _sw.elapsed.inSeconds;
    final p = (s / 35).clamp(0.0, 0.95);
    return Column(children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: LinearProgressIndicator(value: p, minHeight: 16, color: AppColors.orange, backgroundColor: AppColors.softSky),
      ),
      const SizedBox(height: 6),
      Text('$s giây', style: bodyStyle(18, Colors.black54)),
    ]);
  }
}
