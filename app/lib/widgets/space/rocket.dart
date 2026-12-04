import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'astronaut_art.dart';
import 'space_art.dart';

/// 🚀 Tàu vũ trụ (mũi hướng sang phải), tâm thân tàu ở gốc toạ độ, dài ~250 đơn vị.
/// Đường viền dựng sẵn một lần; mỗi khung hình chỉ vẽ lại lửa + khói theo thời gian.
class Rocket {
  static final _body = Path()
    ..moveTo(-104, -30)
    ..lineTo(36, -34)
    ..cubicTo(84, -34, 112, -16, 124, 0)
    ..cubicTo(112, 16, 84, 34, 36, 34)
    ..lineTo(-104, 30)
    ..quadraticBezierTo(-112, 0, -104, -30)
    ..close();
  static final _finTop = Path()
    ..moveTo(-46, -31)
    ..lineTo(-98, -30)
    ..lineTo(-124, -78)
    ..quadraticBezierTo(-108, -80, -96, -74)
    ..close();
  static final _finBottom = Path()
    ..moveTo(-46, 31)
    ..lineTo(-98, 30)
    ..lineTo(-124, 78)
    ..quadraticBezierTo(-108, 80, -96, 74)
    ..close();
  static final _finMid = Path()
    ..moveTo(-58, -5)
    ..lineTo(-112, -3)
    ..lineTo(-128, 8)
    ..lineTo(-62, 7)
    ..close();
  static final _nozzle = Path()
    ..moveTo(-106, -20)
    ..lineTo(-128, -26)
    ..lineTo(-128, 26)
    ..lineTo(-106, 20)
    ..close();

  static const windowCenter = Offset(40, -4);
  static const windowRadius = 23.0;

  /// [thrust] 0..1: lửa dài/ngắn (bay nhanh lúc lướt qua hành tinh).
  static void paint(Canvas canvas, Offset pos, double scale, double t, double thrust, ui.Image? face,
      {double angle = 0}) {
    canvas.save();
    canvas.translate(pos.dx, pos.dy);
    canvas.rotate(angle);
    canvas.scale(scale);

    _exhaust(canvas, t, thrust);
    _flame(canvas, t, thrust);

    // cánh trên/dưới (sau thân)
    final finPaint = Paint()
      ..shader = ui.Gradient.linear(const Offset(0, -80), const Offset(0, 80),
          const [Color(0xFFFF7A6B), Color(0xFFD7263D), Color(0xFFFF7A6B)], const [0, 0.5, 1]);
    canvas.drawPath(_finTop, finPaint);
    canvas.drawPath(_finBottom, finPaint);
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = const Color(0xFF8E1B2A);
    canvas.drawPath(_finTop, edge);
    canvas.drawPath(_finBottom, edge);

    // ống phụt
    canvas.drawPath(
        _nozzle,
        Paint()
          ..shader = ui.Gradient.linear(const Offset(0, -26), const Offset(0, 26),
              const [Color(0xFF9AA3B2), Color(0xFF4A5262), Color(0xFF2C323D)], const [0, 0.55, 1]));

    // thân kim loại: sáng ở trên, tối dần xuống dưới (hình trụ)
    canvas.drawPath(
        _body,
        Paint()
          ..shader = ui.Gradient.linear(const Offset(0, -34), const Offset(0, 34),
              const [Color(0xFFFFFFFF), Color(0xFFE8EEF7), Color(0xFFB8C4D6), Color(0xFF6F7E96)], const [0, 0.32, 0.72, 1]));
    canvas.save();
    canvas.clipPath(_body);
    // mũi đỏ
    canvas.drawRect(
        const Rect.fromLTRB(82, -40, 130, 40),
        Paint()
          ..shader = ui.Gradient.linear(const Offset(0, -34), const Offset(0, 34),
              const [Color(0xFFFF8A80), Color(0xFFE53935), Color(0xFF8E1B2A)], const [0, 0.45, 1]));
    // sọc xanh
    canvas.drawRect(
        const Rect.fromLTRB(-36, -40, -24, 40),
        Paint()
          ..shader = ui.Gradient.linear(const Offset(0, -34), const Offset(0, 34),
              const [Color(0xFF82B1FF), Color(0xFF2962FF), Color(0xFF0D2A7A)], const [0, 0.5, 1]));
    // đường ghép tấm vỏ
    final seam = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = const Color(0x407D8AA0);
    for (final x in [-70.0, 4.0, 70.0]) {
      canvas.drawLine(Offset(x, -40), Offset(x, 40), seam);
    }
    // vệt sáng phản chiếu
    canvas.drawRRect(RRect.fromLTRBR(-92, -25, 62, -19, const Radius.circular(3)), Paint()..color = const Color(0x99FFFFFF));
    canvas.restore();
    canvas.drawPath(
        _body,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0xFF5C6B82));

    // cánh giữa (phía trước thân)
    canvas.drawPath(
        _finMid,
        Paint()
          ..shader = ui.Gradient.linear(const Offset(0, -5), const Offset(0, 8), const [Color(0xFFE53935), Color(0xFF8E1B2A)]));

