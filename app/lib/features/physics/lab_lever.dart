import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import 'engine3d.dart';
import 'lab_common.dart';
import 'physics_logic.dart';

const leverMissions = [
  LabMission('tilt', 'Làm bập bênh nghiêng', 'Kéo một khối đặt lên bập bênh xem điều gì xảy ra nhé!',
      'Bên nặng hơn chúi xuống, bên nhẹ hơn bị nâng lên.'),
  LabMission('balance', 'Làm thăng bằng', 'Bên trái có khối 2 ký. Bạn đặt khối bên phải cho bập bênh thăng bằng nhé!',
      'Thăng bằng khi nặng nhân xa bên trái bằng nặng nhân xa bên phải.'),
  LabMission('lever', 'Khối 1 ký nâng khối 3 ký', 'Chỉ có khối 1 ký. Bạn làm sao nâng được khối 3 ký?',
      'Đặt xa điểm tựa thì vật nhẹ cũng nâng được vật nặng. Đó chính là đòn bẩy!'),
];

const _blockColor = {1: Color(0xFF4FC3F7), 2: Color(0xFFFFB74D), 3: Color(0xFFE57373)};
const _blockSize = {1: 0.5, 2: 0.66, 3: 0.82};

/// ⚖️ Hoạt cảnh đòn bẩy: đặt khối lên bập bênh, bập bênh nghiêng theo "nặng × xa".
class LeverLab extends ConsumerStatefulWidget {
  const LeverLab({super.key});

  @override
  ConsumerState<LeverLab> createState() => _LeverLabState();
}

class _LeverLabState extends ConsumerState<LeverLab> with SingleTickerProviderStateMixin, LabProgress {
  @override
  String get labId => 'lever';
  @override
  List<LabMission> get missions => leverMissions;

  static const _pivot = V3(0, 1.3, 0);
  static const _step = 1.15;
  final Map<int, int> _placed = {}; // vị trí (-3..3) → kg
  final Set<int> _locked = {};
  double _angle = 0;
  late final Ticker _ticker;
  bool _checking = false;

