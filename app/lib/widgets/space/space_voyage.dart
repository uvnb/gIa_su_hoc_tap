import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'rocket.dart';
import 'space_art.dart';

/// Đồng hồ chuyến bay dùng chung: rời trang chủ rồi quay lại, tàu vẫn bay tiếp (không bắt đầu lại).
class _Voyage extends ChangeNotifier {
  static final instance = _Voyage();
  double t = _period * 0.42; // mở app là đã thấy Trái Đất
  double dist = 0; // quãng đường đã bay (cho sao trôi)

  void advance(double dt) {
    t += dt;
    dist += dt * 60 * (1 + 3.5 * warpAt(t));
    notifyListeners();
  }
}

const _period = 15.0; // giây cho mỗi hành tinh

/// 0..1: tàu tăng tốc khi lướt qua hành tinh cũ để bay tới hành tinh mới.
double warpAt(double t) {
  final u = (t % _period) / _period;
  return u < 0.3 ? math.sin(math.pi * u / 0.3) : 0;
}

class _PlanetPos {
  _PlanetPos(this.info, this.c, this.r, this.label, this.opacity);
  final PlanetInfo info;
  final Offset c;
  final double r, label, opacity;
}

/// Vị trí các hành tinh lúc [t]: bay tới (nhỏ → to) → bay vòng quanh (hiện tên) → lướt qua sau tàu.
List<_PlanetPos> _planetsAt(double t, Size s) {
  final w = s.width, h = s.height;
  final r0 = math.min(w * 0.11, h * 0.17);
  final cruise = Offset(w * 0.8, h * 0.36);
  final out = <_PlanetPos>[];
  final k0 = (t / _period).floor();
  for (final k in [k0 - 1, k0]) {
    if (k < 0) continue;
    final u = (t - k * _period) / _period;
    if (u < 0 || u > 1.3) continue;
    final info = voyagePlanets[k % voyagePlanets.length];
    Offset c;
    double r, label = 0, op = 1;
    if (u < 0.3) {
      final e = Curves.easeOutCubic.transform(u / 0.3);
      c = Offset.lerp(Offset(w * 0.95, h * 0.28), cruise, e)!;
      r = r0 * (0.1 + 0.9 * e);
      op = (u / 0.05).clamp(0.0, 1.0);
    } else if (u < 1.0) {
      final e = (u - 0.3) / 0.7;
      c = cruise + Offset(-w * 0.03 * e, math.sin(e * math.pi) * h * 0.015);
      r = r0 * (1 + 0.08 * e);
      label = math.min((u - 0.32) / 0.06, (0.97 - u) / 0.06).clamp(0.0, 1.0);
    } else {
      final e = Curves.easeInCubic.transform((u - 1.0) / 0.3);
      c = Offset.lerp(cruise - Offset(w * 0.03, 0), Offset(-w * 0.5, h * 0.66), e)!;
      r = r0 * 1.08 * (1 + 2.3 * e);
    }
    out.add(_PlanetPos(info, c, r, label, op));
  }
  out.sort((a, b) => a.r.compareTo(b.r)); // nhỏ (ở xa) vẽ trước
  return out;
}

class _Hits {
  Rect ship = Rect.zero;
  List<_PlanetPos> planets = const [];
}

/// 🚀 Nền trang chủ "sống": tàu vũ trụ của bé bay qua Mặt Trăng, Sao Hỏa, Sao Mộc… (ảnh bề mặt thật, xoay tròn).
/// Chạm hành tinh → [onPlanetTap] (Einstein kể chuyện); chạm tàu → [onShipTap] (hóa thân phi hành gia).
/// ~30 khung hình/giây, tự dừng khi trang bị che (TickerMode) – nhẹ cho máy tính bảng.
class SpaceVoyage extends StatefulWidget {
  const SpaceVoyage({
    super.key,
    required this.child,
    this.face,
    this.shipHint,
    this.onShipTap,
    this.onPlanetTap,
  });
  final Widget child;
  final ui.Image? face;
  final String? shipHint; // chữ nhấp nháy dưới tàu (vd. "👆 Hóa thân") – null = không hiện
  final VoidCallback? onShipTap;
  final void Function(PlanetInfo)? onPlanetTap;

  @override
  State<SpaceVoyage> createState() => _SpaceVoyageState();
}

