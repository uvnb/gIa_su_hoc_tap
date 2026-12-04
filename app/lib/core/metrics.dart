/// Số đo tốc độ + lỗi gần đây (gửi kèm tình trạng máy cho trang theo dõi từ xa). Không có nội dung học của bé.
class Metrics {
  static final _perf = <String, List<int>>{};
  static final _errors = <String>[];

  /// [key]: 'server' (máy chủ trả lời), 'voice' (từ lúc gọi nói tới lúc phát), 'stt' (micro chép lời).
  static void add(String key, int ms) {
    final l = _perf.putIfAbsent(key, () => []);
    l.add(ms);
    if (l.length > 30) l.removeAt(0);
  }

  /// Trung vị 30 lần gần nhất của từng loại.
  static Map<String, int> medians() => {
        for (final e in _perf.entries)
          if (e.value.isNotEmpty) e.key: (List.of(e.value)..sort())[e.value.length ~/ 2],
      };

  static void error(Object e) {
    var m = '$e'.split('\n').first.trim();
    if (m.isEmpty) return;
    if (m.length > 300) m = m.substring(0, 300);
    if (_errors.length < 20 && !_errors.contains(m)) _errors.add(m);
  }

  /// Lấy (và xóa) các lỗi chưa gửi.
  static List<String> takeErrors() {
    final out = List.of(_errors);
    _errors.clear();
    return out;
  }
}
