import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/kiosk.dart';
import '../../core/providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/mic_button.dart';
import '../../widgets/sky_background.dart';
import 'exam_models.dart';
import 'exam_service.dart';

/// Màn làm bài: đồng hồ đếm ngược như thi thật, chuyển câu tự do, nộp bài (hết giờ tự nộp).
class ExamTakeScreen extends ConsumerStatefulWidget {
  const ExamTakeScreen({super.key, required this.draft});
  final ExamDraft draft;

  @override
  ConsumerState<ExamTakeScreen> createState() => _ExamTakeScreenState();
}

class _ExamTakeScreenState extends ConsumerState<ExamTakeScreen> {
  late final Exam _exam = widget.draft.exam;
  late final List<ExamQuestion> _qs = _exam.questions;
  late final Map<String, String> _answers = Map.of(widget.draft.answers);
  late int _index = widget.draft.index.clamp(0, _qs.length - 1);
  late final DateTime _deadline = widget.draft.deadline;
  final _text = TextEditingController();
  final _passageScroll = ScrollController();
  Timer? _tick;
  Duration _left = Duration.zero;
  bool _warned5 = false, _warned1 = false, _submitting = false;
  late final _timer = ref.read(studyTimerProvider.notifier);
  late final _tts = ref.read(ttsProvider);

  ExamQuestion get _q => _qs[_index];
  String? get _childId => ref.read(activeChildProvider)?.id;
  bool get _english => _exam.subject == 'english';

