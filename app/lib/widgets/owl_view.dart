import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Nhân vật gia sư "Einstein" (nhà khoa học hoạt hình) vẽ bằng CustomPainter – nhẹ, không cần ảnh.
/// Giữ tên lớp OwlView để mọi màn hình đang dùng linh vật tự đổi theo.
///
/// mood: idle | listening | thinking | asking | encouraging | celebrating | sleepy
/// stage (FR-41, lớn lên theo số sao): 0 nhà khoa học tí hon (tóc đen) · 1 nhà khoa học nhí ·
/// 2 nhà vật lý (tóc bạc, ria) · 3 thiên tài vũ trụ (nguyên tử quay quanh, hào quang).
class OwlView extends StatefulWidget {
  const OwlView({super.key, this.mood = 'idle', this.size = 200, this.stage = 3, this.waving = false});

  final String mood;
  final double size;
  final int stage;
  final bool waving;

  @override
  State<OwlView> createState() => _OwlViewState();
}

class _OwlViewState extends State<OwlView> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size * 1.1,
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) => CustomPaint(
            painter: ScientistPainter(mood: widget.mood, t: _c.value, stage: widget.stage, waving: widget.waving),
          ),
        ),
      ),
    );
  }
}

class ScientistPainter extends CustomPainter {
  ScientistPainter({required this.mood, required this.t, required this.stage, required this.waving});

  final String mood;
  final double t; // 0..1 lặp lại
  final int stage;
  final bool waving;

  static const _skin = Color(0xFFF6CFA8);
  static const _skinDark = Color(0xFFE7B286);
  static const _sweater = Color(0xFF6D7FA3);
  static const _sweaterDark = Color(0xFF55658A);
  static const _pants = Color(0xFF3B4256);
  static const _cheek = Color(0x66FF8A80);

  bool get _old => stage >= 2;
  Color get _hair => _old ? const Color(0xFFF7F8FA) : const Color(0xFF4E342E);
  Color get _hairEdge => _old ? const Color(0xFFC3CAD6) : const Color(0xFF3E2723);
  Color get _brow => _old ? const Color(0xFFB0B7C3) : const Color(0xFF3E2723);
  double get _wave => math.sin(t * 2 * math.pi);
  bool get _happy => mood == 'encouraging' || mood == 'celebrating';

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 200;
    canvas.save();
    canvas.scale(s, s);

    // bóng dưới chân
    canvas.drawOval(Rect.fromCenter(center: const Offset(100, 212), width: 110, height: 14),
        Paint()..color = Colors.black.withValues(alpha: 0.10));
    if (stage >= 3) _aura(canvas);

    final bounce = switch (mood) {
      'celebrating' => -(math.sin(t * 4 * math.pi).abs()) * 14,
      'sleepy' => 2.0,
      _ => _wave * 2,
    };
    final tilt = switch (mood) {
      'idle' => math.sin(t * 2 * math.pi) * 0.03,
      'asking' => 0.05,
      'thinking' => -0.05,
      _ => 0.0,
    };
    final scale = switch (stage) { 0 => 0.8, 1 => 0.9, _ => 1.0 };

    canvas.save();
    canvas.translate(100, 210 + bounce);
    canvas.scale(scale, scale);
    canvas.rotate(tilt);
    canvas.translate(-100, -210);

    _legs(canvas);
    _arms(canvas, back: true);
    _torso(canvas);
    _head(canvas);
    _arms(canvas, back: false);
    if (mood == 'sleepy') _nightcap(canvas);
    canvas.restore();

