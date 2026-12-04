import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Ảnh vũ trụ dùng chung: nền tinh vân + bản đồ bề mặt hành tinh thật.
/// Bản đồ hành tinh: Solar System Scope (https://www.solarsystemscope.com/textures/, CC BY 4.0),
/// dựa trên dữ liệu NASA. Nền tinh vân: tự tạo (tool trong scratchpad, nhiễu fBm + sao).
class SpaceArt {
  SpaceArt._(this.nebula, this.ring, this.planets);
  final ui.Image nebula;
  final ui.Image ring;
  final Map<String, ui.Image> planets;

  static const credit = 'Ảnh hành tinh: Solar System Scope (CC BY 4.0), dữ liệu NASA';

  static SpaceArt? current; // đã nạp xong (đọc đồng bộ khi vẽ)
  static Future<SpaceArt?>? _loading;

  /// Nạp một lần (giải mã trên luồng nền của engine); lỗi → null, cảnh vẫn vẽ được (không có ảnh).
  static Future<SpaceArt?> load() => _loading ??= _load();

  static Future<SpaceArt?> _load() async {
    try {
      final names = voyagePlanets.map((p) => p.id).toList();
      final imgs = await Future.wait([
        _image('assets/space/nebula.jpg'),
        _image('assets/space/saturn_ring.png'),
        for (final n in names) _image('assets/space/$n.jpg'),
      ]);
      current = SpaceArt._(imgs[0], imgs[1], {for (var i = 0; i < names.length; i++) names[i]: imgs[i + 2]});
      return current;
    } catch (e) {
      debugPrint('Không nạp được ảnh vũ trụ: $e');
      return null;
    }
  }

  static Future<ui.Image> _image(String asset) async {
    final data = await rootBundle.load(asset);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    return (await codec.getNextFrame()).image;
  }
}

/// Một điểm dừng trên chuyến bay. [fact] Einstein đọc khi bé chạm vào hành tinh.
class PlanetInfo {
  final String id, name, fact;
  final double tilt; // nghiêng trục (radian, trên mặt phẳng màn hình)
  final double spin; // vòng quay mỗi giây (phần của bản đồ)
  final Color? glow; // khí quyển
  final bool ring;
  const PlanetInfo(this.id, this.name, this.fact,
      {this.tilt = 0, this.spin = 0.01, this.glow, this.ring = false});
}

const voyagePlanets = [
  PlanetInfo('earth', 'Trái Đất',
      'Trái Đất là ngôi nhà của chúng ta, hành tinh duy nhất có sự sống mà con người biết. Gần ba phần tư bề mặt là nước!',
      tilt: 0.41, spin: 0.012, glow: Color(0xFF6EC6FF)),
  PlanetInfo('moon', 'Mặt Trăng',
      'Mặt Trăng không tự phát sáng, nó hắt lại ánh sáng Mặt Trời. Trên Mặt Trăng, bạn nhảy cao gấp khoảng sáu lần!',
      tilt: 0.1, spin: 0.008),
  PlanetInfo('venus', 'Sao Kim',
      'Sao Kim là hành tinh nóng nhất Hệ Mặt Trời, còn nóng hơn cả lò nướng bánh!',
      tilt: 0.05, spin: 0.006, glow: Color(0xFFFFE0A3)),
  PlanetInfo('mars', 'Sao Hỏa',
      'Sao Hỏa có màu đỏ vì đất đá chứa nhiều gỉ sắt. Ở đó có ngọn núi lửa cao nhất Hệ Mặt Trời!',
      tilt: 0.44, spin: 0.012, glow: Color(0xFFFFAB76)),
  PlanetInfo('jupiter', 'Sao Mộc',
      'Sao Mộc là hành tinh lớn nhất, to đến mức chứa được hơn một nghìn Trái Đất!',
      tilt: 0.05, spin: 0.02, glow: Color(0xFFFFE0B2)),
  PlanetInfo('saturn', 'Sao Thổ',
      'Vành đai Sao Thổ làm từ vô số cục băng và đá. Sao Thổ nhẹ hơn nước, nếu có bồn nước thật to thì nó sẽ nổi!',
      tilt: 0.42, spin: 0.018, glow: Color(0xFFFFE9B8), ring: true),
  PlanetInfo('neptune', 'Sao Hải Vương',
      'Sao Hải Vương là hành tinh xa Mặt Trời nhất, gió ở đó mạnh nhất Hệ Mặt Trời.',
      tilt: 0.49, spin: 0.014, glow: Color(0xFF7FA7FF)),
];

// ------------------------------------------------------------------ vẽ hành tinh

final _sphereCache = <String, ui.Vertices>{};
final _ringCache = <String, ui.Vertices>{};

/// Lưới nửa quả cầu nhìn thấy (bán kính 1, tâm 0), toạ độ ảnh theo kinh/vĩ độ – xoay bằng cách dời ảnh.
ui.Vertices _sphere(double tilt, int tw, int th) => _sphereCache.putIfAbsent('$tilt|$tw|$th', () {
      const nLon = 28, nLat = 18;
      final pos = Float32List((nLon + 1) * (nLat + 1) * 2);
      final tex = Float32List(pos.length);
      final ct = math.cos(tilt), st = math.sin(tilt);
      var k = 0;
      for (var j = 0; j <= nLat; j++) {
        final lat = -math.pi / 2 + math.pi * j / nLat;
        for (var i = 0; i <= nLon; i++) {
          final lon = -math.pi / 2 + math.pi * i / nLon;
          final x = math.cos(lat) * math.sin(lon), y = -math.sin(lat);
          pos[k] = x * ct - y * st;
          pos[k + 1] = x * st + y * ct;
          tex[k] = (lon / (2 * math.pi) + 0.5) * tw;
          tex[k + 1] = (0.5 - lat / math.pi) * th;
          k += 2;
        }
      }
      final idx = Uint16List(nLon * nLat * 6);
      var q = 0;
      for (var j = 0; j < nLat; j++) {
        for (var i = 0; i < nLon; i++) {
          final a = j * (nLon + 1) + i, b = a + 1, c = a + nLon + 1, d = c + 1;
          idx.setAll(q, [a, b, c, b, d, c]);
          q += 6;
        }
      }
      return ui.Vertices.raw(ui.VertexMode.triangles, pos, textureCoordinates: tex, indices: idx);
    });

