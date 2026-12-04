// 📝 Luyện thi: dữ liệu đề + giao diện 3 màn (chọn đề, làm bài, kết quả) trên màn 960×600 của máy tính bảng.
import 'package:cu_to_mo/core/local_store.dart';
import 'package:cu_to_mo/core/providers.dart';
import 'package:cu_to_mo/core/sound_service.dart';
import 'package:cu_to_mo/core/tts_service.dart';
import 'package:cu_to_mo/features/exam/exam_home_screen.dart';
import 'package:cu_to_mo/features/exam/exam_models.dart';
import 'package:cu_to_mo/features/exam/exam_result_screen.dart';
import 'package:cu_to_mo/features/exam/exam_service.dart';
import 'package:cu_to_mo/features/exam/exam_take_screen.dart';
import 'package:cu_to_mo/models/app_settings.dart';
import 'package:cu_to_mo/models/child_profile.dart';
import 'package:cu_to_mo/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Tts implements TtsService {
  final said = <String>[];
  @override
  Future<void> say(String text) async => said.add(text);
  @override
  Future<void> sayEnglish(String text, {bool slow = false}) async => said.add(text);
  @override
  Future<void> stop() async {}
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Sound implements SoundService {
  @override
  dynamic noSuchMethod(Invocation i) => Future<void>.value();
}

class _Store implements LocalStore {
  final meta = <String, Object?>{};
  @override
  List<ChildProfile> profiles() => [const ChildProfile(id: 'c1', nickname: 'Bin', grade: 4, avatar: '🐱')];
  @override
  String? get activeChildId => 'c1';
  @override
  AppSettings settings() => AppSettings.fromMap(null);
  @override
  Object? metaValue(String k) => meta[k];
  @override
  String? metaString(String k) => meta[k] as String?;
  @override
  Future<void> setMeta(String k, Object? v) async => meta[k] = v;
  @override
  int secondsToday(String childId) => 0;
  @override
  int extraMinutesToday(String childId) => 0;
  @override
  Future<void> addSeconds(String childId, int s) async {}
  @override
  Future<void> saveProfile(ChildProfile p) async {}
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

Map<String, dynamic> _examJson() => {
      'id': 'ex_1',
      'subject': 'vietnamese',
      'grade': 4,
      'term': 'cuoi_hk1',
      'title': 'Đề kiểm tra Tiếng Việt lớp 4 – cuối học kì I',
      'minutes': 40,
      'passage': {'title': 'Khu vườn nhỏ', 'text': List.filled(60, 'Mỗi sáng bà tưới rau ngoài vườn.').join(' ')},
      'notes': ['Theo TT27.', 'Bài kiểm tra thật còn phần Đọc thành tiếng và Viết.'],
      'parts': [
        {
          'title': 'A. ĐỌC HIỂU (5 điểm)',
          'intro': 'Đọc bài rồi trả lời câu hỏi.',
          'reading': true,
          'questions': [
            {
              'id': 'q1',
              'no': 1,
              'kind': 'mcq',
              'level': 1,
              'points': 0.5,
              'text': 'Ai tưới rau mỗi sáng trong khu vườn nhỏ sau nhà bếp của gia đình bạn Quân?',
              'options': ['Bà nội của Quân, người chăm chỉ nhất nhà', 'Mẹ', 'Bố', 'Quân'],
              'unit': ''
            },
            {
              'id': 'q2',
              'no': 2,
              'kind': 'text',
              'level': 3,
              'points': 1.0,
              'text': 'Em rút ra bài học gì?',
              'options': [],
              'unit': ''
            },
          ]
        },
        {
          'title': 'B. LUYỆN TỪ VÀ CÂU (5 điểm)',
          'intro': '',
          'reading': false,
          'questions': [
            {
              'id': 'q3',
              'no': 3,
              'kind': 'number',
              'level': 2,
              'points': 2.0,
              'text': 'Câu "Bà tưới rau." có mấy tiếng?',
              'options': [],
              'unit': 'tiếng'
            },
          ]
        },
      ],
    };

Future<ProviderContainer> _pump(WidgetTester tester, Widget child, _Tts tts) async {
  tester.view.physicalSize = const Size(1920, 1200); // 960×600 điểm (Masstel Tab 10 Edu)
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(overrides: [
    localStoreProvider.overrideWithValue(_Store()),
    ttsProvider.overrideWithValue(tts),
    soundProvider.overrideWithValue(_Sound()),
  ]);
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: MaterialApp(home: child)));
  await tester.pump(const Duration(milliseconds: 300));
  return container;
}

