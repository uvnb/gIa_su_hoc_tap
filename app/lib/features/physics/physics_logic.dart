import 'dart:math' as math;

import 'engine3d.dart';

/// Phần "tính toán vật lý" của các hoạt cảnh – tách riêng để kiểm thử.

// ------------------------------------------------------------------ ⚡ Mạch điện
enum CircuitPart { battery, bulb, switcher, copper, key, eraser, pencil }

class CircuitPartInfo {
  final CircuitPart id;
  final String emoji, name;
  final String slot; // power | lamp | switch | gap
  final bool conductor; // vật dẫn điện (đặt vào chỗ hở)
  const CircuitPartInfo(this.id, this.emoji, this.name, this.slot, {this.conductor = false});
}

const circuitParts = [
  CircuitPartInfo(CircuitPart.battery, '🔋', 'Pin', 'power'),
  CircuitPartInfo(CircuitPart.bulb, '💡', 'Bóng đèn', 'lamp'),
  CircuitPartInfo(CircuitPart.switcher, '🔘', 'Công tắc', 'switch'),
  CircuitPartInfo(CircuitPart.copper, '🪢', 'Dây đồng', 'gap', conductor: true),
  CircuitPartInfo(CircuitPart.key, '🔑', 'Chìa khóa sắt', 'gap', conductor: true),
  CircuitPartInfo(CircuitPart.eraser, '🧽', 'Cục tẩy', 'gap'),
  CircuitPartInfo(CircuitPart.pencil, '✏️', 'Bút chì gỗ', 'gap'),
];

CircuitPartInfo circuitInfo(CircuitPart p) => circuitParts.firstWhere((x) => x.id == p);

/// Đèn sáng khi mạch KÍN: có pin, có bóng, công tắc đang bật, chỗ hở được nối bằng vật dẫn điện.
bool circuitClosed(Map<String, CircuitPart> slots, {required bool switchOn}) {
  final gap = slots['gap'];
  return slots['power'] == CircuitPart.battery &&
      slots['lamp'] == CircuitPart.bulb &&
      slots['switch'] == CircuitPart.switcher &&
      switchOn &&
      gap != null &&
      circuitInfo(gap).conductor;
}

// ------------------------------------------------------------------ ⚖️ Đòn bẩy (bập bênh)
/// Vị trí -3..3 (âm = bên trái, 0 = điểm tựa) → khối lượng (kg) đặt ở đó.
int seesawTorque(Map<int, int> placed) => placed.entries.fold(0, (s, e) => s + e.key * e.value);

/// Góc nghiêng (radian): bên nào "nặng" hơn (khối lượng × khoảng cách) thì chúi xuống.
double seesawAngle(Map<int, int> placed) => (-seesawTorque(placed) * 0.05).clamp(-0.3, 0.3).toDouble();

bool seesawBalanced(Map<int, int> placed) =>
    placed.keys.any((k) => k < 0) && placed.keys.any((k) => k > 0) && seesawTorque(placed) == 0;

// ------------------------------------------------------------------ 🛁 Nổi hay chìm
class FloatItem {
  final String id, emoji, name;
  final double density; // g/cm³ – nước = 1
  final double size;
  final int color;
  const FloatItem(this.id, this.emoji, this.name, this.density, this.size, this.color);
  bool get floats => density < 1.0;
}

const floatItems = [
  FloatItem('wood', '🪵', 'Khúc gỗ', 0.6, 0.55, 0xFFB5793F),
  FloatItem('stone', '🪨', 'Hòn đá', 2.6, 0.42, 0xFF8D8D8D),
  FloatItem('apple', '🍎', 'Quả táo', 0.85, 0.4, 0xFFE0453A),
  FloatItem('coin', '🪙', 'Đồng xu', 8.9, 0.28, 0xFFF2C14E),
  FloatItem('ball', '⚽', 'Quả bóng', 0.1, 0.5, 0xFFF5F5F5),
  FloatItem('ice', '🧊', 'Cục nước đá', 0.92, 0.42, 0xFFBDE7FF),
  FloatItem('nail', '🔩', 'Đinh sắt', 7.8, 0.3, 0xFF6E7B8B),
];

/// Phần chìm dưới nước của vật nổi (0..1) ≈ khối lượng riêng so với nước.
double submergedFraction(FloatItem it) => it.floats ? it.density : 1.0;

// ------------------------------------------------------------------ 🛝 Dốc nghiêng & ma sát
class Surface {
  final String id, emoji, name;
  final double mu; // hệ số ma sát
  final int color;
  const Surface(this.id, this.emoji, this.name, this.mu, this.color);
}

const surfaces = [
  Surface('ice', '🧊', 'Băng', 0.03, 0xFFCDEFFF),
  Surface('wood', '🪵', 'Gỗ', 0.2, 0xFFC8955C),
  Surface('carpet', '🧶', 'Thảm', 0.45, 0xFFB85C8A),
];

