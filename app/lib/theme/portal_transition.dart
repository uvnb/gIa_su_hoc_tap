import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Chỗ ngón tay chạm gần nhất (main.dart ghi lại cho cả app) – tâm "cổng không gian" khi mở trang mới.
class TapTracker {
  static Offset? _last;
  static DateTime _at = DateTime.fromMillisecondsSinceEpoch(0);

  static void record(Offset p) {
    _last = p;
    _at = DateTime.now();
  }

  /// Chạm trong 1,5 giây gần đây (trang mở do bé bấm); trang tự mở (hẹn giờ…) → null.
  static Offset? get recent => DateTime.now().difference(_at) < const Duration(milliseconds: 1500) ? _last : null;
}

/// 🌀 Chuyển trang kiểu "cổng không gian": trang mới mở ra trong vòng tròn sáng loang từ chỗ bé chạm
/// (viền xanh-tím lấp lánh), trang cũ lùi nhẹ và tối đi. Quay về: vòng tròn thu lại đúng chỗ đã mở.
/// Không đổi cấu trúc cây widget giữa các khung hình → trang không bị dựng lại, không mất trạng thái.
class PortalTransitionsBuilder extends PageTransitionsBuilder {
  const PortalTransitionsBuilder();

  static final _origins = Expando<Offset>();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 560);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 420);

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation, Widget child) {
    final size = MediaQuery.sizeOf(context);
    final origin = _origins[route] ??= TapTracker.recent ?? size.center(Offset.zero);
    return _Portal(origin: origin, animation: animation, secondary: secondaryAnimation, child: child);
  }
}

class _Portal extends StatelessWidget {
  const _Portal({required this.origin, required this.animation, required this.secondary, required this.child});
  final Offset origin;
  final Animation<double> animation, secondary;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final maxR = [Offset.zero, Offset(size.width, 0), Offset(0, size.height), Offset(size.width, size.height)]
        .map((c) => (c - origin).distance)
        .reduce(math.max);
    final align = Alignment(
      size.width > 0 ? origin.dx / size.width * 2 - 1 : 0,
      size.height > 0 ? origin.dy / size.height * 2 - 1 : 0,
    );
    return AnimatedBuilder(
      animation: Listenable.merge([animation, secondary]),
      child: child,
      builder: (context, child) {
        final a = animation.value;
        final opening = a < 1;
        final e = Curves.easeInOutCubic.transform(a.clamp(0.0, 1.0));
        final r = maxR * e;
        final s = Curves.easeOut.transform(secondary.value.clamp(0.0, 1.0));
        return CustomPaint(
          foregroundPainter: _PortalPainter(origin, r, opening ? math.min(1.0, (1 - e) * 3) : 0, s),
          child: ClipPath(
            clipper: _CircleClipper(origin, r),
            clipBehavior: opening ? Clip.antiAlias : Clip.none,
            child: Transform.scale(
              scale: opening ? 1.1 - 0.1 * e : 1.0 - 0.04 * s,
              alignment: align,
              child: child,
            ),
          ),
        );
      },
    );
  }
}

class _CircleClipper extends CustomClipper<Path> {
  _CircleClipper(this.c, this.r);
  final Offset c;
  final double r;

  @override
  Path getClip(Size size) => Path()..addOval(Rect.fromCircle(center: c, radius: r));

  @override
  bool shouldReclip(_CircleClipper old) => old.r != r || old.c != c;
}

class _PortalPainter extends CustomPainter {
  _PortalPainter(this.c, this.r, this.ring, this.dim);
  final Offset c;
  final double r, ring, dim;

  @override
  void paint(Canvas canvas, Size size) {
    if (dim > 0.01) {
      canvas.drawRect(Offset.zero & size, Paint()..color = Color.fromRGBO(6, 8, 30, 0.38 * dim));
    }
    if (ring <= 0.01 || r < 2) return;
    // quầng sáng
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 30
          ..color = Color.fromRGBO(120, 200, 255, 0.22 * ring));
    // viền cổng: dải màu xoay
    final rot = r / 90;
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..shader = ui.Gradient.sweep(
            c,
            [
              Color.fromRGBO(0, 229, 255, ring),
              Color.fromRGBO(170, 0, 255, ring),
              Color.fromRGBO(255, 64, 129, ring),
              Color.fromRGBO(0, 229, 255, ring),
            ],
            const [0, 0.35, 0.7, 1],
            TileMode.clamp,
            rot,
            rot + 2 * math.pi,
          ));
    // tia lấp lánh chạy quanh viền
    final dot = Paint()..color = Color.fromRGBO(255, 255, 255, 0.9 * ring);
    for (var i = 0; i < 12; i++) {
      final ang = rot * 1.6 + i * math.pi / 6;
      canvas.drawCircle(c + Offset(math.cos(ang), math.sin(ang)) * r, 3 + (i % 3), dot);
    }
  }

  @override
  bool shouldRepaint(_PortalPainter old) => old.r != r || old.ring != ring || old.dim != dim || old.c != c;
}
