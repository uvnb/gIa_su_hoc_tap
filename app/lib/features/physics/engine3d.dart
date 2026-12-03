import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Bộ vẽ 3D siêu nhẹ cho các hoạt cảnh Vật lý: khối hộp / trụ / cầu, ánh sáng, bóng đổ, vật phát sáng,
/// nước trong suốt; xoay bằng ngón tay. Vẽ bằng Canvas (thuật toán họa sĩ) – chạy mượt trên máy tính bảng yếu,
/// không cần thư viện 3D hay WebView.
class V3 {
  final double x, y, z;
  const V3(this.x, this.y, this.z);
  static const zero = V3(0, 0, 0);
  static const up = V3(0, 1, 0);

  V3 operator +(V3 o) => V3(x + o.x, y + o.y, z + o.z);
  V3 operator -(V3 o) => V3(x - o.x, y - o.y, z - o.z);
  V3 operator *(double k) => V3(x * k, y * k, z * k);
  double dot(V3 o) => x * o.x + y * o.y + z * o.z;
  V3 cross(V3 o) => V3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);
  double get length => math.sqrt(dot(this));
  V3 get unit {
    final l = length;
    return l < 1e-9 ? this : this * (1 / l);
  }

  /// Quay quanh trục đứng (y).
  V3 rotY(double a) {
    final c = math.cos(a), s = math.sin(a);
    return V3(c * x + s * z, y, -s * x + c * z);
  }

  /// Quay quanh trục z (nghiêng sang trái/phải – bập bênh, dốc).
  V3 rotZ(double a) {
    final c = math.cos(a), s = math.sin(a);
    return V3(c * x - s * y, s * x + c * y, z);
  }

  /// Quay quanh trục x.
  V3 rotX(double a) {
    final c = math.cos(a), s = math.sin(a);
    return V3(x, c * y - s * z, s * y + c * z);
  }

  @override
  String toString() => 'V3(${x.toStringAsFixed(2)}, ${y.toStringAsFixed(2)}, ${z.toStringAsFixed(2)})';
}

class Face {
  final List<V3> pts;
  final Color color;
  final double glow; // 0..1: tự phát sáng (bóng đèn)
  final double opacity; // < 1: trong suốt (nước, kính, bóng đổ)
  final bool twoSided;

  /// Lớp vẽ: -2 nền/bảng, -1 thứ nằm sát nền (bóng đổ, vạch), 0 vật thể, 1 kính trong suốt (vẽ sau cùng).
  /// Trong cùng lớp: xa vẽ trước, gần vẽ sau.
  final int layer;
  const Face(this.pts, this.color, {this.glow = 0, this.opacity = 1, this.twoSided = false, this.layer = 0});

  Face map(V3 Function(V3) f) =>
      Face(pts.map(f).toList(), color, glow: glow, opacity: opacity, twoSided: twoSided, layer: layer);
  Face reversed() =>
      Face(pts.reversed.toList(), color, glow: glow, opacity: opacity, twoSided: twoSided, layer: layer);
  Face onLayer(int l) => Face(pts, color, glow: glow, opacity: opacity, twoSided: twoSided, layer: l);

  V3 get centroid {
    var s = V3.zero;
    for (final p in pts) {
      s = s + p;
    }
    return s * (1 / pts.length);
  }

  V3 get normal => (pts[1] - pts[0]).cross(pts[2] - pts[0]).unit;
}

class Mesh {
  final List<Face> faces;
  const Mesh(this.faces);
  static const empty = Mesh([]);

  Mesh map(V3 Function(V3) f) => Mesh([for (final x in faces) x.map(f)]);
  Mesh translate(V3 d) => map((p) => p + d);
  Mesh rotateY(double a, [V3 pivot = V3.zero]) => map((p) => (p - pivot).rotY(a) + pivot);
  Mesh rotateZ(double a, [V3 pivot = V3.zero]) => map((p) => (p - pivot).rotZ(a) + pivot);
  Mesh rotateX(double a, [V3 pivot = V3.zero]) => map((p) => (p - pivot).rotX(a) + pivot);
  Mesh operator +(Mesh o) => Mesh([...faces, ...o.faces]);

  /// Đặt lớp vẽ cho cả khối (xem [Face.layer]).
  Mesh layer(int l) => Mesh([for (final f in faces) f.onLayer(l)]);
}