const rampLength = 4.0; // chiều dài mặt dốc (m trong cảnh)
const floorLength = 9.0; // sàn phía trước dốc
const g = 9.8;

class RampRun {
  final bool moves; // dốc quá thoải / ma sát quá lớn → xe đứng yên
  final double tRamp, vBottom, floorDist, tFloor;
  const RampRun(this.moves, this.tRamp, this.vBottom, this.floorDist, this.tFloor);
  bool get offTheEnd => floorDist > floorLength;
  double get totalTime => tRamp + tFloor;
}

RampRun simulateRamp(double angleDeg, double mu) {
  final th = angleDeg * math.pi / 180;
  final a1 = g * (math.sin(th) - mu * math.cos(th));
  if (a1 <= 0.05) return const RampRun(false, 0, 0, 0, 0);
  final t1 = math.sqrt(2 * rampLength / a1);
  final v = a1 * t1;
  final a2 = math.max(mu, 0.01) * g;
  final dist = v * v / (2 * a2);
  final tf = math.min(v / a2, 6.0);
  return RampRun(true, t1, v, dist, tf);
}

/// Quãng đường (dọc theo dốc rồi sàn) của xe tại thời điểm [t].
({bool onRamp, double s}) rampPosition(RampRun r, double angleDeg, double mu, double t) {
  if (!r.moves) return (onRamp: true, s: 0);
  final th = angleDeg * math.pi / 180;
  final a1 = g * (math.sin(th) - mu * math.cos(th));
  if (t <= r.tRamp) return (onRamp: true, s: 0.5 * a1 * t * t);
  final tt = math.min(t - r.tRamp, r.tFloor);
  final a2 = math.max(mu, 0.01) * g;
  return (onRamp: false, s: math.min(r.vBottom * tt - 0.5 * a2 * tt * tt, r.floorDist));
}

// ------------------------------------------------------------------ 🔦 Ánh sáng & bóng đổ
/// Chiếu điểm [p] từ ngọn đèn (điểm) [lamp] xuống mặt đất y = 0.
V3? projectToGround(V3 lamp, V3 p) {
  if (lamp.y <= p.y + 1e-6) return null; // đèn thấp hơn vật → bóng dài vô tận
  final t = lamp.y / (lamp.y - p.y);
  return lamp + (p - lamp) * t;
}

/// Bao lồi (trên mặt phẳng xz) – hình dạng bóng đổ của một khối.
List<V3> convexHullXZ(List<V3> pts) {
  final ps = [...pts]..sort((a, b) => a.x != b.x ? a.x.compareTo(b.x) : a.z.compareTo(b.z));
  if (ps.length < 3) return ps;
  double cross(V3 o, V3 a, V3 b) => (a.x - o.x) * (b.z - o.z) - (a.z - o.z) * (b.x - o.x);
  final lower = <V3>[], upper = <V3>[];
  for (final p in ps) {
    while (lower.length >= 2 && cross(lower[lower.length - 2], lower.last, p) <= 0) {
      lower.removeLast();
    }
    lower.add(p);
  }
  for (final p in ps.reversed) {
    while (upper.length >= 2 && cross(upper[upper.length - 2], upper.last, p) <= 0) {
      upper.removeLast();
    }
    upper.add(p);
  }
  return [...lower..removeLast(), ...upper..removeLast()];
}

/// Độ dài bóng của một cây gậy cao [h] đặt ở gốc toạ độ, đèn ở độ cao [lampH], cách xa [lampD].
double shadowLength(double h, double lampH, double lampD) {
  if (lampH <= h) return double.infinity;
  return lampD * h / (lampH - h);
}

// ------------------------------------------------------------------ ☀️ Mặt trời & bóng đổ
/// Góc mặt trời trên cung trời theo giờ (6h mọc ở phía đông, 12h cao nhất, 18h lặn ở phía tây).
double sunArc(double hour) => (math.pi * (hour - 6) / 12).clamp(0.2, math.pi - 0.2).toDouble();

/// Vị trí mặt trời trong cảnh (đông = +x).
V3 sunPosition(double hour, {double r = 8}) {
  final a = sunArc(hour);
  return V3(r * math.cos(a), r * math.sin(a), -1.5);
}

/// Bóng của một cây gậy dài gấp mấy lần chiều cao (mặt trời càng thấp, bóng càng dài).
double sunShadowRatio(double hour) => math.cos(sunArc(hour)).abs() / math.sin(sunArc(hour));

/// Chiếu điểm [p] xuống đất theo tia nắng song song hướng [dir] (dir.y < 0).
V3 projectAlong(V3 dir, V3 p) => p - dir * (p.y / dir.y);
