import 'package:cu_to_mo/core/metrics.dart';
import 'package:cu_to_mo/core/updater.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('số đo tốc độ: trung vị 30 lần gần nhất; lỗi gửi một lần, không trùng', () {
    for (final ms in [900, 2100, 1500, 30000, 1200]) {
      Metrics.add('server', ms);
    }
    expect(Metrics.medians()['server'], 1500);
    for (var i = 0; i < 40; i++) {
      Metrics.add('voice', 100);
    }
    expect(Metrics.medians()['voice'], 100);
    Metrics.error('Lỗi A\nchi tiết dài');
    Metrics.error('Lỗi A');
    expect(Metrics.takeErrors(), ['Lỗi A']);
    expect(Metrics.takeErrors(), isEmpty);
  });

  test('trạng thái cập nhật có câu dễ hiểu cho bố mẹ', () {
    expect(const UpdateState(phase: UpdatePhase.downloading, latest: 60, progress: 0.42).label,
        'Đang tải bản #60 (42%)');
    expect(const UpdateState(phase: UpdatePhase.ready, latest: 60).label, contains('sẵn sàng'));
  });
}
