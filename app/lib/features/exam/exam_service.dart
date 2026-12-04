import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import 'exam_models.dart';

/// Bài đang làm dở (lưu trên máy): tắt app / hết pin giữa chừng vẫn làm tiếp được, đồng hồ vẫn chạy theo giờ thật.
class ExamDraft {
  final Exam exam;
  final Map<String, String> answers;
  final DateTime startedAt, deadline;
  final int index;
  const ExamDraft(this.exam, this.answers, this.startedAt, this.deadline, this.index);

  Duration get left => deadline.difference(DateTime.now());
}

class ExamService {
  ExamService(this._ref);
  final Ref _ref;

  /// Đang làm bài → bộ cập nhật app không tải bản mới (khỏi tranh mạng lúc nộp bài).
  static bool inExam = false;

  final Map<String, Future<Map<String, dynamic>>> _pending = {};
  final Map<String, Map<String, dynamic>> _ready = {};

  String _kind(int grade, String subject, String term) => '$subject-$grade-$term';

  Future<Map<String, dynamic>> _fetch(int grade, String subject, String term, bool fresh) async {
    final dev = await _ref.read(deviceServiceProvider).ensureRegistered() ?? '';
    return _ref
        .read(apiProvider)
        .examNew(deviceId: dev, grade: grade, subject: subject, term: term, fresh: fresh);
  }

  /// Tải sẵn đề khi bé vừa chọn môn/kì → bấm "Bắt đầu" là có đề ngay.
  void prefetch(int grade, String subject, String term) {
    final k = _kind(grade, subject, term);
    if (_ready.containsKey(k) || _pending.containsKey(k)) return;
    final f = _fetch(grade, subject, term, false);
    _pending[k] = f;
    f.then((m) => _ready[k] = m).catchError((Object e) {
      debugPrint('Tải trước đề lỗi: $e');
      return <String, dynamic>{};
    }).whenComplete(() => _pending.remove(k));
  }

  bool isReady(int grade, String subject, String term) => _ready.containsKey(_kind(grade, subject, term));

  Future<Exam> take(int grade, String subject, String term, {bool fresh = false}) async {
    final k = _kind(grade, subject, term);
    Map<String, dynamic>? m = _ready.remove(k);
    if (m == null && _pending[k] != null) {
      try {
        m = await _pending[k];
        _ready.remove(k);
      } catch (_) {}
    }
    if (m == null || m.isEmpty) m = await _fetch(grade, subject, term, fresh);
    return Exam.fromJson(m);
  }

  Future<ExamResult> submit(Exam exam, Map<String, String> answers, int seconds) async {
    final dev = await _ref.read(deviceServiceProvider).ensureRegistered() ?? '';
    final m = await _ref
        .read(apiProvider)
        .examSubmit(examId: exam.id, deviceId: dev, answers: answers, seconds: seconds);
    return ExamResult.fromJson(m);
  }

  // ---------------------------------------------------------------- lịch sử điểm (trên máy)
  String _histKey(String childId) => 'exam_hist|$childId';
  String _draftKey(String childId) => 'exam_draft|$childId';

  List<ExamHistoryEntry> history(String childId) {
    final raw = _ref.read(localStoreProvider).metaValue(_histKey(childId));
    if (raw is! List) return const [];
    return [for (final m in raw.whereType<Map>()) ExamHistoryEntry.fromMap(m)]..sort((a, b) => b.at.compareTo(a.at));
  }

  Future<void> addHistory(String childId, ExamHistoryEntry e) async {
    final list = [for (final h in history(childId)) h.toMap()];
    list.insert(0, e.toMap());
    await _ref.read(localStoreProvider).setMeta(_histKey(childId), list.take(60).toList());
  }

  // ---------------------------------------------------------------- bài làm dở
  ExamDraft? draft(String childId) {
    final raw = _ref.read(localStoreProvider).metaString(_draftKey(childId));
    if (raw == null) return null;
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return ExamDraft(
        Exam.fromJson(Map<String, dynamic>.from(m['exam'] as Map)),
        Map<String, String>.from(m['answers'] as Map),
        DateTime.fromMillisecondsSinceEpoch(m['started'] as int),
        DateTime.fromMillisecondsSinceEpoch(m['deadline'] as int),
        (m['index'] as int?) ?? 0,
      );
    } catch (e) {
      debugPrint('Bài làm dở hỏng: $e');
      return null;
    }
  }

  Future<void> saveDraft(String childId, ExamDraft d) => _ref.read(localStoreProvider).setMeta(
      _draftKey(childId),
      jsonEncode({
        'exam': d.exam.raw,
        'answers': d.answers,
        'started': d.startedAt.millisecondsSinceEpoch,
        'deadline': d.deadline.millisecondsSinceEpoch,
        'index': d.index,
      }));

  Future<void> clearDraft(String childId) => _ref.read(localStoreProvider).setMeta(_draftKey(childId), null);
}

final examServiceProvider = Provider<ExamService>((ref) => ExamService(ref));

/// Môn Einstein hướng dẫn khi bé bấm "Hỏi Einstein câu này".
String tutorSubjectFor(String examSubject) => switch (examSubject) {
      'history_geo' => 'vietnam',
      'science' => 'science',
      'english' => 'english',
      'vietnamese' => 'vietnamese',
      _ => 'math',
    };
