import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Một mô phỏng PhET (bản tiếng Việt, đóng gói trong app – chạy không cần mạng).
/// [say]: Einstein gợi ý bé làm gì khi mở.
class PhetSim {
  final String id, emoji, title, say;
  const PhetSim(this.id, this.emoji, this.title, this.say);
  String get asset => 'assets/phet/$id.html';
}

/// PhET Interactive Simulations – University of Colorado Boulder (https://phet.colorado.edu),
/// mã nguồn https://github.com/phetsims, giấy phép CC BY 4.0. Tải bằng tool/fetch_phet.py (cùng thứ tự).
const phetCredit = 'Mô phỏng: PhET Interactive Simulations, University of Colorado Boulder (CC BY 4.0)';

const phetSims = [
  PhetSim('circuit-construction-kit-dc', '⚡', 'Lắp mạch điện',
      'Kéo pin, dây điện và bóng đèn vào để thắp sáng bóng đèn nhé!'),
  PhetSim('balancing-act', '⚖️', 'Bập bênh thăng bằng', 'Đặt các vật lên bập bênh sao cho hai bên cân bằng nhé!'),
  PhetSim('buoyancy-basics', '🛁', 'Nổi hay chìm', 'Thả các khối vào nước, xem khối nào nổi, khối nào chìm nhé!'),
  PhetSim('forces-and-motion-basics', '🪢', 'Kéo co', 'Cho các bạn kéo co, xem bên nào mạnh hơn thì thắng nhé!'),
  PhetSim('friction', '🔥', 'Ma sát nóng lên', 'Kéo quyển sách trượt qua lại, xem các hạt nóng lên thế nào nhé!'),
  PhetSim('energy-skate-park-basics', '🛹', 'Trượt ván năng lượng',
      'Thả bạn trượt ván xuống dốc, xem bạn ấy lên cao được bao nhiêu nhé!'),
  PhetSim('gravity-and-orbits', '🌍', 'Trái Đất quanh Mặt Trời',
      'Xem Trái Đất quay quanh Mặt Trời. Bạn thử tắt lực hấp dẫn xem chuyện gì xảy ra nhé!'),
  PhetSim('my-solar-system', '🪐', 'Hệ Mặt Trời của em', 'Tạo các hành tinh và xem chúng bay quanh ngôi sao nhé!'),
  PhetSim('states-of-matter-basics', '🧊', 'Rắn, lỏng, khí', 'Đun nóng rồi làm lạnh, xem các hạt chuyển động thế nào nhé!'),
  PhetSim('color-vision', '🌈', 'Trộn màu ánh sáng', 'Bật đèn đỏ, xanh lá, xanh dương để trộn ra màu mới nhé!'),
  PhetSim('balloons-and-static-electricity', '🎈', 'Bóng bay nhiễm điện',
      'Cọ quả bóng bay vào áo len rồi đưa lại gần bức tường nhé!'),
  PhetSim('faradays-electromagnetic-lab', '🧲', 'Nam châm và dòng điện',
      'Đưa nam châm qua lại cuộn dây để làm bóng đèn sáng nhé!'),
  PhetSim('pendulum-lab', '⏱️', 'Con lắc', 'Kéo con lắc ra rồi thả, xem nó đung đưa nhanh hay chậm nhé!'),
  PhetSim('wave-on-a-string', '〰️', 'Sóng trên dây', 'Lắc đầu sợi dây để tạo sóng nhé!'),
];

/// Các mô phỏng thật sự có trong bản cài (assets/phet/sims.json do tool/fetch_phet.py ghi).
final phetAvailableProvider = FutureProvider<List<PhetSim>>((ref) async {
  try {
    final ids = (jsonDecode(await rootBundle.loadString('assets/phet/sims.json')) as List).cast<String>().toSet();
    return phetSims.where((s) => ids.contains(s.id)).toList();
  } catch (_) {
    return const [];
  }
});