    if (stage >= 3 && mood != 'sleepy' && mood != 'thinking') _atom(canvas);
    if (stage == 2 && mood == 'idle') _formula(canvas);
    _extras(canvas);
    canvas.restore();
  }

  // ------------------------------------------------------------------ thân
  void _legs(Canvas c) {
    final p = Paint()..color = _pants;
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(74, 182, 22, 24), const Radius.circular(6)), p);
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(104, 182, 22, 24), const Radius.circular(6)), p);
    final shoe = Paint()..color = const Color(0xFF2B2B2B);
    c.drawOval(Rect.fromCenter(center: const Offset(84, 207), width: 32, height: 12), shoe);
    c.drawOval(Rect.fromCenter(center: const Offset(116, 207), width: 32, height: 12), shoe);
  }

  void _torso(Canvas c) {
    final body = Path()
      ..moveTo(62, 140)
      ..quadraticBezierTo(100, 122, 138, 140)
      ..quadraticBezierTo(150, 150, 146, 190)
      ..lineTo(54, 190)
      ..quadraticBezierTo(50, 150, 62, 140)
      ..close();
    c.drawPath(body, Paint()..color = _sweater);
    // cổ áo sơ mi trắng + cà vạt nơ
    final v = Path()
      ..moveTo(84, 134)
      ..lineTo(100, 160)
      ..lineTo(116, 134)
      ..close();
    c.drawPath(v, Paint()..color = Colors.white);
    final bow = Paint()..color = const Color(0xFFD84315);
    c.drawPath(
        Path()
          ..moveTo(100, 142)
          ..lineTo(90, 136)
          ..lineTo(90, 148)
          ..close(),
        bow);
    c.drawPath(
        Path()
          ..moveTo(100, 142)
          ..lineTo(110, 136)
          ..lineTo(110, 148)
          ..close(),
        bow);
    c.drawCircle(const Offset(100, 142), 3.5, bow);
    // đường viền áo len + cúc
    final edge = Paint()
      ..color = _sweaterDark
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;
    c.drawLine(const Offset(100, 160), const Offset(100, 190), edge);
    for (final y in [168.0, 180.0]) {
      c.drawCircle(Offset(105, y), 2.6, Paint()..color = _sweaterDark);
    }
  }

  /// Tay: góc 0 = buông thẳng xuống. [back]: vẽ tay phía sau thân (khi buông) hay phía trước.
  void _arms(Canvas c, {required bool back}) {
    var l = 0.22, r = -0.22;
    var pointing = false, thumb = false, chin = false, ear = false;
    switch (mood) {
      case 'celebrating':
        final up = math.sin(t * 4 * math.pi) * 0.25;
        l = 2.5 + up;
        r = -2.5 - up;
      case 'asking':
        r = -2.75; // giơ ngón tay "Eureka!"
        pointing = true;
      case 'encouraging':
        r = -1.9 + _wave * 0.1; // giơ ngón cái
        thumb = true;
      case 'thinking':
        r = -2.55; // tay chống cằm
        chin = true;
      case 'listening':
        r = -2.95; // tay khum sau tai
        ear = true;
      default:
        break;
    }
    if (waving) r = -2.5 + math.sin(t * 6 * math.pi) * 0.4;
    // tay buông → vẽ phía sau; tay giơ → vẽ phía trước
    if ((l.abs() < 1.2) == back) _arm(c, const Offset(62, 144), l, left: true);
    if ((r.abs() < 1.2) == back) {
      _arm(c, const Offset(138, 144), r,
          left: false, pointing: pointing, thumb: thumb, short: chin || ear);
    }
  }

  void _arm(Canvas c, Offset pivot, double angle,
      {required bool left, bool pointing = false, bool thumb = false, bool short = false}) {
    c.save();
    c.translate(pivot.dx, pivot.dy);
    c.rotate(angle);
    final len = short ? 44.0 : 52.0;
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(-11, -6, 22, len), const Radius.circular(11)),
        Paint()..color = _sweater);
    final hand = Offset(0, len + 4);
    c.drawCircle(hand, 11, Paint()..color = _skin);
    final finger = Paint()
      ..color = _skin
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    if (pointing) c.drawLine(hand, hand + const Offset(0, 16), finger);
    if (thumb) c.drawLine(hand, hand + Offset(left ? -12 : 12, 6), finger);
    c.restore();
  }

  // ------------------------------------------------------------------ đầu
  void _head(Canvas c) {
    // cổ
    c.drawRect(const Rect.fromLTWH(91, 116, 18, 14), Paint()..color = _skinDark);
    _hairBack(c);
    // tai
    final skin = Paint()..color = _skin;
    c.drawOval(Rect.fromCenter(center: const Offset(58, 90), width: 16, height: 22), skin);
    c.drawOval(Rect.fromCenter(center: const Offset(142, 90), width: 16, height: 22), skin);
    // mặt
    c.drawOval(Rect.fromCenter(center: const Offset(100, 86), width: 84, height: 90), skin);
    _hairFront(c);
    _face(c);
  }

  /// Mái tóc bồng bềnh (lớp sau): các "đám mây" tóc quanh đầu, khẽ rung theo thời gian.
  void _hairBack(Canvas c) {
    final fill = Paint()..color = _hair;
    final edge = Paint()
      ..color = _hairEdge
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final puff = _old ? 1.0 : 0.72; // tóc thiên tài bồng hơn
    final rnd = math.Random(11);
    for (var i = 0; i < 11; i++) {
      final a = math.pi + i * math.pi / 10; // nửa trên đầu, từ trái sang phải
      final wig = math.sin(t * 2 * math.pi + i) * 1.6;
      final rr = (16 + rnd.nextDouble() * 9) * puff;
      final p = Offset(100 + math.cos(a) * (46 + 6 * puff), 78 + math.sin(a) * (44 + 8 * puff) + wig);
      c.drawCircle(p, rr, fill);
      c.drawCircle(p, rr, edge);
    }
    // hai bên tai (Einstein có tóc xù hai bên)
    for (final x in [48.0, 152.0]) {
      for (var j = 0; j < 3; j++) {
        final p = Offset(x + (x < 100 ? -4.0 : 4.0) * j, 80 + j * 12.0 + _wave);
        final rr = (13 - j * 2) * puff;
        c.drawCircle(p, rr, fill);
        c.drawCircle(p, rr, edge);
      }
    }
  }

  void _hairFront(Canvas c) {
    // vài lọn tóc rủ trước trán
    final fill = Paint()..color = _hair;
    for (final o in const [Offset(82, 46), Offset(100, 42), Offset(118, 46)]) {
      c.drawCircle(o + Offset(0, _wave * 0.8), 11 * (_old ? 1.0 : 0.85), fill);
    }
  }

  void _face(Canvas c) {
    final ink = Paint()..color = AppColors.ink;
    final line = Paint()
      ..color = AppColors.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    // lông mày rậm (nhướn lên khi hỏi / vui)
    final browUp = mood == 'asking' || _happy ? -5.0 : (mood == 'thinking' ? 2.0 : 0.0);
    final brow = Paint()
      ..color = _brow
      ..style = PaintingStyle.stroke
      ..strokeWidth = _old ? 7 : 5
      ..strokeCap = StrokeCap.round;
    c.drawArc(Rect.fromCenter(center: Offset(82, 72 + browUp), width: 26, height: 14), math.pi + 0.3, math.pi - 0.6,
        false, brow);
    c.drawArc(Rect.fromCenter(center: Offset(118, 72 + browUp + (mood == 'asking' ? -3 : 0)), width: 26, height: 14),
        math.pi + 0.3, math.pi - 0.6, false, brow);

    final blink = mood != 'sleepy' && t > 0.94;
    for (final cx in [82.0, 118.0]) {
      final center = Offset(cx, 84);
      if (mood == 'sleepy') {
        c.drawArc(Rect.fromCenter(center: center, width: 18, height: 12), 0.2, math.pi - 0.4, false, line);
        continue;
      }
      if (_happy) {
        c.drawArc(Rect.fromCenter(center: center.translate(0, 3), width: 18, height: 14), math.pi + 0.25,
            math.pi - 0.5, false, line);
        continue;
      }
      if (blink) {
        c.drawLine(center.translate(-8, 0), center.translate(8, 0), line);
        continue;
      }
      c.drawOval(Rect.fromCenter(center: center, width: 20, height: 22), Paint()..color = Colors.white);
      var look = Offset.zero;
      if (mood == 'thinking') look = Offset(-3 + math.sin(t * 2 * math.pi) * 2, -5);
      if (mood == 'asking') look = const Offset(4, -2);
      if (mood == 'listening') look = const Offset(3, 0);
      c.drawCircle(center + look, 6.5, ink);
      c.drawCircle(center + look + const Offset(2.5, -2.5), 2.2, Paint()..color = Colors.white);
    }
    if (_happy) {
      c.drawCircle(const Offset(70, 102), 7, Paint()..color = _cheek);
      c.drawCircle(const Offset(130, 102), 7, Paint()..color = _cheek);
    }
    // mũi to tròn
    c.drawOval(Rect.fromCenter(center: const Offset(100, 98), width: 18, height: 16), Paint()..color = _skinDark);
    // miệng
    if (mood == 'celebrating') {
      final m = Path()
        ..moveTo(88, 114)
        ..quadraticBezierTo(100, 132, 112, 114)
        ..close();
      c.drawPath(m, Paint()..color = const Color(0xFF8E2A2A));
      c.drawOval(Rect.fromCenter(center: const Offset(100, 122), width: 10, height: 7), Paint()..color = const Color(0xFFFF8A8A));
    } else if (mood != 'sleepy') {
      c.drawArc(Rect.fromCenter(center: const Offset(100, 112), width: _happy ? 26 : 18, height: 14), 0.25,
          math.pi - 0.5, false, line);
    }
    // ria mép (bồng khi lớn)
    if (stage >= 1) {
      final big = _old ? 1.0 : 0.65;
      final m = Paint()..color = _hair;
      final mEdge = Paint()
        ..color = _hairEdge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      for (final dx in [-9.0, 9.0]) {
        final r = Rect.fromCenter(center: Offset(100 + dx * big, 106), width: 22 * big, height: 11 * big);
        c.drawOval(r, m);
        c.drawOval(r, mEdge);
      }
    }
  }

  void _nightcap(Canvas c) {
    final cap = Path()
      ..moveTo(52, 60)
      ..quadraticBezierTo(100, 22, 150, 60)
      ..lineTo(178, 26)
      ..quadraticBezierTo(110, 4, 52, 60)
      ..close();
    c.drawPath(cap, Paint()..color = AppColors.think);
    c.drawCircle(const Offset(180, 26), 9, Paint()..color = Colors.white);
  }

  // ------------------------------------------------------------------ hiệu ứng "vũ trụ"
  void _aura(Canvas c) {
    final glow = 0.6 + 0.4 * math.sin(t * 2 * math.pi);
    c.drawCircle(
      const Offset(100, 100),
      98,
      Paint()
        ..shader = RadialGradient(colors: [
          const Color(0xFF7C4DFF).withValues(alpha: 0.28 * glow),
          const Color(0xFF7C4DFF).withValues(alpha: 0),
        ]).createShader(Rect.fromCircle(center: const Offset(100, 100), radius: 98)),
    );
  }

  /// Nguyên tử nhỏ quay cạnh đầu (thiên tài vũ trụ) – không che mặt.
  void _atom(Canvas c) {
    final center = Offset(166, 30 + _wave * 3);
    final orbit = Paint()
      ..color = const Color(0xFF80D8FF).withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    c.drawCircle(center, 10, Paint()..color = const Color(0xFF80D8FF).withValues(alpha: 0.25));
    c.drawCircle(center, 5, Paint()..color = const Color(0xFFFFD54F));
    for (var k = 0; k < 3; k++) {
      c.save();
      c.translate(center.dx, center.dy);
      c.rotate(k * math.pi / 3 + t * 0.6);
      c.drawOval(Rect.fromCenter(center: Offset.zero, width: 56, height: 18), orbit);
      final a = t * 2 * math.pi * (1.5 + k * 0.4) + k * 2;
      c.drawCircle(Offset(math.cos(a) * 28, math.sin(a) * 9), 3.2, Paint()..color = const Color(0xFFE1F5FE));
      c.restore();
    }
  }

  void _formula(Canvas c) {
    final tp = TextPainter(
      text: const TextSpan(
          text: 'E=mc²',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF7C4DFF), fontStyle: FontStyle.italic)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, Offset(140, 18 + _wave * 3));
  }

  void _extras(Canvas c) {
    switch (mood) {
      case 'listening':
        for (var i = 0; i < 3; i++) {
          final phase = (t * 2 + i / 3) % 1.0;
          final p = Paint()
            ..color = AppColors.sky.withValues(alpha: 1 - phase)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..strokeCap = StrokeCap.round;
          final r = 12 + phase * 24;
          c.drawArc(Rect.fromCircle(center: const Offset(172, 90), radius: r), -0.7, 1.4, false, p);
        }
      case 'thinking':
        final glow = 0.5 + 0.5 * math.sin(t * 4 * math.pi);
        c.drawCircle(const Offset(170, 26), 22, Paint()..color = AppColors.sun.withValues(alpha: 0.25 * glow));
        c.drawCircle(const Offset(170, 26), 13, Paint()..color = AppColors.sun);
        c.drawRect(const Rect.fromLTWH(164, 38, 12, 8), Paint()..color = Colors.grey.shade500);
      case 'celebrating':
        final rnd = math.Random(7);
        const colors = [AppColors.sun, AppColors.sky, AppColors.success, AppColors.orange, AppColors.think];
        for (var i = 0; i < 14; i++) {
          final x = rnd.nextDouble() * 200;
          final y = ((rnd.nextDouble() + t) % 1.0) * 200 - 10;
          c.save();
          c.translate(x, y);
          c.rotate(t * 6 + i);
          c.drawRect(const Rect.fromLTWH(-4, -2, 8, 4), Paint()..color = colors[i % colors.length]);
          c.restore();
        }
        _star(c, Offset(26, 40 - math.sin(t * 2 * math.pi) * 6), 12);
        _star(c, Offset(176, 56 + math.sin(t * 2 * math.pi) * 6), 9);
      case 'sleepy':
        for (var i = 0; i < 2; i++) {
          final phase = (t + i * 0.5) % 1.0;
          final tp = TextPainter(
            text: TextSpan(
                text: 'Z',
                style: TextStyle(
                    fontSize: 18 + i * 8, fontWeight: FontWeight.w900, color: AppColors.think.withValues(alpha: 1 - phase))),
            textDirection: TextDirection.ltr,
          )..layout();
          tp.paint(c, Offset(150 + phase * 20 + i * 14, 40 - phase * 30 - i * 10));
        }
      default:
        break;
    }
  }

  void _star(Canvas c, Offset center, double r) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final rad = i.isEven ? r : r * 0.45;
      final a = -math.pi / 2 + i * math.pi / 5;
      final p = center + Offset(math.cos(a) * rad, math.sin(a) * rad);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    path.close();
    c.drawPath(path, Paint()..color = AppColors.sun);
  }

  @override
  bool shouldRepaint(ScientistPainter old) =>
      old.t != t || old.mood != mood || old.stage != stage || old.waving != waving;
}