void main() {
  setUp(() => useGoogleFonts = false);

  test('môn và kì theo lớp (TT27), kì hiện tại theo tháng', () {
    expect(examSubjects(1).map((s) => s.key), ['math', 'vietnamese']);
    expect(examSubjects(3).map((s) => s.key), ['math', 'vietnamese', 'english']);
    expect(examSubjects(5).length, 5);
    expect(examSubjects(4).first.terms.length, 4);
    expect(currentTerm(['cuoi_hk1', 'cuoi_hk2'], DateTime(2026, 12, 4)), 'cuoi_hk1');
    expect(currentTerm(['giua_hk1', 'cuoi_hk1', 'giua_hk2', 'cuoi_hk2'], DateTime(2026, 3, 1)), 'giua_hk2');
    expect(currentTerm(['cuoi_hk1', 'cuoi_hk2'], DateTime(2026, 10, 1)), 'cuoi_hk1');
    expect(currentTerm(['cuoi_hk1', 'cuoi_hk2'], DateTime(2026, 7, 1)), 'cuoi_hk2');
    expect(fmtScore(7.75), '7,75');
    expect(fmtScore(8), '8');
    expect(fmtScore(6.5), '6,5');
  });

  test('đọc đề và kết quả từ máy chủ', () {
    final e = Exam.fromJson(_examJson());
    expect(e.questions.length, 3);
    expect(e.questions.first.reading, isTrue);
    expect(e.questions.last.unit, 'tiếng');
    final r = ExamResult.fromJson({
      'score': 7.75,
      'official': 8,
      'stars': 2,
      'correct': 2,
      'total': 3,
      'seconds': 1500,
      'levels': {
        '1': {'got': 0.5, 'max': 0.5},
        '2': {'got': 2.0, 'max': 2.0},
        '3': {'got': 0.25, 'max': 1.0}
      },
      'questions': [
        {'id': 'q1', 'no': 1, 'kind': 'mcq', 'level': 1, 'points': 0.5, 'got': 0.5, 'correct': true, 'child': 'A',
          'answer': 'A. Bà nội', 'explain': 'Bài viết vậy.'},
      ],
    });
    expect(r.levels[3], (0.25, 1.0));
    expect(r.questions.single.correct, isTrue);
  });

  testWidgets('màn chọn đề vừa màn 960×600, nút Bắt đầu luôn hiện', (tester) async {
    final tts = _Tts();
    await _pump(tester, const ExamHomeScreen(), tts);
    expect(find.text('📝 Luyện thi lớp 4'), findsOneWidget);
    expect(find.text('Lịch sử và Địa lí'), findsOneWidget);
    expect(find.text('Giữa học kì I'), findsOneWidget);
    expect(find.text('▶  Bắt đầu làm bài'), findsOneWidget);
    expect(tester.getRect(find.text('▶  Bắt đầu làm bài')).bottom, lessThan(600));
    await tester.tap(find.text('Khoa học'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Giữa học kì I'), findsNothing); // Khoa học không có giữa kì
    expect(tester.takeException(), isNull);
  });

  testWidgets('làm bài: trắc nghiệm, tự luận, bàn phím số, đồng hồ, lưu bài dở', (tester) async {
    final tts = _Tts();
    final now = DateTime.now();
    final draft = ExamDraft(Exam.fromJson(_examJson()), const {}, now, now.add(const Duration(minutes: 40)), 0);
    final c = await _pump(tester, ExamTakeScreen(draft: draft), tts);
    expect(find.textContaining('⏱ 39:5'), findsOneWidget);
    expect(find.text('Khu vườn nhỏ'), findsOneWidget); // câu đọc hiểu → hiện bài đọc bên cạnh
    expect(find.text('Đã làm 0/3'), findsOneWidget);
    await tester.ensureVisible(find.text('Mẹ'));
    await tester.pump();
    await tester.tap(find.text('Mẹ'));
    await tester.pump();
    expect(find.text('Đã làm 1/3'), findsOneWidget);
    await tester.tap(find.text('Câu sau →'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byType(TextField), 'Phải chăm chỉ.');
    await tester.pump();
    await tester.tap(find.text('Câu sau →'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Khu vườn nhỏ'), findsNothing); // phần B không có bài đọc
    for (final k in ['1', '2', '⌫', '4']) {
      await tester.ensureVisible(find.widgetWithText(FilledButton, k));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, k));
      await tester.pump();
    }
    expect(find.text('14'), findsOneWidget);
    expect(find.text('tiếng'), findsOneWidget);
    expect(find.text('Đã làm 3/3'), findsOneWidget);
    final saved = c.read(examServiceProvider).draft('c1')!;
    expect(saved.answers, {'q1': 'B', 'q2': 'Phải chăm chỉ.', 'q3': '14'});
    expect(saved.index, 2);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox()); // đóng màn → dừng đồng hồ
    c.dispose(); // tắt đồng hồ tính giờ học
  });

  testWidgets('kết quả: điểm, sao, mức, xem lại câu sai', (tester) async {
    final tts = _Tts();
    final exam = Exam.fromJson(_examJson());
    final res = ExamResult.fromJson({
      'score': 6.5,
      'official': 7,
      'stars': 2,
      'correct': 1,
      'total': 3,
      'seconds': 1830,
      'levels': {
        '1': {'got': 0.0, 'max': 0.5},
        '2': {'got': 2.0, 'max': 2.0},
        '3': {'got': 0.5, 'max': 1.0}
      },
      'questions': [
        {'id': 'q1', 'no': 1, 'kind': 'mcq', 'level': 1, 'points': 0.5, 'got': 0, 'correct': false, 'child': 'B',
          'answer': 'A. Bà nội của Quân', 'explain': 'Bài đọc nói bà tưới rau.'},
        {'id': 'q2', 'no': 2, 'kind': 'text', 'level': 3, 'points': 1.0, 'got': 0.5, 'correct': false,
          'partial': true, 'child': 'Phải chăm chỉ.', 'answer': 'Cần chăm chỉ lao động.', 'explain': '',
          'feedback': 'Con nêu đúng ý nhưng còn ngắn.'},
        {'id': 'q3', 'no': 3, 'kind': 'number', 'level': 2, 'points': 2.0, 'got': 2.0, 'correct': true,
          'child': '3', 'answer': '3 tiếng', 'explain': ''},
      ],
    });
    await _pump(tester, ExamResultScreen(exam: exam, result: res, answers: const {}), tts);
    expect(find.text('7'), findsOneWidget);
    expect(find.textContaining('6,5/10'), findsOneWidget);
    expect(find.text('Bạn trả lời: B. Mẹ'), findsOneWidget);
    expect(find.text('Đáp án: A. Bà nội của Quân'), findsOneWidget);
    expect(find.textContaining('30 phút 30 giây'), findsOneWidget);
    expect(tts.said.first, contains('7 điểm'));
    await tester.tap(find.text('Chỉ câu chưa đúng'));
    await tester.pump();
    expect(find.text('Câu 3'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
