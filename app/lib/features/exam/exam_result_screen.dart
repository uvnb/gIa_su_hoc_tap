import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../models/tutor_models.dart';
import '../../theme/app_theme.dart';
import '../../widgets/owl_view.dart';
import '../../widgets/sky_background.dart';
import 'exam_models.dart';
import 'exam_service.dart';

const _levelNames = {1: 'Mức 1 · Nhận biết', 2: 'Mức 2 · Kết nối', 3: 'Mức 3 · Vận dụng'};

/// Kết quả: điểm /10 (làm tròn như sổ điểm), sao, điểm theo mức, xem lại từng câu + lời giải.
class ExamResultScreen extends ConsumerStatefulWidget {
  const ExamResultScreen({super.key, required this.exam, required this.result, required this.answers});
  final Exam exam;
  final ExamResult result;
  final Map<String, String> answers;

  @override
  ConsumerState<ExamResultScreen> createState() => _ExamResultScreenState();
}

class _ExamResultScreenState extends ConsumerState<ExamResultScreen> {
  bool _onlyWrong = false;

  ExamResult get _r => widget.result;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final o = _r.official;
      final sound = ref.read(soundProvider);
      o >= 7 ? sound.tada() : sound.ting();
      final msg = o >= 9
          ? 'Tuyệt vời! Bạn được $o điểm! Einstein tự hào về bạn lắm!'
          : o >= 7
              ? 'Giỏi lắm! Bạn được $o điểm. Xem lại vài câu sai là lần sau được điểm 10 đó!'
              : o >= 5
                  ? 'Bạn được $o điểm. Cùng Einstein xem lại các câu sai để hiểu bài hơn nhé!'
                  : 'Bạn được $o điểm. Không sao đâu, mình xem lại từng câu rồi làm đề khác nhé. Cố lên!';
      ref.read(ttsProvider).say(msg);
      // tải sẵn đề kế tiếp cho nút "Làm đề khác"
      ref.read(examServiceProvider).prefetch(widget.exam.grade, widget.exam.subject, widget.exam.term);
    });
  }

  Future<void> _another() async {
    final child = ref.read(activeChildProvider);
    if (child == null) return;
    ref.read(soundProvider).pop();
    final svc = ref.read(examServiceProvider);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => Center(
        child: Container(
          padding: const EdgeInsets.all(26),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(26)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const OwlView(mood: 'thinking', size: 110, stage: 2),
            Text('Einstein đang lấy đề mới…', style: titleStyle(26)),
            const SizedBox(height: 10),
            const SizedBox(width: 320, child: LinearProgressIndicator(minHeight: 12, color: AppColors.orange)),
          ]),
        ),
      ),
    );
    try {
      final exam = await svc.take(widget.exam.grade, widget.exam.subject, widget.exam.term);
      final now = DateTime.now();
      final d = ExamDraft(exam, {}, now, now.add(Duration(minutes: exam.minutes)), 0);
      await svc.saveDraft(child.id, d);
      if (!mounted) return;
      Navigator.of(context).pop(); // đóng hộp chờ
      context.pushReplacement('/exam/take', extra: d);
    } catch (_) {
      if (!mounted) return;
      Navigator.of(context).pop();
      const msg = 'Chưa lấy được đề mới, bạn thử lại sau ít phút nhé!';
      ref.read(ttsProvider).say(msg);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg, style: bodyStyle(20, Colors.white))));
    }
  }

  void _askEinstein(ExamQuestion q) {
    ref.read(soundProvider).pop();
    final opts = q.options.isEmpty
        ? ''
        : '\n${[for (var i = 0; i < q.options.length; i++) '${'ABCD'[i]}. ${q.options[i]}'].join('\n')}';
    final passage = q.reading && (widget.exam.passage ?? '').isNotEmpty
        ? 'Bài đọc "${widget.exam.passageTitle}":\n${widget.exam.passage}\n\n'
        : '';
    context.push('/tutor',
        extra: TutorLaunch(questionText: '$passage${q.text}$opts', subject: tutorSubjectFor(widget.exam.subject)));
  }

  @override
  Widget build(BuildContext context) {
    final compact = isCompact(context);
    return Scaffold(
      body: SkyBackground(
        theme: SkyTheme.space,
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.all(compact ? 12 : 18),
            child: Column(children: [
              Row(children: [
                OutlinedButton(
                  onPressed: () => context.pop(),
                  style: OutlinedButton.styleFrom(backgroundColor: Colors.white),
                  child: const Text('← Về Luyện thi'),
                ),
                const SizedBox(width: 14),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text('🏅 Kết quả bài thi', style: titleStyle(compact ? 30 : 36, Colors.white)),
                  ),
                ),
                const Spacer(),
                OwlView(mood: _r.official >= 7 ? 'celebrating' : 'encouraging', size: 74, stage: 2),
              ]),
              const SizedBox(height: 10),
              Expanded(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SizedBox(width: compact ? 300 : 380, child: _scoreCard(compact)),
                  const SizedBox(width: 14),
                  Expanded(child: _review()),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _scoreCard(bool compact) {
    final o = _r.official;
    final color = o >= 9
        ? AppColors.success
        : o >= 7
            ? AppColors.sky
            : o >= 5
                ? AppColors.orange
                : const Color(0xFFE57373);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(26)),
      child: SingleChildScrollView(
        child: Column(children: [
          Text(widget.exam.title.replaceFirst('Đề kiểm tra ', ''),
              textAlign: TextAlign.center, style: bodyStyle(18, Colors.black54, FontWeight.w800)),
          const SizedBox(height: 10),
          Container(
            width: compact ? 118 : 150,
            height: compact ? 118 : 150,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color, boxShadow: [
              BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 22),
            ]),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('$o', style: titleStyle(compact ? 60 : 76, Colors.white)),
              Text('điểm', style: bodyStyle(20, Colors.white, FontWeight.w800)),
            ]),
          ),
          const SizedBox(height: 8),
          Text('${'⭐' * _r.stars}${'☆' * (3 - _r.stars)}', style: const TextStyle(fontSize: 40)),
          Text('Điểm chi tiết ${fmtScore(_r.score)}/10 · đúng ${_r.correct}/${_r.total} câu',
              textAlign: TextAlign.center, style: bodyStyle(18)),
          Text('Thời gian: ${fmtDuration(_r.seconds)}', style: bodyStyle(16, Colors.black54)),
          const SizedBox(height: 12),
          for (final lv in [1, 2, 3])
            if (_r.levels[lv] != null && _r.levels[lv]!.$2 > 0) _levelBar(lv, _r.levels[lv]!.$1, _r.levels[lv]!.$2),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 64,
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.orange),
              onPressed: _another,
              child: Text('📝 Làm đề khác', style: titleStyle(24, Colors.white)),
            ),
          ),
          if (widget.exam.notes.length > 1) ...[
            const SizedBox(height: 10),
            Text(widget.exam.notes.skip(1).join('\n'), style: bodyStyle(14, Colors.black45)),
          ],
        ]),
      ),
    );
  }

  Widget _levelBar(int lv, double got, double max) {
    final p = max == 0 ? 0.0 : (got / max).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(_levelNames[lv]!, style: bodyStyle(16))),
          Text('${fmtScore(got)}/${fmtScore(max)}', style: bodyStyle(16, AppColors.ink, FontWeight.w800)),
        ]),
        const SizedBox(height: 3),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
              value: p,
              minHeight: 12,
              backgroundColor: AppColors.softSky,
              color: p >= 0.8 ? AppColors.success : p >= 0.5 ? AppColors.orange : const Color(0xFFE57373)),
        ),
      ]),
    );
  }

  Widget _review() {
    final qs = {for (final q in widget.exam.questions) q.id: q};
    final items = _r.questions.where((r) => !_onlyWrong || !r.correct).toList();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.96), borderRadius: BorderRadius.circular(26)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text('📖 Xem lại bài', style: titleStyle(26)),
            ),
          ),
          FilterChip(
            label: Text('Chỉ câu chưa đúng', style: bodyStyle(17)),
            selected: _onlyWrong,
            onSelected: (v) => setState(() => _onlyWrong = v),
          ),
        ]),
        const SizedBox(height: 6),
        Expanded(
          child: items.isEmpty
              ? Center(child: Text('Bạn làm đúng hết rồi! 🎉', style: titleStyle(28)))
              : ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) => _reviewItem(items[i], qs[items[i].id]),
                ),
        ),
      ]),
    );
  }

  Widget _reviewItem(QuestionResult r, ExamQuestion? q) {
    final mark = r.correct
        ? '✅'
        : r.partial
            ? '🟡'
            : r.ungraded
                ? '⏳'
                : '❌';
    final bg = r.correct
        ? const Color(0xFFE8F5E9)
        : r.partial
            ? const Color(0xFFFFF8E1)
            : const Color(0xFFFFEBEE);
    String childText;
    if (r.blank) {
      childText = '(bỏ trống)';
    } else if (r.kind == 'mcq' && q != null) {
      final i = 'ABCD'.indexOf(r.child.isEmpty ? '?' : r.child[0]);
      childText = i >= 0 && i < q.options.length ? '${r.child[0]}. ${q.options[i]}' : r.child;
    } else {
      childText = r.child + (r.kind == 'number' && (q?.unit ?? '').isNotEmpty ? ' ${q!.unit}' : '');
    }
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(mark, style: const TextStyle(fontSize: 24)),
          const SizedBox(width: 6),
          Text('Câu ${r.no}', style: titleStyle(21)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
                '${fmtScore(r.got)}/${fmtScore(r.points)} điểm · ${_levelNames[r.level]?.split(' · ').first ?? ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: bodyStyle(15, Colors.black54)),
          ),
          if (!r.correct && q != null)
            TextButton(
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact, backgroundColor: AppColors.softThink),
              onPressed: () => _askEinstein(q),
              child: Text('🦉 Hỏi Einstein', style: bodyStyle(16)),
            ),
        ]),
        if (q != null) Text(q.text, style: bodyStyle(19)),
        const SizedBox(height: 6),
        Text('Bạn trả lời: $childText', style: bodyStyle(18, r.correct ? const Color(0xFF2E7D32) : const Color(0xFFC62828))),
        if (!r.correct) Text('Đáp án: ${r.answer}', style: bodyStyle(18, const Color(0xFF2E7D32), FontWeight.w800)),
        if (r.feedback.isNotEmpty) Text('🦉 ${r.feedback}', style: bodyStyle(17, AppColors.ink)),
        if (r.explain.isNotEmpty) Text('💡 ${r.explain}', style: bodyStyle(17, Colors.black54)),
      ]),
    );
  }
}
