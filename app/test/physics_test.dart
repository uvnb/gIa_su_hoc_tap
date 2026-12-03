import 'dart:math' as math;

import 'package:cu_to_mo/features/physics/engine3d.dart';
import 'package:cu_to_mo/features/physics/physics_logic.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Bộ vẽ 3D', () {
    test('mặt khối hộp hướng ra ngoài', () {
      final m = box(const V3(1, 2, 3), const V3(2, 2, 2), Colors.red);
      expect(m.faces.length, 6);
      for (final f in m.faces) {
        expect(f.normal.dot(f.centroid - const V3(1, 2, 3)), greaterThan(0));
      }
    });

    test('trụ và cầu: mọi mặt hướng ra ngoài', () {
      for (final m in [cylinder(V3.zero, 1, 2, Colors.blue), sphere(V3.zero, 1, Colors.green), cone(V3.zero, 1, 2, Colors.red)]) {
        for (final f in m.faces) {
          expect(f.normal.dot(f.centroid), greaterThan(0));
        }
      }
    });

    test('máy quay: tâm cảnh nằm giữa màn hình, vật cao hơn thì ở trên', () {
      final cam = Camera(yaw: 0.3, pitch: 0.4);
      const size = Size(800, 600);
      final c = cam.project(V3.zero, size)!;
      expect(c.dx, closeTo(400, 0.01));
      expect(c.dy, closeTo(300, 0.01));
      expect(cam.project(const V3(0, 1, 0), size)!.dy, lessThan(c.dy));
    });

    test('thanh nối đúng hai đầu', () {
      final m = rod(const V3(0, 0, 0), const V3(3, 1, 2), 0.1, Colors.black);
      final xs = m.faces.expand((f) => f.pts).map((p) => p.x);
      expect(xs.reduce(math.max), closeTo(3, 0.15));
      expect(xs.reduce(math.min), closeTo(0, 0.15));
    });
  });

  test('mạch điện: chỉ sáng khi mạch kín bằng vật dẫn điện', () {
    final full = {
      'power': CircuitPart.battery,
      'lamp': CircuitPart.bulb,
      'switch': CircuitPart.switcher,
      'gap': CircuitPart.key,
    };
    expect(circuitClosed(full, switchOn: true), isTrue);
    expect(circuitClosed(full, switchOn: false), isFalse);
    expect(circuitClosed({...full, 'gap': CircuitPart.eraser}, switchOn: true), isFalse);
    expect(circuitClosed({...full, 'gap': CircuitPart.copper}, switchOn: true), isTrue);
    expect(circuitClosed(Map.of(full)..remove('power'), switchOn: true), isFalse);
  });

  test('đòn bẩy: 2 kg ở vị trí 1 cân bằng 1 kg ở vị trí 2', () {
    expect(seesawBalanced({-2: 1, 1: 2}), isTrue);
    expect(seesawBalanced({-2: 1, 2: 2}), isFalse);
    expect(seesawAngle({3: 3}), lessThan(0)); // bên phải nặng → chúi xuống
    expect(seesawAngle({-3: 3}), greaterThan(0));
  });

  test('nổi hay chìm theo khối lượng riêng', () {
    final byId = {for (final f in floatItems) f.id: f};
    expect(byId['wood']!.floats, isTrue);
    expect(byId['ice']!.floats, isTrue);
    expect(byId['stone']!.floats, isFalse);
    expect(byId['coin']!.floats, isFalse);
    expect(submergedFraction(byId['ice']!), greaterThan(submergedFraction(byId['wood']!)));
  });

  test('dốc: dốc hơn chạy xa hơn; thảm làm xe dừng sớm hơn băng', () {
    final ice = surfaces.firstWhere((s) => s.id == 'ice').mu;
    final carpet = surfaces.firstWhere((s) => s.id == 'carpet').mu;
    expect(simulateRamp(40, 0.2).floorDist, greaterThan(simulateRamp(20, 0.2).floorDist));
    expect(simulateRamp(35, ice).floorDist, greaterThan(simulateRamp(35, carpet).floorDist));
    expect(simulateRamp(10, carpet).moves, isFalse); // dốc thoải + ma sát lớn → đứng yên
    final r = simulateRamp(30, 0.2);
    expect(rampPosition(r, 30, 0.2, r.tRamp).s, closeTo(rampLength, 0.01));
  });

  test('bóng đổ: đèn càng thấp bóng càng dài', () {
    expect(shadowLength(1, 2, 3), greaterThan(shadowLength(1, 5, 3)));
    final g0 = projectToGround(const V3(0, 4, 0), const V3(1, 2, 0))!;
    expect(g0.y, closeTo(0, 1e-9));
    expect(g0.x, closeTo(2, 1e-9));
    final hull = convexHullXZ(const [V3(0, 0, 0), V3(1, 0, 0), V3(1, 0, 1), V3(0, 0, 1), V3(0.5, 0, 0.5)]);
    expect(hull.length, 4);
  });

  test('mặt trời: sáng sớm bóng dài, trưa bóng ngắn, bóng ngược phía mặt trời', () {
    expect(sunShadowRatio(7), greaterThan(2.5));
    expect(sunShadowRatio(12), lessThan(0.2));
    expect(sunShadowRatio(17), greaterThan(sunShadowRatio(15)));
    final morning = sunPosition(8);
    expect(morning.x, greaterThan(0)); // mọc phía đông (+x)
    final dir = (V3.zero - morning).unit;
    final tip = projectAlong(dir, const V3(0, 1, 0));
    expect(tip.y, closeTo(0, 1e-9));
    expect(tip.x, lessThan(0)); // bóng ngả về phía tây
  });
}