class _SpaceVoyageState extends State<SpaceVoyage> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  final _hits = _Hits();

  @override
  void initState() {
    super.initState();
    SpaceArt.load().then((_) {
      if (mounted) setState(() {});
    });
    _ticker = createTicker(_tick)..start();
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    if (dt < 1 / 32) return; // ~30 khung hình/giây là đủ mượt, đỡ tốn pin
    _last = elapsed;
    _Voyage.instance.advance(dt.clamp(0.0, 0.1));
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _onTap(TapUpDetails d) {
    final p = d.localPosition;
    if (_hits.ship.contains(p)) {
      widget.onShipTap?.call();
      return;
    }
    for (final pl in _hits.planets.reversed) {
      if (pl.opacity > 0.5 && (p - pl.c).distance <= pl.r * 1.1) {
        widget.onPlanetTap?.call(pl.info);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: _onTap,
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _VoyagePainter(_Voyage.instance, widget.face, widget.shipHint, _hits),
            ),
          ),
        ),
        widget.child,
      ],
    );
  }
}

class _Layer {
  _Layer(int n, int seed, this.speed, this.size, this.color) {
    final r = math.Random(seed);
    x = Float32List.fromList(List.generate(n, (_) => r.nextDouble()));
    y = Float32List.fromList(List.generate(n, (_) => r.nextDouble()));
    pts = Float32List(n * 2);
  }
  late final Float32List x, y, pts;
  final double speed, size;
  final Color color;
}

class _VoyagePainter extends CustomPainter {
  _VoyagePainter(this.v, this.face, this.hint, this.hits) : super(repaint: v);
  final _Voyage v;
  final ui.Image? face;
  final String? hint;
  final _Hits hits;

  static final _far = [
    _Layer(40, 1, 0.05, 1.3, const Color(0xB3FFFFFF)),
    _Layer(40, 2, 0.05, 1.3, const Color(0xB3D6E4FF)),
    _Layer(40, 3, 0.05, 1.6, const Color(0xB3FFF3D6)),
  ];
  static final _mid = _Layer(55, 4, 0.2, 2.2, const Color(0xE6FFFFFF));
  static final _near = _Layer(22, 5, 0.75, 1.6, const Color(0xCCFFFFFF));
  static final _rock = () {
    final r = math.Random(9);
    final p = Path();
    for (var i = 0; i < 11; i++) {
      final a = i / 11 * 2 * math.pi;
      final rr = 0.72 + r.nextDouble() * 0.28;
      final pt = Offset(math.cos(a) * rr, math.sin(a) * rr);
      i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
    }
    return p..close();
  }();
  static final _labels = <String, TextPainter>{};

  static TextPainter _text(String s, double size) => _labels.putIfAbsent(
      '$s|$size',
      () => TextPainter(
            text: TextSpan(
                text: s,
                style: TextStyle(
                    fontSize: size,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    shadows: const [Shadow(color: Color(0xAA000000), blurRadius: 4)])),
            textDirection: TextDirection.ltr,
          )..layout());

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, t = v.t, d = v.dist;
    final warp = warpAt(t);
    final art = SpaceArt.current;

    // 1) nền tinh vân (ảnh tĩnh, phủ kín)
    if (art != null) {
      final img = art.nebula;
      final sc = math.max(w / img.width, h / img.height);
      final src = Rect.fromCenter(
          center: Offset(img.width / 2, img.height / 2), width: w / sc, height: h / sc);
      canvas.drawImageRect(img, src, Offset.zero & size, Paint()..filterQuality = FilterQuality.low);
    } else {
      canvas.drawRect(
          Offset.zero & size,
          Paint()
            ..shader = ui.Gradient.linear(Offset.zero, Offset(0, h), const [Color(0xFF070B22), Color(0xFF241046)]));
    }

    // 2) sao trôi nhiều lớp (thị sai) – lớp xa nhấp nháy
    for (var i = 0; i < _far.length; i++) {
      final l = _far[i];
      final a = 0.45 + 0.45 * math.sin(t * (1.3 + i * 0.7) + i * 2.1);
      _points(canvas, l, w, h, d, l.color.withValues(alpha: l.color.a * a), ui.PointMode.points);
    }
    _points(canvas, _mid, w, h, d, _mid.color, ui.PointMode.points);
    // lớp gần: vệt dài ra khi tăng tốc
    final streak = 2 + 26 * warp;
    final seg = Float32List(_near.x.length * 4);
    for (var i = 0; i < _near.x.length; i++) {
      final x = _wrap(_near.x[i] * w - d * _near.speed, w + streak) - streak / 2;
      final y = _near.y[i] * h;
      seg.setAll(i * 4, [x, y, x + streak, y]);
    }
    canvas.drawRawPoints(
        ui.PointMode.lines,
        seg,
        Paint()
          ..color = _near.color
          ..strokeWidth = _near.size
          ..strokeCap = StrokeCap.round);

