import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../theme/app_theme.dart';
import 'engine3d.dart';
import 'lab_common.dart';
import 'physics_logic.dart';

const shadowMissions = [
  LabMission('place', 'Đặt 3 vật vào sân', 'Kéo cây, bạn nhỏ và ngôi nhà vào sân nhé!',
      'Vật chắn ánh nắng nên phía sau vật có bóng tối, gọi là bóng đổ.'),
  LabMission('long', 'Bóng dài nhất', 'Kéo thanh giờ để bóng thật dài nhé!',
      'Sáng sớm và chiều tối, mặt trời ở thấp nên bóng rất dài.'),
  LabMission('short', 'Bóng ngắn nhất', 'Giờ làm cho bóng ngắn nhất nhé!',
      'Buổi trưa mặt trời lên cao nhất nên bóng ngắn nhất, nằm ngay dưới chân.'),
];

class _Thing {
  final String id, emoji, name;
  final V3 slot;
  const _Thing(this.id, this.emoji, this.name, this.slot);
}

const _things = [
  _Thing('tree', '🌳', 'Cây', V3(-2.4, 0, 0.6)),
  _Thing('kid', '🧒', 'Bạn nhỏ', V3(0, 0, -0.4)),
  _Thing('house', '🏠', 'Ngôi nhà', V3(2.5, 0, 0.9)),
];

/// ☀️ Hoạt cảnh mặt trời & bóng đổ: đặt vật vào sân, kéo giờ trong ngày, xem bóng dài/ngắn, đổi hướng.
class ShadowLab extends ConsumerStatefulWidget {
  const ShadowLab({super.key});

  @override
  ConsumerState<ShadowLab> createState() => _ShadowLabState();
}

class _ShadowLabState extends ConsumerState<ShadowLab> with LabProgress {
  @override
  String get labId => 'shadow';
  @override
  List<LabMission> get missions => shadowMissions;

  final Set<String> _placed = {};
  double _hour = 9;

  @override
  void initState() {
    super.initState();
    scene.camera
      ..dist = 12
      ..pitch = 0.6
      ..target = const V3(0, 0.8, 0);
    startLab('Đây là khoảng sân đầy nắng.');
  }

  @override
  void dispose() {
    stopLab();
    super.dispose();
  }

  void _put(String id) {
    if (_placed.contains(id)) return;
    ref.read(soundProvider).pop();
    setState(() => _placed.add(id));
    scene.repaint();
    if (!allDone && current.id == 'place' && _placed.length == _things.length) complete('place');
  }

  void _setHour(double h) {
    setState(() => _hour = h);
    scene.repaint();
  }

  void _hourDone() {
    if (allDone || !_placed.contains('kid')) return;
    final r = sunShadowRatio(_hour);
    if (current.id == 'long' && r >= 2.5) complete('long');
    if (current.id == 'short' && r <= 0.3) complete('short');
  }

  Mesh _thingMesh(String id, V3 c) {
    switch (id) {
      case 'tree':
        return cylinder(c + const V3(0, 0.6, 0), 0.16, 1.2, const Color(0xFF795548)) +
            cone(c + const V3(0, 1.75, 0), 0.75, 1.5, const Color(0xFF43A047), seg: 10);
      case 'kid':
        return cylinder(c + const V3(0, 0.45, 0), 0.22, 0.9, const Color(0xFF1E88E5), seg: 10) +
            sphere(c + const V3(0, 1.08, 0), 0.24, const Color(0xFFFFCC80), lat: 6, lon: 10);
      default:
        return box(c + const V3(0, 0.55, 0), const V3(1.4, 1.1, 1.2), const Color(0xFFFFF59D)) +
            cone(c + const V3(0, 1.45, 0), 1.05, 0.7, const Color(0xFFD84315), seg: 4).rotateY(math.pi / 4, c) +
            box(c + const V3(0, 0.35, -0.61), const V3(0.35, 0.7, 0.02), const Color(0xFF6D4C41));
    }
  }

  List<Mesh> _meshes() {
    final sun = sunPosition(_hour);
    final dir = (V3.zero - sun).unit;
    final out = <Mesh>[
      box(const V3(0, -0.1, 0), const V3(8, 0.2, 5), const Color(0xFF9CCC65)).layer(-2),
      sphere(sun, 0.55, const Color(0xFFFFD54F), glow: 1, lat: 5, lon: 10),
    ];
    for (final t in _things) {
      if (!_placed.contains(t.id)) {
        out.add(cylinder(t.slot + const V3(0, 0.02, 0), 0.6, 0.03, const Color(0xFFFFD54F), opacity: 0.5, seg: 18).layer(-1));
        continue;
      }
      final m = _thingMesh(t.id, t.slot);
      // bóng đổ = bao lồi của mọi đỉnh chiếu xuống đất theo tia nắng
      final pts = [for (final f in m.faces) for (final p in f.pts) projectAlong(dir, p)];
      final hull = convexHullXZ(pts);
      if (hull.length >= 3) {
        out.add(Mesh([
          Face([for (final p in hull) V3(p.x, 0.006, p.z)], Colors.black, opacity: 0.28, twoSided: true, layer: -1)
        ]));
      }
      out.add(m);
    }
    return out;
  }

  List<(V3, String)> _labels() => [
        for (final t in _things)
          if (!_placed.contains(t.id)) (t.slot + const V3(0, 0.5, 0), '+ ${t.emoji}'),
      ];

  String get _clock => '${_hour.floor()}:${_hour % 1 >= 0.5 ? '30' : '00'}';

  @override
  Widget build(BuildContext context) {
    final icon = _hour < 10 ? '🌅' : (_hour < 14 ? '☀️' : '🌇');
    return LabShell(
      emoji: '☀️',
      title: 'Mặt trời & bóng',
      lab: this,
      onDrop: (id, _) => _put(id),
      scene: Scene3D(controller: scene, meshes: _meshes, labels: _labels),
      tray: [
        for (final t in _things)
          PartChip(id: t.id, emoji: t.emoji, label: t.name, selected: _placed.contains(t.id), onTap: () => _put(t.id)),
      ],
      actions: [
        Text('$icon $_clock', textAlign: TextAlign.center, style: titleStyle(24)),
        Slider(value: _hour, min: 6, max: 18, divisions: 24, onChanged: _setHour, onChangeEnd: (_) => _hourDone()),
      ],
    );
  }
}