/// Đảm bảo mặt hướng ra ngoài (cho khối lồi có tâm [center]).
Face _outward(Face f, V3 center) => f.normal.dot(f.centroid - center) < 0 ? f.reversed() : f;

Mesh box(V3 c, V3 size, Color color, {double glow = 0, double opacity = 1}) {
  final hx = size.x / 2, hy = size.y / 2, hz = size.z / 2;
  V3 p(double sx, double sy, double sz) => V3(c.x + sx * hx, c.y + sy * hy, c.z + sz * hz);
  Face f(List<V3> pts) => _outward(Face(pts, color, glow: glow, opacity: opacity), c);
  return Mesh([
    f([p(-1, -1, 1), p(1, -1, 1), p(1, 1, 1), p(-1, 1, 1)]),
    f([p(1, -1, -1), p(-1, -1, -1), p(-1, 1, -1), p(1, 1, -1)]),
    f([p(-1, 1, 1), p(1, 1, 1), p(1, 1, -1), p(-1, 1, -1)]),
    f([p(-1, -1, -1), p(1, -1, -1), p(1, -1, 1), p(-1, -1, 1)]),
    f([p(1, -1, 1), p(1, -1, -1), p(1, 1, -1), p(1, 1, 1)]),
    f([p(-1, -1, -1), p(-1, -1, 1), p(-1, 1, 1), p(-1, 1, -1)]),
  ]);
}

/// Khối trụ đứng (trục y). Muốn nằm ngang: dùng rotateZ / rotateX.
Mesh cylinder(V3 c, double r, double h, Color color,
    {int seg = 14, Color? capColor, double glow = 0, double opacity = 1}) {
  final top = <V3>[], bot = <V3>[];
  for (var i = 0; i < seg; i++) {
    final a = 2 * math.pi * i / seg;
    top.add(V3(c.x + r * math.cos(a), c.y + h / 2, c.z + r * math.sin(a)));
    bot.add(V3(c.x + r * math.cos(a), c.y - h / 2, c.z + r * math.sin(a)));
  }
  final faces = <Face>[];
  for (var i = 0; i < seg; i++) {
    final j = (i + 1) % seg;
    faces.add(_outward(Face([bot[i], bot[j], top[j], top[i]], color, glow: glow, opacity: opacity), c));
  }
  faces.add(_outward(Face(top, capColor ?? color, glow: glow, opacity: opacity), c));
  faces.add(_outward(Face(bot.reversed.toList(), capColor ?? color, glow: glow, opacity: opacity), c));
  return Mesh(faces);
}

/// Khối nón (đầu nhọn hướng lên).
Mesh cone(V3 c, double r, double h, Color color, {int seg = 14}) {
  final apex = V3(c.x, c.y + h / 2, c.z);
  final bot = [
    for (var i = 0; i < seg; i++)
      V3(c.x + r * math.cos(2 * math.pi * i / seg), c.y - h / 2, c.z + r * math.sin(2 * math.pi * i / seg))
  ];
  final faces = <Face>[
    for (var i = 0; i < seg; i++) _outward(Face([bot[i], bot[(i + 1) % seg], apex], color), c),
    _outward(Face(bot.reversed.toList(), color), c),
  ];
  return Mesh(faces);
}

Mesh sphere(V3 c, double r, Color color, {int lat = 7, int lon = 12, double glow = 0, double opacity = 1}) {
  V3 at(int i, int j) {
    final th = math.pi * i / lat, ph = 2 * math.pi * j / lon;
    return V3(c.x + r * math.sin(th) * math.cos(ph), c.y + r * math.cos(th), c.z + r * math.sin(th) * math.sin(ph));
  }

  final faces = <Face>[];
  for (var i = 0; i < lat; i++) {
    for (var j = 0; j < lon; j++) {
      final a = at(i, j), b = at(i, j + 1), cc = at(i + 1, j + 1), d = at(i + 1, j);
      final pts = i == 0 ? [a, cc, d] : (i == lat - 1 ? [a, b, d] : [a, b, cc, d]);
      faces.add(_outward(Face(pts, color, glow: glow, opacity: opacity), c));
    }
  }
  return Mesh(faces);
}

