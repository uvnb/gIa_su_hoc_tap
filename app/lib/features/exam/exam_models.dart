/// 📝 Luyện thi – dữ liệu đề, kết quả và lịch sử (đề theo cấu trúc kiểm tra định kì TT27/2020/TT-BGDĐT).
library;

class ExamSubject {
  final String key, name, emoji;
  final List<String> terms;
  final int minutes;
  const ExamSubject(this.key, this.name, this.emoji, this.terms, this.minutes);
}

const termNames = {
  'giua_hk1': 'Giữa học kì I',
  'cuoi_hk1': 'Cuối học kì I',
  'giua_hk2': 'Giữa học kì II',
  'cuoi_hk2': 'Cuối năm học',
};

/// Môn có bài kiểm tra định kì theo lớp (TT27): lớp 1–2 Toán, Tiếng Việt; lớp 3 thêm Tiếng Anh;
/// lớp 4–5 thêm Khoa học, Lịch sử và Địa lí; giữa kì chỉ có Toán, Tiếng Việt lớp 4–5.
List<ExamSubject> examSubjects(int grade) {
  final four = grade >= 4 ? ['giua_hk1', 'cuoi_hk1', 'giua_hk2', 'cuoi_hk2'] : ['cuoi_hk1', 'cuoi_hk2'];
  const two = ['cuoi_hk1', 'cuoi_hk2'];
  final mathMin = grade == 1 || grade == 2 ? 35 : 40;
  final vietMin = grade == 1 || grade == 2 ? 35 : 40;
  return [
    ExamSubject('math', 'Toán', '🔢', four, mathMin),
    ExamSubject('vietnamese', 'Tiếng Việt', '📖', four, vietMin),
    if (grade >= 3) const ExamSubject('english', 'Tiếng Anh', '🔤', two, 35),
    if (grade >= 4) const ExamSubject('science', 'Khoa học', '🔬', two, 40),
    if (grade >= 4) const ExamSubject('history_geo', 'Lịch sử và Địa lí', '🗺️', two, 40),
  ];
}

/// Kì đang tới theo lịch năm học (tháng 9–10 giữa kì I, 11–1 cuối kì I, 2–3 giữa kì II, còn lại cuối năm).
String currentTerm(List<String> terms, [DateTime? now]) {
  final m = (now ?? DateTime.now()).month;
  final want = (m == 9 || m == 10)
      ? 'giua_hk1'
      : (m >= 11 || m == 1)
          ? 'cuoi_hk1'
          : (m == 2 || m == 3)
              ? 'giua_hk2'
              : 'cuoi_hk2';
  if (terms.contains(want)) return want;
  return want.endsWith('hk1') ? 'cuoi_hk1' : 'cuoi_hk2';
}

class ExamQuestion {
  final String id, kind, text, unit;
  final int no, level;
  final double points;
  final List<String> options;
  final bool reading;
  const ExamQuestion(
      {required this.id,
      required this.kind,
      required this.text,
      required this.unit,
      required this.no,
      required this.level,
      required this.points,
      required this.options,
      required this.reading});
}

class ExamPart {
  final String title, intro;
  final bool reading;
  final List<ExamQuestion> questions;
  const ExamPart(this.title, this.intro, this.reading, this.questions);
}

class Exam {
  final String id, subject, term, title;
  final int grade, minutes;
  final String? passageTitle, passage;
  final List<ExamPart> parts;
  final List<String> notes;
  final Map<String, dynamic> raw;
  const Exam(
      {required this.id,
      required this.subject,
      required this.term,
      required this.title,
      required this.grade,
      required this.minutes,
      required this.passageTitle,
      required this.passage,
      required this.parts,
      required this.notes,
      required this.raw});

  List<ExamQuestion> get questions => [for (final p in parts) ...p.questions];

  factory Exam.fromJson(Map<String, dynamic> j) {
    final p = j['passage'] as Map?;
    final parts = <ExamPart>[];
    for (final pm in (j['parts'] as List? ?? const [])) {
      final m = pm as Map;
      final reading = m['reading'] == true;
      parts.add(ExamPart(
        '${m['title'] ?? ''}',
        '${m['intro'] ?? ''}',
        reading,
        [
          for (final qm in (m['questions'] as List? ?? const []))
            ExamQuestion(
              id: '${(qm as Map)['id']}',
              kind: '${qm['kind']}',
              text: '${qm['text'] ?? ''}',
              unit: '${qm['unit'] ?? ''}',
              no: (qm['no'] as num?)?.toInt() ?? 0,
              level: (qm['level'] as num?)?.toInt() ?? 1,
              points: (qm['points'] as num?)?.toDouble() ?? 0,
              options: [for (final o in (qm['options'] as List? ?? const [])) '$o'],
              reading: reading,
            ),
        ],
      ));
    }
    return Exam(
      id: '${j['id']}',
      subject: '${j['subject']}',
      term: '${j['term']}',
      title: '${j['title'] ?? ''}',
      grade: (j['grade'] as num?)?.toInt() ?? 1,
      minutes: (j['minutes'] as num?)?.toInt() ?? 40,
      passageTitle: p == null ? null : '${p['title'] ?? ''}',
      passage: p == null ? null : '${p['text'] ?? ''}',
      parts: parts,
      notes: [for (final n in (j['notes'] as List? ?? const [])) '$n'],
      raw: j,
    );
  }
}

