import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// 🧑‍🚀 Bộ đồ phi hành gia (vẽ bằng Canvas, khung thiết kế 300×420).
/// Mặt bé (ảnh chụp camera trước) nằm trong kính mũ: tâm [visorCenter], bán kính [visorRadius].
class AstronautArt {
  static const size = Size(300, 420);
  static const helmetCenter = Offset(150, 98);
  static const helmetRadius = 80.0;
  static const visorCenter = Offset(150, 102);
  static const visorRadius = 62.0;

  static const _outline = Color(0xFF8C99AD);
  static const _suitShade = [Color(0xFFBFC9D6), Color(0xFFFFFFFF), Color(0xFFF1F4F8), Color(0xFFB3BECE)];

  static Paint _stroke(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  /// Thân (ba lô, chân, tay, áo, bảng điều khiển, phù hiệu, cổ áo) + vỏ mũ – mọi thứ trừ kính mũ.
  static void paintBody(Canvas canvas, {bool wave = false}) {
    // ba lô dưỡng khí
    final pack = RRect.fromLTRBR(58, 175, 242, 338, const Radius.circular(26));
    canvas.drawRRect(
        pack,
        Paint()
          ..shader = ui.Gradient.linear(
              const Offset(0, 175), const Offset(0, 338), const [Color(0xFFDDE3EC), Color(0xFFAEB9C8)]));
    canvas.drawRRect(pack, _stroke(const Color(0xFF7D8AA0), 3));

    // chân + ủng
    for (final x in [100.0, 154.0]) {
      final leg = RRect.fromLTRBR(x, 318, x + 46, 400, const Radius.circular(16));
      canvas.drawRRect(
          leg,
          Paint()
            ..shader = ui.Gradient.linear(Offset(x, 0), Offset(x + 46, 0),
                const [Color(0xFFC9D2DE), Color(0xFFFFFFFF), Color(0xFFD7DEE8)], const [0, 0.4, 1]));
      canvas.drawRRect(leg, _stroke(_outline, 3));
      canvas.drawRect(Rect.fromLTWH(x + 2, 352, 42, 8), Paint()..color = const Color(0xFF8FA0B8));
      final boot = RRect.fromLTRBR(x - 6, 388, x + 50, 418, const Radius.circular(12));
      canvas.drawRRect(
          boot,
          Paint()
            ..shader = ui.Gradient.linear(
                const Offset(0, 388), const Offset(0, 418), const [Color(0xFF7B879B), Color(0xFF465163)]));
    }

    // tay trái (phía người xem)
    _arm(canvas, const [Offset(92, 202), Offset(70, 252), Offset(60, 300)]);
    // tay phải: vẫy chào hoặc buông
    _arm(
        canvas,
        wave
            ? const [Offset(208, 202), Offset(252, 192), Offset(262, 130)]
            : const [Offset(208, 202), Offset(230, 252), Offset(240, 300)]);

    // áo
    final torso = RRect.fromLTRBR(84, 170, 216, 335, const Radius.circular(40));
    canvas.drawRRect(
        torso,
        Paint()
          ..shader = ui.Gradient.linear(
              const Offset(84, 0), const Offset(216, 0), _suitShade, const [0, 0.35, 0.6, 1]));
    canvas.save();
    canvas.clipRRect(torso);
    canvas.drawRect(const Rect.fromLTRB(84, 300, 216, 314), Paint()..color = const Color(0xFF8FA0B8));
    canvas.restore();
    canvas.drawRRect(torso, _stroke(_outline, 3));

    // bảng điều khiển trên ngực
    canvas.drawRRect(
        RRect.fromLTRBR(118, 210, 182, 266, const Radius.circular(10)), Paint()..color = const Color(0xFF4E596B));
    canvas.drawRRect(
        RRect.fromLTRBR(126, 218, 174, 236, const Radius.circular(4)),
        Paint()
          ..shader = ui.Gradient.linear(
              const Offset(126, 218), const Offset(174, 236), const [Color(0xFF7EF0FF), Color(0xFF2FA8D8)]));
    final buttons = [const Color(0xFFFF5A5A), const Color(0xFFFFD23F), const Color(0xFF4CD964), const Color(0xFF5EB8FF)];
    for (var i = 0; i < 4; i++) {
      canvas.drawCircle(Offset(130 + i * 13.0, 251), 5, Paint()..color = buttons[i]);
    }

    // phù hiệu: cờ Việt Nam + nguyên tử
    canvas.drawRRect(RRect.fromLTRBR(96, 184, 122, 202, const Radius.circular(2)), Paint()..color = const Color(0xFFDA251D));
    canvas.drawPath(starPath(const Offset(109, 193.5), 6.2), Paint()..color = const Color(0xFFFFDD00));
    canvas.drawCircle(const Offset(196, 194), 11, Paint()..color = const Color(0xFF3949AB));
    final orbit = _stroke(Colors.white, 1.4);
    for (var k = 0; k < 3; k++) {
      canvas.save();
      canvas.translate(196, 194);
      canvas.rotate(k * math.pi / 3);
      canvas.drawOval(const Rect.fromLTRB(-8, -3.2, 8, 3.2), orbit);
      canvas.restore();
    }
    canvas.drawCircle(const Offset(196, 194), 2, Paint()..color = const Color(0xFFFFD23F));

    // vòng cổ
    final collar = Rect.fromCenter(center: const Offset(150, 170), width: 128, height: 30);
    canvas.drawOval(
        collar,
        Paint()
          ..shader = ui.Gradient.linear(
              collar.topCenter, collar.bottomCenter, const [Color(0xFFE6EBF2), Color(0xFF9AA7BA)]));
    canvas.drawOval(collar, _stroke(const Color(0xFF7D8AA0), 2.5));

    paintHelmetShell(canvas);
  }

  static void _arm(Canvas canvas, List<Offset> pts) {
    final path = Path()..moveTo(pts[0].dx, pts[0].dy);
    for (final p in pts.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path, _stroke(_outline, 40));
    canvas.drawPath(path, _stroke(const Color(0xFFEEF2F7), 34));
    // vạch nếp gấp ở khuỷu
    final e = pts[1];
    canvas.drawCircle(e, 15, _stroke(const Color(0xFFC9D2DE), 3));
    // cổ tay + găng
    final hand = pts.last, prev = pts[pts.length - 2];
    final d = (hand - prev) / (hand - prev).distance;
    final cuff = hand - d * 14;
    canvas.drawLine(cuff - Offset(-d.dy, d.dx) * 15, cuff + Offset(-d.dy, d.dx) * 15, _stroke(const Color(0xFF8FA0B8), 8));
    canvas.drawCircle(hand, 19, Paint()..color = const Color(0xFFFF8A3D));
    canvas.drawCircle(hand, 19, _stroke(const Color(0xFFD9642A), 3));
  }

  /// Vỏ mũ (không gồm kính): nắp tai, đèn, ăng-ten.
  static void paintHelmetShell(Canvas canvas) {
    const c = helmetCenter;
    for (final x in [60.0, 222.0]) {
      final pod = RRect.fromLTRBR(x, 80, x + 18, 128, const Radius.circular(8));
      canvas.drawRRect(pod, Paint()..color = const Color(0xFFAEB9C8));
      canvas.drawRRect(pod, _stroke(_outline, 2.5));
    }
    canvas.drawLine(const Offset(206, 42), const Offset(224, 12), _stroke(const Color(0xFF8C99AD), 4));
    canvas.drawCircle(const Offset(224, 12), 7, Paint()..color = const Color(0xFFFF5A5A));
    canvas.drawCircle(
        c,
        helmetRadius,
        Paint()
          ..shader = ui.Gradient.radial(c + const Offset(-26, -34), helmetRadius * 1.3,
              const [Color(0xFFFFFFFF), Color(0xFFE9EEF5), Color(0xFFB9C4D3)], const [0, 0.55, 1]));
    canvas.drawCircle(c, helmetRadius, _stroke(_outline, 3));
    // đèn trên trán
    canvas.drawRRect(
        RRect.fromLTRBR(136, 22, 164, 33, const Radius.circular(5)), Paint()..color = const Color(0xFFFFE082));
    canvas.drawRRect(RRect.fromLTRBR(136, 22, 164, 33, const Radius.circular(5)), _stroke(const Color(0xFFE0A800), 2));
    // nền kính tối (phía sau mặt bé)
    canvas.drawCircle(visorCenter, visorRadius + 3, Paint()..color = const Color(0xFF6B778C));
    canvas.drawCircle(visorCenter, visorRadius, Paint()..color = const Color(0xFF1A2340));
  }

  /// Nội dung trong kính: ảnh mặt bé (lấp đầy hình tròn) hoặc khuôn mặt hoạt hình mặc định.
  static void paintVisorContent(Canvas canvas, ui.Image? face) {
    final r = Rect.fromCircle(center: visorCenter, radius: visorRadius);
    canvas.save();
    canvas.clipPath(Path()..addOval(r));
    if (face != null) {
      final s = math.min(face.width, face.height).toDouble();
      final src = Rect.fromCenter(center: Offset(face.width / 2, face.height / 2), width: s, height: s);
      canvas.drawImageRect(face, src, r, Paint()..filterQuality = FilterQuality.medium);
    } else {
      _defaultFace(canvas);
    }
    canvas.restore();
  }

  static void _defaultFace(Canvas canvas) {
    const c = Offset(150, 110);
    canvas.drawCircle(c, 44, Paint()..color = const Color(0xFFFFD7B5));
    // tóc
    final hair = Path()
      ..moveTo(106, 104)
      ..quadraticBezierTo(108, 62, 150, 60)
      ..quadraticBezierTo(194, 62, 194, 104)
      ..quadraticBezierTo(178, 84, 150, 86)
      ..quadraticBezierTo(124, 84, 106, 104)
      ..close();
    canvas.drawPath(hair, Paint()..color = const Color(0xFF3E2C23));
    for (final x in [134.0, 166.0]) {
      canvas.drawCircle(Offset(x, 110), 5.5, Paint()..color = const Color(0xFF2B2B2B));
      canvas.drawCircle(Offset(x + 1.8, 108), 1.8, Paint()..color = Colors.white);
      canvas.drawCircle(Offset(x - 6 + (x > 150 ? 12 : 0), 124), 6, Paint()..color = const Color(0x55FF7A9A));
    }
    canvas.drawArc(Rect.fromCenter(center: const Offset(150, 124), width: 26, height: 18), 0.2, math.pi - 0.4,
        false, _stroke(const Color(0xFF9C4A3A), 3.5));
  }

  /// Kính mũ: ánh xanh ở mép + vệt sáng phản chiếu (vẽ ĐÈ lên mặt bé / camera).
  static void paintGlass(Canvas canvas) {
    const c = visorCenter;
    canvas.drawCircle(
        c,
        visorRadius,
        Paint()
          ..shader = ui.Gradient.radial(c, visorRadius, const [Color(0x00000000), Color(0x00000000), Color(0x664FC3F7)],
              const [0, 0.62, 1]));
    final glare = _stroke(const Color(0x99FFFFFF), 7);
    canvas.drawArc(Rect.fromCircle(center: c, radius: visorRadius - 9), math.pi * 1.08, math.pi * 0.36, false, glare);
    canvas.drawCircle(c + const Offset(-34, -36), 5, Paint()..color = const Color(0xAAFFFFFF));
    canvas.drawArc(Rect.fromCircle(center: c, radius: visorRadius - 6), math.pi * 0.18, math.pi * 0.28, false,
        _stroke(const Color(0x33FFFFFF), 4));
    canvas.drawCircle(c, visorRadius + 1.5, _stroke(const Color(0xFF6B778C), 4));
  }

  /// Chỉ cái đầu (mũ + mặt) – cho cửa sổ tàu vũ trụ / ảnh đại diện. [c] tâm mũ, [r] bán kính mũ.
  static void paintHead(Canvas canvas, Offset c, double r, ui.Image? face) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(r / helmetRadius);
    canvas.translate(-helmetCenter.dx, -helmetCenter.dy);
    paintHelmetShell(canvas);
    paintVisorContent(canvas, face);
    paintGlass(canvas);
    canvas.restore();
  }