/// Thanh nối hai điểm (dây điện, que) – hộp mảnh dọc theo đoạn AB.
Mesh rod(V3 a, V3 b, double thick, Color color) {
  final d = b - a;
  final len = d.length;
  if (len < 1e-6) return Mesh.empty;
  final mid = (a + b) * 0.5;
  final yaw = math.atan2(d.z, d.x);
  final pitch = math.atan2(d.y, math.sqrt(d.x * d.x + d.z * d.z));
  return box(V3.zero, V3(len, thick, thick), color).rotateZ(pitch).rotateY(-yaw).translate(mid);
}

/// Bóng đổ mờ hình tròn trên mặt đất (tạo cảm giác 3D, vật "đứng" trên sàn).
Mesh shadow(V3 c, double r, {double opacity = 0.18, double sx = 1, double sz = 1}) {
  const seg = 16;
  final pts = [
    for (var i = 0; i < seg; i++)
      V3(c.x + r * sx * math.cos(2 * math.pi * i / seg), c.y + 0.004, c.z + r * sz * math.sin(2 * math.pi * i / seg))
  ];
  return Mesh([Face(pts, Colors.black, opacity: opacity, twoSided: true, layer: -1)]);
}

/// Máy quay xoay quanh [target]: [yaw] quanh trục đứng, [pitch] độ cao nhìn xuống.
class Camera {
  Camera({this.yaw = -0.5, this.pitch = 0.45, this.dist = 9, this.target = V3.zero, this.zoom = 1.25});
  double yaw, pitch, dist, zoom;
  V3 target;
  static const light = V3(-0.45, 0.85, -0.35);

  V3 get eye =>
      target + V3(-math.sin(yaw) * math.cos(pitch), math.sin(pitch), -math.cos(yaw) * math.cos(pitch)) * dist;

  ({V3 f, V3 r, V3 u}) _basis() {
    final f = (target - eye).unit;
    final r = V3.up.cross(f).unit;
    return (f: f, r: r, u: f.cross(r));
  }

  /// Toạ độ màn hình + độ sâu; null nếu điểm ở sau máy quay.
  (Offset, double)? projectDepth(V3 p, Size size) {
    final b = _basis();
    final d = p - eye;
    final z = d.dot(b.f);
    if (z < 0.1) return null;
    final focal = size.shortestSide * zoom;
    return (Offset(size.width / 2 + focal * d.dot(b.r) / z, size.height / 2 - focal * d.dot(b.u) / z), z);
  }

  Offset? project(V3 p, Size size) => projectDepth(p, size)?.$1;
}

/// Điều khiển cảnh: giữ máy quay, kích thước vùng vẽ, báo vẽ lại.
class SceneController extends ChangeNotifier {
  SceneController({Camera? camera}) : camera = camera ?? Camera();
  final Camera camera;
  Size size = Size.zero;

  void rotate(double dx, double dy) {
    camera.yaw += dx * 0.008;
    camera.pitch = (camera.pitch + dy * 0.006).clamp(0.12, 1.25);
    notifyListeners();
  }

  void repaint() => notifyListeners();

  Offset? project(V3 p) => size == Size.zero ? null : camera.project(p, size);
}