    // 3) sao băng thỉnh thoảng
    final sk = (t / 11).floor();
    final sp = (t % 11) / 0.9;
    if (sp < 1) {
      final rnd = math.Random(sk);
      final start = Offset(w * (0.2 + 0.5 * rnd.nextDouble()), h * 0.04);
      final head = start + Offset(-w * 0.22 * sp, h * 0.2 * sp);
      final tail = head - Offset(-w * 0.07, h * 0.065);
      canvas.drawLine(
          tail,
          head,
          Paint()
            ..strokeWidth = 2.4
            ..strokeCap = StrokeCap.round
            ..shader = ui.Gradient.linear(
                tail, head, [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: math.sin(sp * math.pi))]));
    }

    // 4) hành tinh
    final planets = _planetsAt(t, size);
    for (final p in planets) {
      paintPlanet(canvas, p.c, p.r, p.info, t, opacity: p.opacity);
    }
    hits.planets = planets;

    // 5) tiểu hành tinh lăn qua
    for (var i = 0; i < 3; i++) {
      final span = w * 1.7;
      final x = w * 1.25 - _wrap(d * (0.42 + i * 0.12) + i * span / 3, span);
      final y = h * [0.2, 0.58, 0.12][i] + math.sin(t * 0.6 + i) * 8;
      final r = [16.0, 11.0, 22.0][i] * math.min(w / 960, h / 600);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(t * (0.5 + i * 0.3));
      canvas.scale(r);
      canvas.drawPath(
          _rock,
          Paint()
            ..shader = ui.Gradient.radial(const Offset(-0.35, -0.4), 1.4,
                const [Color(0xFFC9B6A2), Color(0xFF75655A), Color(0xFF2F2722)], const [0, 0.5, 1]));
      canvas.drawCircle(const Offset(0.25, 0.1), 0.2, Paint()..color = const Color(0x55000000));
      canvas.drawCircle(const Offset(-0.25, 0.35), 0.13, Paint()..color = const Color(0x44000000));
      canvas.restore();
    }

    // 6) tàu vũ trụ của bé
    final sc = math.min(w / 960, h / 600) * 0.95;
    final pos = Offset(w * 0.47, h * 0.37 + math.sin(t * 1.4) * 6 * sc);
    Rocket.paint(canvas, pos, sc, t, 0.25 + 0.75 * warp, face, angle: math.sin(t * 1.4 + 0.7) * 0.035);
    hits.ship = Rocket.hitRect(pos, sc);

    // 7) chữ: tên hành tinh đang ghé + gợi ý chạm tàu
    for (final p in planets) {
      if (p.label <= 0) continue;
      _chip(canvas, '${p.info.name}  🔊', Offset(p.c.dx, p.c.dy + p.r + 22), p.label);
    }
    final hs = hint;
    if (hs != null) {
      final a = 0.55 + 0.45 * math.sin(t * 3.2);
      _chip(canvas, hs, Offset(pos.dx, pos.dy + 92 * sc), a);
    }
  }

  void _chip(Canvas canvas, String s, Offset center, double alpha) {
    final tp = _text(s, 19);
    final r = RRect.fromRectAndRadius(
        Rect.fromCenter(center: center, width: tp.width + 26, height: tp.height + 10), const Radius.circular(20));
    canvas.drawRRect(r, Paint()..color = Color.fromRGBO(20, 16, 60, 0.6 * alpha));
    canvas.drawRRect(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = Color.fromRGBO(255, 255, 255, 0.45 * alpha));
    if (alpha >= 0.99) {
      tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
    } else {
      canvas.saveLayer(r.outerRect, Paint()..color = Color.fromRGBO(0, 0, 0, alpha));
      tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
      canvas.restore();
    }
  }

  static double _wrap(double x, double m) => ((x % m) + m) % m;

  void _points(Canvas canvas, _Layer l, double w, double h, double d, Color c, ui.PointMode mode) {
    for (var i = 0; i < l.x.length; i++) {
      l.pts[i * 2] = _wrap(l.x[i] * w - d * l.speed, w);
      l.pts[i * 2 + 1] = l.y[i] * h;
    }
    canvas.drawRawPoints(
        mode,
        l.pts,
        Paint()
          ..color = c
          ..strokeWidth = l.size
          ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_VoyagePainter old) => old.face != face || old.hint != hint;
}