  @override
  void initState() {
    super.initState();
    ExamService.inExam = true;
    _timer.enter();
    Kiosk.keepScreenOn(true);
    _left = _deadline.difference(DateTime.now());
    _warned5 = _left.inSeconds <= 300;
    _warned1 = _left.inSeconds <= 60;
    _syncText();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_left.isNegative) {
        _submit(auto: true);
      } else if (widget.draft.answers.isEmpty) {
        // câu cố định (không ghép biến) → có sẵn giọng, Einstein nói ngay
        if (_exam.minutes == 35) {
          _tts.say('Bắt đầu làm bài! Bạn có 35 phút. Đọc kĩ đề, làm câu dễ trước nhé. Cố lên!');
        } else {
          _tts.say('Bắt đầu làm bài! Bạn có 40 phút. Đọc kĩ đề, làm câu dễ trước nhé. Cố lên!');
        }
      } else {
        _tts.say('Làm tiếp nào! Bạn còn ${_left.inMinutes} phút.');
      }
    });
  }

  @override
  void dispose() {
    ExamService.inExam = false;
    _tick?.cancel();
    _timer.leave();
    Kiosk.keepScreenOn(false);
    _text.dispose();
    _passageScroll.dispose();
    super.dispose();
  }

  void _onTick() {
    if (!mounted || _submitting) return;
    setState(() => _left = _deadline.difference(DateTime.now()));
    final s = _left.inSeconds;
    if (!_warned5 && s <= 300) {
      _warned5 = true;
      _tts.say('Còn 5 phút nữa. Bạn xem lại các câu chưa làm nhé!');
    } else if (!_warned1 && s <= 60) {
      _warned1 = true;
      _tts.say('Còn 1 phút!');
    }
    if (s <= 0) _submit(auto: true);
  }

  void _save() {
    final id = _childId;
    if (id == null) return;
    ref
        .read(examServiceProvider)
        .saveDraft(id, ExamDraft(_exam, _answers, widget.draft.startedAt, _deadline, _index));
  }

  void _syncText() {
    _text.text = _answers[_q.id] ?? '';
    _text.selection = TextSelection.collapsed(offset: _text.text.length);
  }

  void _setAnswer(String v) {
    setState(() {
      if (v.trim().isEmpty) {
        _answers.remove(_q.id);
      } else {
        _answers[_q.id] = v;
      }
    });
    _save();
  }

  void _go(int i) {
    if (i < 0 || i >= _qs.length) return;
    FocusManager.instance.primaryFocus?.unfocus();
    ref.read(soundProvider).pop();
    setState(() => _index = i);
    _syncText();
    _save();
    if (_exam.grade <= 2 && !_english) _read(); // lớp 1–2: Einstein đọc câu hỏi giúp
  }

  void _read() {
    final q = _q;
    final opts = q.options.isEmpty
        ? ''
        : '. ${[for (var i = 0; i < q.options.length; i++) '${'ABCD'[i]}: ${q.options[i]}'].join('. ')}';
    if (_english) {
      _tts.sayEnglish('${q.text}$opts');
    } else {
      _tts.say('Câu ${q.no}. ${q.text}$opts');
    }
  }

  int get _answered => _qs.where((q) => (_answers[q.id] ?? '').trim().isNotEmpty).length;

  Future<void> _submit({bool auto = false}) async {
    if (_submitting) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (!auto) {
      final missing = _qs.length - _answered;
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('Nộp bài?', style: titleStyle(30)),
          content: Text(
              missing > 0
                  ? 'Bạn còn $missing câu chưa làm. Vẫn còn ${_left.inMinutes} phút để làm tiếp đó!'
                  : 'Bạn đã làm hết các câu. Kiểm tra lại lần nữa hay nộp bài luôn?',
              style: bodyStyle(22)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text('Làm tiếp', style: bodyStyle(22))),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.orange),
              onPressed: () => Navigator.pop(c, true),
              child: Text('📤 Nộp bài', style: bodyStyle(22, Colors.white)),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    } else {
      _tts.say('Hết giờ! Einstein thu bài nhé.');
    }
    setState(() => _submitting = true);
    _tick?.cancel();
    final used = DateTime.now().difference(widget.draft.startedAt).inSeconds.clamp(0, _exam.minutes * 60);
    try {
      final svc = ref.read(examServiceProvider);
      final res = await svc.submit(_exam, _answers, used);
      final id = _childId;
      if (id != null) {
        await svc.clearDraft(id);
        await svc.addHistory(
            id,
            ExamHistoryEntry(
                subject: _exam.subject,
                term: _exam.term,
                title: _exam.title,
                grade: _exam.grade,
                official: res.official,
                stars: res.stars,
                seconds: used,
                score: res.score,
                at: DateTime.now()));
        await ref.read(profilesProvider.notifier).addStars(res.stars < 1 ? 1 : res.stars);
      }
      if (!mounted) return;
      context.pushReplacement('/exam/result', extra: (_exam, res, Map<String, String>.of(_answers)));
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      const msg = 'Chưa nộp được bài (mạng chập chờn). Bài làm vẫn được giữ nguyên, bạn bấm Nộp bài lại nhé!';
      _tts.say(msg);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg, style: bodyStyle(20, Colors.white))));
    }
  }

  Future<void> _askLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Tạm dừng làm bài?', style: titleStyle(30)),
        content: Text(
            'Bài làm được giữ lại, lát nữa bạn vào Luyện thi để làm tiếp.\n'
            'Đồng hồ vẫn chạy như thi thật nhé!',
            style: bodyStyle(22)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text('Tạm dừng', style: bodyStyle(22))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.success),
            onPressed: () => Navigator.pop(c, false),
            child: Text('Làm tiếp', style: bodyStyle(22, Colors.white)),
          ),
        ],
      ),
    );
    if (leave == true && mounted) {
      _save();
      context.pop();
    }
  }

  // ---------------------------------------------------------------- giao diện
  @override
  Widget build(BuildContext context) {
    final compact = isCompact(context);
    final showPassage = _q.reading && (_exam.passage ?? '').isNotEmpty;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_submitting) _askLeave();
      },
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        body: SkyBackground(
          theme: SkyTheme.space,
          child: SafeArea(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
              child: Stack(children: [
                Padding(
                  padding: EdgeInsets.all(compact ? 10 : 16),
                  child: Column(children: [
                    _topBar(compact),
                    SizedBox(height: compact ? 6 : 10),
                    Expanded(
                      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        SizedBox(width: compact ? 132 : 170, child: _navigator()),
                        const SizedBox(width: 10),
                        if (showPassage) ...[
                          Expanded(flex: 5, child: _passageCard()),
                          const SizedBox(width: 10),
                        ],
                        Expanded(flex: 6, child: _questionCard(compact)),
                      ]),
                    ),
                    SizedBox(height: compact ? 6 : 10),
                    _bottomBar(compact),
                  ]),
                ),
                if (_submitting) _gradingOverlay(),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _topBar(bool compact) {
    final s = _left.inSeconds.clamp(0, 99999);
    final mm = (s ~/ 60).toString().padLeft(2, '0'), ss = (s % 60).toString().padLeft(2, '0');
    final color = s <= 60
        ? const Color(0xFFE53935)
        : s <= 300
            ? AppColors.orange
            : AppColors.success;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 12, vertical: compact ? 4 : 8),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: Row(children: [
        OutlinedButton(onPressed: _submitting ? null : _askLeave, child: const Text('⏸ Tạm dừng')),
        const SizedBox(width: 12),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(_exam.title.replaceFirst('Đề kiểm tra ', '📝 '), style: titleStyle(compact ? 20 : 28)),
          ),
        ),
        Text('Đã làm $_answered/${_qs.length}', style: bodyStyle(compact ? 16 : 20, Colors.black54, FontWeight.w800)),
        const SizedBox(width: 12),
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(16)),
          child: Text('⏱ $mm:$ss',
              style: titleStyle(compact ? 24 : 28, Colors.white).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
        ),
        const SizedBox(width: 12),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: AppColors.orange,
              padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 18, vertical: compact ? 10 : 14)),
          onPressed: _submitting ? null : () => _submit(),
          child: Text('📤 Nộp bài', style: bodyStyle(20, Colors.white, FontWeight.w800)),
        ),
      ]),
    );
  }

  Widget _navigator() {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(20)),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final p in _exam.parts) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
              child: Text(p.title.split('(').first.split('.').first.trim(),
                  style: bodyStyle(14, Colors.black54, FontWeight.w800)),
            ),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final q in p.questions) _navDot(q),
            ]),
          ],
        ]),
      ),
    );
  }

  Widget _navDot(ExamQuestion q) {
    final i = _qs.indexOf(q);
    final done = (_answers[q.id] ?? '').trim().isNotEmpty;
    final cur = i == _index;
    return GestureDetector(
      onTap: () => _go(i),
      child: Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: done ? AppColors.success : AppColors.softSky,
          border: Border.all(color: cur ? AppColors.orange : Colors.transparent, width: 4),
        ),
        child: Text('${q.no}', style: titleStyle(20, done ? Colors.white : AppColors.ink)),
      ),
    );
  }

  Widget _passageCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppColors.cream, borderRadius: BorderRadius.circular(22)),
      child: Scrollbar(
        controller: _passageScroll,
        thumbVisibility: true,
        child: SingleChildScrollView(
          controller: _passageScroll,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_english ? '📄 Read the text' : '📄 Bài đọc', style: bodyStyle(16, Colors.black54, FontWeight.w800)),
            const SizedBox(height: 4),
            Center(child: Text(_exam.passageTitle ?? '', textAlign: TextAlign.center, style: titleStyle(26))),
            const SizedBox(height: 8),
            Text(_exam.passage ?? '', style: bodyStyle(19, AppColors.ink, FontWeight.w600).copyWith(height: 1.45)),
          ]),
        ),
      ),
    );
  }

  ExamPart get _part => _exam.parts.firstWhere((p) => p.questions.contains(_q));

  Widget _questionCard(bool compact) {
    final q = _q;
    final part = _part;
    return Container(
      padding: EdgeInsets.all(compact ? 12 : 18),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(part.intro.isEmpty ? part.title : '${part.title} · ${part.intro}',
              style: bodyStyle(compact ? 13 : 15, Colors.black45, FontWeight.w700)),
          SizedBox(height: compact ? 4 : 8),
          Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(color: AppColors.sky, borderRadius: BorderRadius.circular(12)),
              child: Text('Câu ${q.no}', style: titleStyle(compact ? 20 : 24, Colors.white)),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text('(${fmtScore(q.points)} điểm)', style: bodyStyle(compact ? 16 : 18, Colors.black54))),
            IconButton(
              tooltip: 'Nghe đọc câu hỏi',
              visualDensity: VisualDensity.compact,
              onPressed: _read,
              icon: Text('🔊', style: TextStyle(fontSize: compact ? 24 : 30)),
            ),
          ]),
          SizedBox(height: compact ? 4 : 10),
          Text(q.text, style: bodyStyle(compact ? 21 : 26, AppColors.ink, FontWeight.w700)),
          SizedBox(height: compact ? 10 : 16),
          switch (q.kind) {
            'mcq' => _mcq(q, compact),
            'number' => _number(q),
            _ => _textAnswer(q),
          },
        ]),
      ),
    );
  }

  Widget _mcq(ExamQuestion q, bool compact) {
    final sel = _answers[q.id];
    return Column(children: [
      for (var i = 0; i < q.options.length; i++)
        Padding(
          padding: EdgeInsets.only(bottom: compact ? 6 : 10),
          child: Material(
            color: sel == 'ABCD'[i] ? AppColors.sun : AppColors.softSky,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                ref.read(soundProvider).pop();
                _setAnswer('ABCD'[i]);
              },
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 14, vertical: compact ? 6 : 12),
                child: Row(children: [
                  Container(
                    width: compact ? 38 : 46,
                    height: compact ? 38 : 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: sel == 'ABCD'[i] ? AppColors.orange : Colors.white,
                    ),
                    child: Text('ABCD'[i],
                        style: titleStyle(compact ? 20 : 24, sel == 'ABCD'[i] ? Colors.white : AppColors.ink)),
                  ),
                  SizedBox(width: compact ? 10 : 14),
                  Expanded(child: Text(q.options[i], style: bodyStyle(compact ? 19 : 22))),
                ]),
              ),
            ),
          ),
        ),
    ]);
  }

  /// Bàn phím số trên màn hình (không bật bàn phím hệ thống).
  Widget _number(ExamQuestion q) {
    final v = _answers[q.id] ?? '';
    void key(String k) {
      ref.read(soundProvider).pop();
      if (k == '⌫') {
        _setAnswer(v.isEmpty ? '' : v.substring(0, v.length - 1));
      } else if (k == 'C') {
        _setAnswer('');
      } else if (v.length < 14) {
        if ((k == ',' || k == '/') && (v.isEmpty || v.contains(',') || v.contains('/'))) return;
        _setAnswer(v + k);
      }
    }

    final keys = [
      '7', '8', '9', '⌫', //
      '4', '5', '6', 'C',
      '1', '2', '3', if (_exam.grade >= 4) '/' else '',
      '0', if (_exam.grade >= 4) ',' else '', '', '',
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text('Đáp số: ', style: titleStyle(26)),
        Container(
          constraints: const BoxConstraints(minWidth: 180),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.cream,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.orange, width: 3),
          ),
          child: Text(v.isEmpty ? ' ' : v, style: titleStyle(34)),
        ),
        if (q.unit.isNotEmpty) ...[
          const SizedBox(width: 10),
          Flexible(child: Text(q.unit, style: titleStyle(26, Colors.black54))),
        ],
      ]),
      const SizedBox(height: 12),
      SizedBox(
        width: 4 * 84,
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final k in keys)
            SizedBox(
              width: 76,
              height: 54,
              child: k.isEmpty
                  ? null
                  : FilledButton(
                      style: FilledButton.styleFrom(
                        padding: EdgeInsets.zero,
                        backgroundColor: k == '⌫' || k == 'C' ? const Color(0xFFFFCDD2) : AppColors.softSky,
                        foregroundColor: AppColors.ink,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: () => key(k),
                      child: Text(k, style: titleStyle(28)),
                    ),
            ),
        ]),
      ),
    ]);
  }

  Widget _textAnswer(ExamQuestion q) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: TextField(
            controller: _text,
            minLines: 3,
            maxLines: 6,
            maxLength: 500,
            style: bodyStyle(22),
            textInputAction: TextInputAction.done,
            onChanged: _setAnswer,
            onSubmitted: (_) => FocusManager.instance.primaryFocus?.unfocus(),
            decoration: InputDecoration(
              hintText: _english ? 'Write your answer…' : 'Viết câu trả lời của bạn…',
              filled: true,
              fillColor: AppColors.cream,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
            ),
          ),
        ),
        const SizedBox(width: 10),
        MicButton(
          size: 70,
          label: 'Giữ để nói',
          english: _english,
          onFinal: (t) {
            if (t.trim().isEmpty) {
              _tts.say('Einstein chưa nghe rõ, bạn giữ nút rồi nói lại nhé!');
              return;
            }
            final cur = _text.text.trim();
            final v = cur.isEmpty ? t.trim() : '$cur ${t.trim()}';
            _text.text = v;
            _setAnswer(v);
          },
        ),
      ]),
    ]);
  }

  Widget _bottomBar(bool compact) {
    final last = _index == _qs.length - 1;
    return Row(children: [
      SizedBox(
        height: compact ? 52 : 64,
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(backgroundColor: Colors.white),
          onPressed: _index == 0 ? null : () => _go(_index - 1),
          child: Text('← Câu trước', style: bodyStyle(22)),
        ),
      ),
      const Spacer(),
      SizedBox(
        height: compact ? 52 : 64,
        child: FilledButton(
          style: FilledButton.styleFrom(backgroundColor: last ? AppColors.orange : AppColors.sky),
          onPressed: _submitting ? null : (last ? () => _submit() : () => _go(_index + 1)),
          child: Text(last ? '📤 Nộp bài' : 'Câu sau →', style: bodyStyle(22, Colors.white, FontWeight.w800)),
        ),
      ),
    ]);
  }

  Widget _gradingOverlay() {
    return Positioned.fill(
      child: Container(
        color: Colors.black.withValues(alpha: 0.55),
        alignment: Alignment.center,
        child: Container(
          width: 480,
          padding: const EdgeInsets.all(26),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(28)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('🦉📝', style: TextStyle(fontSize: 64)),
            const SizedBox(height: 8),
            Text('Einstein đang chấm bài…', style: titleStyle(30)),
            const SizedBox(height: 14),
            const LinearProgressIndicator(minHeight: 12, color: AppColors.orange),
          ]),
        ),
      ),
    );
  }
}