class _Drawn {
  final Path path;
  final Paint fill;
  final Paint? edge;
  final double depth;
  final Offset center;
  final double glow;
  final Color color;
  final int layer;
  _Drawn(this.path, this.fill, this.edge, this.depth, this.center, this.glow, this.color, this.layer);
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.ctrl, this.build, this.background, this.labels) : super(repaint: ctrl);
  final SceneController ctrl;
  final List<Mesh> Function() build;
  final Color background;
  final List<(V3, String)> Function()? labels;

  @override
  void paint(Canvas canvas, Size size) {
    ctrl.size = size;
    final cam = ctrl.camera;
    final eye = cam.eye;
    final light = Camera.light.unit;
    final items = <_Drawn>[];
    for (final mesh in build()) {
      for (final f in mesh.faces) {
        final n = f.normal;
        final c = f.centroid;
        final facing = n.dot(eye - c);
        if (facing <= 0 && !f.twoSided) continue; // mặt quay lưng
        final path = Path();
        var depth = 0.0;
        var ok = true;
        for (var i = 0; i < f.pts.length; i++) {
          final pr = cam.projectDepth(f.pts[i], size);
          if (pr == null) {
            ok = false;
            break;
          }
          depth += pr.$2;
          i == 0 ? path.moveTo(pr.$1.dx, pr.$1.dy) : path.lineTo(pr.$1.dx, pr.$1.dy);
        }
        if (!ok) continue;
        path.close();
        var lam = n.dot(light);
        if (f.twoSided) lam = lam.abs();
        final shade = f.glow > 0 ? 1.0 : (0.48 + 0.52 * lam.clamp(0.0, 1.0));
        final col = Color.fromARGB(
          (f.opacity * 255).round(),
          (f.color.r * 255 * shade).round().clamp(0, 255),
          (f.color.g * 255 * shade).round().clamp(0, 255),
          (f.color.b * 255 * shade).round().clamp(0, 255),
        );
        final edge = f.opacity < 1
            ? null
            : (Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.8
              ..color = Color.fromARGB(60, 0, 0, 0));
        final center = cam.project(c, size) ?? Offset.zero;
        items.add(_Drawn(path, Paint()..color = col, edge, depth / f.pts.length, center, f.glow, f.color, f.layer));
      }
    }
    items.sort((a, b) => a.layer != b.layer ? a.layer.compareTo(b.layer) : b.depth.compareTo(a.depth)); // xa vẽ trước
    for (final d in items) {
      canvas.drawPath(d.path, d.fill);
      if (d.edge != null) canvas.drawPath(d.path, d.edge!);
    }
    // ánh sáng toả ra từ vật phát sáng (bóng đèn): gom các mặt gần nhau thành MỘT quầng sáng
    final halos = <(Offset, Color, double, int)>[];
    for (final d in items) {
      if (d.glow <= 0) continue;
      final i = halos.indexWhere((h) => h.$2 == d.color && (h.$1 - d.center).distance < 45);
      if (i < 0) {
        halos.add((d.center, d.color, d.glow, 1));
      } else {
        final h = halos[i];
        halos[i] = ((h.$1 * h.$4.toDouble() + d.center) / (h.$4 + 1.0), h.$2, h.$3, h.$4 + 1);
      }
    }
    for (final (center, color, glow, _) in halos) {
      final r = 70.0 * glow * (size.shortestSide / 500);
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..shader = RadialGradient(colors: [color.withValues(alpha: 0.32 * glow), color.withValues(alpha: 0)])
              .createShader(Rect.fromCircle(center: center, radius: r)),
      );
    }
    // nhãn chữ (vd "2 kg", "3 m") ở vị trí 3D
    for (final (p, text) in labels?.call() ?? const <(V3, String)>[]) {
      final o = cam.project(p, size);
      if (o == null) continue;
      final tp = TextPainter(
        text: TextSpan(
            text: text,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF243B55))),
        textDirection: TextDirection.ltr,
      )..layout();
      final rect = Rect.fromCenter(center: o, width: tp.width + 12, height: tp.height + 6);
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(8)),
          Paint()..color = const Color(0xE6FFFFFF));
      tp.paint(canvas, Offset(rect.left + 6, rect.top + 3));
    }
  }

  @override
  bool shouldRepaint(covariant _ScenePainter old) => true;
}

/// Vùng cảnh 3D: kéo một ngón để xoay; chạm để chọn (onTap nhận toạ độ trong vùng vẽ).
class Scene3D extends StatelessWidget {
  const Scene3D({
    super.key,
    required this.controller,
    required this.meshes,
    this.onTap,
    this.labels,
    this.background = Colors.transparent,
  });
  final SceneController controller;
  final List<Mesh> Function() meshes;
  final List<(V3, String)> Function()? labels;
  final void Function(Offset local)? onTap;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanUpdate: (d) => controller.rotate(d.delta.dx, d.delta.dy),
      onTapUp: onTap == null ? null : (d) => onTap!(d.localPosition),
      child: RepaintBoundary(
        child: CustomPaint(painter: _ScenePainter(controller, meshes, background, labels), size: Size.infinite),
      ),
    );
  }
}

/// Điểm gắn trên cảnh (chỗ lắp linh kiện) gần toạ độ màn hình [local] nhất, trong bán kính [maxPx].
int? nearestSlot(SceneController c, List<V3> slots, Offset local, {double maxPx = 110}) {
  int? best;
  var bestD = maxPx;
  for (var i = 0; i < slots.length; i++) {
    final p = c.project(slots[i]);
    if (p == null) continue;
    final d = (p - local).distance;
    if (d < bestD) {
      bestD = d;
      best = i;
    }
  }
  return best;
}