  /// Ngôi sao 5 cánh (cờ Việt Nam).
  static Path starPath(Offset c, double r) {
    final p = Path();
    for (var i = 0; i < 10; i++) {
      final rr = i.isEven ? r : r * 0.4;
      final a = -math.pi / 2 + i * math.pi / 5;
      final pt = c + Offset(math.cos(a) * rr, math.sin(a) * rr);
      i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
    }
    return p..close();
  }
}

/// Vẽ phi hành gia vào ô [size] (giữ tỉ lệ, căn giữa). [part]: 'body' | 'glass' | 'full'.
class AstronautPainter extends CustomPainter {
  const AstronautPainter({this.face, this.part = 'full', this.wave = false});
  final ui.Image? face;
  final String part;
  final bool wave;

  static double scaleFor(Size s) =>
      math.min(s.width / AstronautArt.size.width, s.height / AstronautArt.size.height);

  @override
  void paint(Canvas canvas, Size size) {
    final s = scaleFor(size);
    canvas.save();
    canvas.translate((size.width - AstronautArt.size.width * s) / 2, (size.height - AstronautArt.size.height * s) / 2);
    canvas.scale(s);
    if (part != 'glass') AstronautArt.paintBody(canvas, wave: wave);
    if (part == 'full') AstronautArt.paintVisorContent(canvas, face);
    if (part != 'body') AstronautArt.paintGlass(canvas);
    canvas.restore();
  }

  @override
  bool shouldRepaint(AstronautPainter old) => old.face != face || old.part != part || old.wave != wave;
}

/// Ảnh đại diện tròn: đầu phi hành gia với mặt bé.
class AstronautHead extends StatelessWidget {
  const AstronautHead({super.key, required this.face, this.size = 64});
  final ui.Image? face;
  final double size;

  @override
  Widget build(BuildContext context) =>
      SizedBox.square(dimension: size, child: CustomPaint(painter: _HeadPainter(face)));
}

class _HeadPainter extends CustomPainter {
  _HeadPainter(this.face);
  final ui.Image? face;

  @override
  void paint(Canvas canvas, Size size) {
    // mũ chiếm ~90% (chừa chỗ cho ăng-ten)
    AstronautArt.paintHead(canvas, size.center(Offset(0, size.height * 0.04)), size.shortestSide * 0.42, face);
  }

  @override
  bool shouldRepaint(_HeadPainter old) => old.face != face;
}