class QuestionResult {
  final String id, kind, child, answer, explain, feedback;
  final int no, level;
  final double points, got;
  final bool correct, blank, partial, ungraded;
  const QuestionResult(
      {required this.id,
      required this.kind,
      required this.child,
      required this.answer,
      required this.explain,
      required this.feedback,
      required this.no,
      required this.level,
      required this.points,
      required this.got,
      required this.correct,
      required this.blank,
      required this.partial,
      required this.ungraded});

  factory QuestionResult.fromJson(Map j) => QuestionResult(
        id: '${j['id']}',
        kind: '${j['kind']}',
        child: '${j['child'] ?? ''}',
        answer: '${j['answer'] ?? ''}',
        explain: '${j['explain'] ?? ''}',
        feedback: '${j['feedback'] ?? ''}',
        no: (j['no'] as num?)?.toInt() ?? 0,
        level: (j['level'] as num?)?.toInt() ?? 1,
        points: (j['points'] as num?)?.toDouble() ?? 0,
        got: (j['got'] as num?)?.toDouble() ?? 0,
        correct: j['correct'] == true,
        blank: j['blank'] == true,
        partial: j['partial'] == true,
        ungraded: j['ungraded'] == true,
      );
}

class ExamResult {
  final double score;
  final int official, stars, correct, total, seconds;
  final Map<int, (double, double)> levels; // mức → (đạt, tối đa)
  final List<QuestionResult> questions;
  const ExamResult(
      {required this.score,
      required this.official,
      required this.stars,
      required this.correct,
      required this.total,
      required this.seconds,
      required this.levels,
      required this.questions});

  factory ExamResult.fromJson(Map<String, dynamic> j) {
    final lv = <int, (double, double)>{};
    (j['levels'] as Map? ?? const {}).forEach((k, v) {
      final m = v as Map;
      lv[int.tryParse('$k') ?? 1] = (((m['got'] as num?) ?? 0).toDouble(), ((m['max'] as num?) ?? 0).toDouble());
    });
    return ExamResult(
      score: ((j['score'] as num?) ?? 0).toDouble(),
      official: (j['official'] as num?)?.toInt() ?? 1,
      stars: (j['stars'] as num?)?.toInt() ?? 0,
      correct: (j['correct'] as num?)?.toInt() ?? 0,
      total: (j['total'] as num?)?.toInt() ?? 0,
      seconds: (j['seconds'] as num?)?.toInt() ?? 0,
      levels: lv,
      questions: [for (final q in (j['questions'] as List? ?? const [])) QuestionResult.fromJson(q as Map)],
    );
  }
}

/// Một lần thi đã nộp (lưu trên máy để bé/bố mẹ xem lại tiến bộ).
class ExamHistoryEntry {
  final String subject, term, title;
  final int grade, official, stars, seconds;
  final double score;
  final DateTime at;
  const ExamHistoryEntry(
      {required this.subject,
      required this.term,
      required this.title,
      required this.grade,
      required this.official,
      required this.stars,
      required this.seconds,
      required this.score,
      required this.at});

  Map<String, dynamic> toMap() => {
        'subject': subject,
        'term': term,
        'title': title,
        'grade': grade,
        'official': official,
        'stars': stars,
        'seconds': seconds,
        'score': score,
        'at': at.millisecondsSinceEpoch,
      };

  factory ExamHistoryEntry.fromMap(Map m) => ExamHistoryEntry(
        subject: '${m['subject']}',
        term: '${m['term']}',
        title: '${m['title'] ?? ''}',
        grade: (m['grade'] as num?)?.toInt() ?? 1,
        official: (m['official'] as num?)?.toInt() ?? 1,
        stars: (m['stars'] as num?)?.toInt() ?? 0,
        seconds: (m['seconds'] as num?)?.toInt() ?? 0,
        score: ((m['score'] as num?) ?? 0).toDouble(),
        at: DateTime.fromMillisecondsSinceEpoch((m['at'] as num?)?.toInt() ?? 0),
      );
}

/// "7,75" – điểm kiểu Việt Nam.
String fmtScore(double s) {
  final t = s == s.roundToDouble() ? s.toStringAsFixed(0) : s.toStringAsFixed(2).replaceAll(RegExp(r'0$'), '');
  return t.replaceAll('.', ',');
}

String fmtDuration(int seconds) {
  final m = seconds ~/ 60, s = seconds % 60;
  return '$m phút ${s.toString().padLeft(2, '0')} giây';
}