/// Một nửa vành đai (sau hoặc trước hành tinh), mặt phẳng xích đạo nhìn hơi từ trên xuống.
ui.Vertices _ringHalf(bool front, int rw, int rh) => _ringCache.putIfAbsent('$front|$rw|$rh', () {
      const n = 40, ri = 1.22, ro = 2.25, flat = 0.24;
      final pos = Float32List((n + 1) * 4);
      final tex = Float32List(pos.length);
      for (var i = 0; i <= n; i++) {
        final a = (front ? 0 : math.pi) + math.pi * i / n;
        final c = math.cos(a), s = math.sin(a) * flat;
        pos.setAll(i * 4, [c * ri, s * ri, c * ro, s * ro]);
        tex.setAll(i * 4, [1, rh / 2, rw - 1.0, rh / 2]);
      }
      return ui.Vertices.raw(ui.VertexMode.triangleStrip, pos, textureCoordinates: tex);
    });

/// Vẽ hành tinh tâm [c], bán kính [r], xoay theo thời gian [t] (giây). Ánh sáng Mặt Trời từ trên-trái.
void paintPlanet(Canvas canvas, Offset c, double r, PlanetInfo p, double t, {double opacity = 1}) {
  final art = SpaceArt.current;
  final tex = art?.planets[p.id];
  canvas.save();
  canvas.translate(c.dx, c.dy);
  canvas.scale(r);
  if (opacity < 1) canvas.saveLayer(const Rect.fromLTRB(-2.4, -2.4, 2.4, 2.4), Paint()..color = Color.fromRGBO(0, 0, 0, opacity));

  // quầng khí quyển
  final g = p.glow;
  if (g != null) {
    canvas.drawCircle(
        Offset.zero,
        1.18,
        Paint()
          ..shader = ui.Gradient.radial(Offset.zero, 1.18, [g.withValues(alpha: 0), g.withValues(alpha: 0.5), g.withValues(alpha: 0)],
              const [0.8, 0.86, 1.0]));
  }
  // vành đai phía sau
  if (p.ring && art != null) _paintRing(canvas, art.ring, p.tilt, false);

  // bề mặt
  if (tex != null) {
    final shift = (t * p.spin % 1.0) * tex.width;
    final paint = Paint()
      ..shader = ImageShader(tex, TileMode.repeated, TileMode.clamp,
          Matrix4.translationValues(shift, 0, 0).storage, filterQuality: FilterQuality.medium);
    canvas.drawVertices(_sphere(p.tilt, tex.width, tex.height), BlendMode.src, paint);
  } else {
    canvas.drawCircle(Offset.zero, 1, Paint()..color = g ?? const Color(0xFF9E9E9E));
  }
  // ngày/đêm + tối dần ở mép
  canvas.drawCircle(
      Offset.zero,
      1.0,
      Paint()
        ..shader = ui.Gradient.radial(const Offset(-0.55, -0.45), 1.9,
            const [Color(0x00000000), Color(0x00000000), Color(0xA6000000), Color(0xF0000000)], const [0, 0.42, 0.8, 1]));
  canvas.drawCircle(
      Offset.zero,
      1.0,
      Paint()
        ..shader = ui.Gradient.radial(Offset.zero, 1.0, const [Color(0x00000000), Color(0x59000000)], const [0.78, 1]));
  // viền mịn (che răng cưa của lưới) + viền sáng phía Mặt Trời
  canvas.drawCircle(
      Offset.zero,
      1.0,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6 / r
        ..color = const Color(0x66000000));
  if (g != null) {
    canvas.drawArc(
        const Rect.fromLTRB(-1, -1, 1, 1),
        math.pi * 0.95,
        math.pi * 0.6,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2 / r
          ..color = g.withValues(alpha: 0.75));
  }
  // vành đai phía trước
  if (p.ring && art != null) _paintRing(canvas, art.ring, p.tilt, true);
  if (opacity < 1) canvas.restore();
  canvas.restore();
}

void _paintRing(Canvas canvas, ui.Image ring, double tilt, bool front) {
  canvas.save();
  canvas.rotate(tilt);
  final paint = Paint()
    ..shader = ImageShader(ring, TileMode.clamp, TileMode.clamp, Matrix4.identity().storage,
        filterQuality: FilterQuality.medium);
  canvas.drawVertices(_ringHalf(front, ring.width, ring.height), BlendMode.src, paint);
  canvas.restore();
}

/// Ngôi sao 5 cánh (cờ trên thân tàu).
Path starPath5(Offset c, double r) {
  final p = Path();
  for (var i = 0; i < 10; i++) {
    final rr = i.isEven ? r : r * 0.4;
    final a = -math.pi / 2 + i * math.pi / 5;
    final pt = c + Offset(math.cos(a) * rr, math.sin(a) * rr);
    i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
  }
  return p..close();
}