  List<int> get _weights => current.id == 'lever' && !allDone ? const [1] : const [1, 2, 3];

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((_) {
      final target = seesawAngle(_placed);
      _angle += (target - _angle) * 0.12;
      if ((target - _angle).abs() < 0.001) {
        _angle = target;
        _ticker.stop();
      }
      scene.repaint();
    });
    startLab('Đây là cái bập bênh.');
  }

  @override
  void dispose() {
    _ticker.dispose();
    stopLab();
    super.dispose();
  }

  @override
  void onMissionStart() {
    _placed.clear();
    _locked.clear();
    if (current.id == 'balance') {
      _placed[-2] = 2;
      _locked.add(-2);
    } else if (current.id == 'lever') {
      _placed[-1] = 3;
      _locked.add(-1);
    }
    _animate();
  }

  void _animate() {
    if (!_ticker.isActive) _ticker.start();
  }

  V3 _posPoint(int i, {double lift = 0}) => (V3(i * _step, _pivot.y + 0.1 + lift, 0) - _pivot).rotZ(_angle) + _pivot;

  List<int> get _positions => [for (var i = -3; i <= 3; i++) if (i != 0) i];

  void _put(int kg, int pos) {
    if (_locked.contains(pos)) {
      say('Chỗ này có khối rồi. Bạn đặt chỗ khác nhé!');
      return;
    }
    setState(() => _placed[pos] = kg);
    ref.read(soundProvider).pop();
    _animate();
    _check();
  }

  void _drop(String id, Offset local) {
    final kg = int.parse(id.substring(1));
    final pos = _positions;
    final i = nearestSlot(scene, [for (final p in pos) _posPoint(p)], local, maxPx: 90);
    if (i == null) {
      say('Bạn thả khối lên tấm ván nhé!');
      return;
    }
    _put(kg, pos[i]);
  }

  void _tap(Offset local) {
    final pos = _placed.keys.toList();
    final i = nearestSlot(scene, [for (final p in pos) _posPoint(p, lift: 0.3)], local, maxPx: 70);
    if (i == null || _locked.contains(pos[i])) return;
    setState(() => _placed.remove(pos[i]));
    _animate();
  }

  void _check() {
    if (allDone || _checking) return;
    final t = seesawTorque(_placed);
    String? done;
    if (current.id == 'tilt' && t != 0) done = 'tilt';
    if ((current.id == 'balance' || current.id == 'lever') && seesawBalanced(_placed)) done = current.id;
    if (done == null) {
      if (current.id != 'tilt') {
        say(t > 0 ? 'Bên phải đang nặng hơn. Thử lại nhé!' : (t < 0 ? 'Bên trái vẫn nặng hơn. Thử lại nhé!' : ''),
            speak: t != 0);
      }
      return;
    }
    _checking = true;
    final id = done;
    // chờ bập bênh nghiêng xong rồi mới khen
    Future.delayed(const Duration(milliseconds: 1300), () {
      _checking = false;
      if (mounted) complete(id);
    });
  }

  List<Mesh> _meshes() {
    final out = <Mesh>[
      box(const V3(0, -0.1, 0), const V3(10, 0.2, 4), const Color(0xFF8BC34A)).layer(-2),
      cone(const V3(0, 0.65, 0), 0.75, 1.3, const Color(0xFFE53935), seg: 4),
      shadow(const V3(0, -0.0, 0), 1.1),
      box(_pivot + const V3(0, 0.08, 0), const V3(7.6, 0.16, 1.1), const Color(0xFFC8955C)).rotateZ(_angle, _pivot),
    ];
    for (final p in _positions) {
      out.add(box(_posPoint(p) + const V3(0, 0.0, 0.5), const V3(0.08, 0.04, 0.12), const Color(0xFF5D4037)));
    }
    for (final e in _placed.entries) {
      final s = _blockSize[e.value]!;
      final base = V3(e.key * _step, _pivot.y + 0.16 + s / 2, 0);
      out.add(box(base, V3(s, s, s), _blockColor[e.value]!).rotateZ(_angle, _pivot));
    }
    // bóng của tấm ván trên cỏ
    out.add(shadow(const V3(0, 0, 0), 3.8, sz: 0.2, opacity: 0.12));
    return out;
  }

  List<(V3, String)> _labels() => [
        for (final e in _placed.entries)
          ((V3(e.key * _step, _pivot.y + 0.4 + _blockSize[e.value]!, 0) - _pivot).rotZ(_angle) + _pivot,
              '${e.value} kg${_locked.contains(e.key) ? ' 🔒' : ''}'),
        for (final p in _positions)
          if (!_placed.containsKey(p)) (_posPoint(p, lift: -0.45) + const V3(0, 0, 0.7), '${p.abs()}'),
      ];

  @override
  Widget build(BuildContext context) {
    final t = seesawTorque(_placed);
    return LabShell(
      emoji: '⚖️',
      title: 'Đòn bẩy',
      lab: this,
      onDrop: _drop,
      scene: Scene3D(controller: scene, meshes: _meshes, labels: _labels, onTap: _tap),
      tray: [
        for (final kg in _weights)
          PartChip(
            id: 'w$kg',
            emoji: kg == 1 ? '🟦' : (kg == 2 ? '🟧' : '🟥'),
            label: '$kg kg',
            onTap: () {
              // chạm: đặt vào chỗ trống xa nhất bên phải
              final free = [3, 2, 1].where((p) => !_placed.containsKey(p));
              if (free.isNotEmpty) _put(kg, free.first);
            },
          ),
      ],
      actions: [
        Text(
          t == 0 ? '⚖️ Cân bằng' : (t > 0 ? '⬇️ Phải nặng hơn' : '⬇️ Trái nặng hơn'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        LabButton('🔄 Làm lại', () {
          setState(onMissionStart);
          say(allDone ? 'Bạn thử tự do nhé!' : current.say);
        }, color: const Color(0xFF5C6BC0)),
      ],
    );
  }
}