    // cờ Việt Nam
    canvas.drawRRect(RRect.fromLTRBR(-84, -15, -58, 2, const Radius.circular(2)), Paint()..color = const Color(0xFFDA251D));
    canvas.drawPath(starPath5(const Offset(-71, -6.5), 6.2), Paint()..color = const Color(0xFFFFDD00));

    // ô cửa tròn nhỏ
    const ph = Offset(-4, -4);
    canvas.drawCircle(ph, 8.5, Paint()..color = const Color(0xFF7D8AA0));
    canvas.drawCircle(
        ph, 6.5, Paint()..shader = ui.Gradient.radial(ph + const Offset(-2, -3), 8, const [Color(0xFFB3E5FC), Color(0xFF1565C0)]));

    // cửa buồng lái: phi hành gia (mặt bé) nhìn ra
    const wc = windowCenter;
    canvas.drawCircle(wc, windowRadius + 5, Paint()..color = const Color(0xFF7D8AA0));
    canvas.drawCircle(wc, windowRadius + 5, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = const Color(0xFF4A5468));
    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: wc, radius: windowRadius)));
    canvas.drawCircle(
        wc,
        windowRadius,
        Paint()
          ..shader = ui.Gradient.radial(wc + const Offset(-6, -8), windowRadius * 1.4,
              const [Color(0xFF2B3A67), Color(0xFF0B1230)]));
    AstronautArt.paintHead(canvas, wc + const Offset(0, 7), windowRadius * 0.92, face);
    canvas.restore();
    // kính buồng lái lấp lánh
    canvas.drawArc(Rect.fromCircle(center: wc, radius: windowRadius - 4), math.pi * 1.1, math.pi * 0.35, false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..color = const Color(0x8CFFFFFF));
    // đèn nhấp nháy ở chóp cánh
    final blink = (math.sin(t * 5) + 1) / 2;
    canvas.drawCircle(const Offset(-118, -74), 4, Paint()..color = Color.lerp(const Color(0xFF7A1020), const Color(0xFFFF5252), blink)!);
    canvas.drawCircle(const Offset(-118, 74), 4,
        Paint()..color = Color.lerp(const Color(0xFF0B5E20), const Color(0xFF69F0AE), 1 - blink)!);

    canvas.restore();
  }

  static void _flame(Canvas canvas, double t, double thrust) {
    final flick = 0.82 + 0.1 * math.sin(t * 31) + 0.08 * math.sin(t * 47 + 1.3);
    final len = (58 + 80 * thrust) * flick;
    const x0 = -128.0;
    Path drop(double l, double w) => Path()
      ..moveTo(x0, -w)
      ..quadraticBezierTo(x0 - l * 0.45, -w * 1.05, x0 - l, 0)
      ..quadraticBezierTo(x0 - l * 0.45, w * 1.05, x0, w)
      ..close();
    // quầng sáng
    canvas.drawCircle(
        const Offset(x0 - 12, 0),
        60 + 30 * thrust,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(const Offset(x0 - 12, 0), 60 + 30 * thrust,
              const [Color(0x66FF9100), Color(0x00FF6D00)]));
    canvas.drawPath(
        drop(len, 22),
        Paint()
          ..shader = ui.Gradient.linear(const Offset(x0, 0), Offset(x0 - len, 0),
              const [Color(0xFFFFB300), Color(0xCCFF6D00), Color(0x00FF3D00)], const [0, 0.55, 1]));
    canvas.drawPath(
        drop(len * 0.68, 14),
        Paint()
          ..shader = ui.Gradient.linear(const Offset(x0, 0), Offset(x0 - len * 0.68, 0),
              const [Color(0xFFFFF59D), Color(0xCCFFD54F), Color(0x00FFB300)], const [0, 0.5, 1]));
    canvas.drawPath(
        drop(len * 0.36, 7),
        Paint()
          ..shader = ui.Gradient.linear(const Offset(x0, 0), Offset(x0 - len * 0.36, 0),
              const [Color(0xFFFFFFFF), Color(0x00B3E5FC)]));
  }

  /// Khói/tia lửa bay về phía sau (không lưu trạng thái: tính từ thời gian).
  static void _exhaust(Canvas canvas, double t, double thrust) {
    const n = 22;
    final p = Paint();
    for (var i = 0; i < n; i++) {
      final age = (t * 0.9 + i / n) % 1.0;
      final seed = math.sin(i * 12.9898) * 43758.5453;
      final jitter = (seed - seed.floorToDouble()) - 0.5;
      final x = -140 - age * (150 + 120 * thrust);
      final y = jitter * age * 60;
      final r = 5 + age * 16;
      final hot = 1 - age;
      p.color = Color.lerp(const Color(0xFFFFB74D), const Color(0xFF9FA8DA), age.clamp(0.0, 1.0))!
          .withValues(alpha: (0.38 * hot * hot).clamp(0.0, 1.0));
      canvas.drawCircle(Offset(x, y), r, p);
    }
  }

  /// Vùng chạm của tàu (toạ độ màn hình) để mở màn hóa thân.
  static Rect hitRect(Offset pos, double scale) =>
      Rect.fromLTRB(pos.dx - 135 * scale, pos.dy - 80 * scale, pos.dx + 128 * scale, pos.dy + 80 * scale);
}
