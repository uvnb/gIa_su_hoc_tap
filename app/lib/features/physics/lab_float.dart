import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import 'engine3d.dart';
import 'lab_common.dart';
import 'physics_logic.dart';

const floatMissions = [
  LabMission('predict3', 'Đoán đúng 3 lần', 'Kéo một vật vào bể nước rồi đoán: nổi hay chìm?',
      'Gỗ, táo, quả bóng nhẹ hơn nước nên nổi. Đá, sắt, đồng xu nặng hơn nước nên chìm.'),
  LabMission('all', 'Thả hết 7 vật', 'Bạn thả nốt các vật còn lại xem nhé!',
      'Nước đá cũng nổi vì nước đá nhẹ hơn nước. Vì vậy núi băng nổi trên biển!'),
];

class _Dropped {
  final FloatItem item;
  final double x, z;
  double y = 3.4, vy = 0;
  bool settled = false;
  _Dropped(this.item, this.x, this.z);
  double get targetY => item.floats ? _water + item.size * (0.5 - submergedFraction(item)) : item.size / 2 + 0.06;
}

const _water = 1.7; // mặt nước

/// 🛁 Hoạt cảnh nổi hay chìm: thả vật vào bể nước, đoán trước rồi xem.
class FloatLab extends ConsumerStatefulWidget {
  const FloatLab({super.key});

  @override
  ConsumerState<FloatLab> createState() => _FloatLabState();
}

class _FloatLabState extends ConsumerState<FloatLab> with SingleTickerProviderStateMixin, LabProgress {
  @override
  String get labId => 'float';
  @override
  List<LabMission> get missions => floatMissions;

  final List<_Dropped> _inTank = [];
  final Set<String> _tried = {};
  FloatItem? _pending; // vật đang chờ bé đoán
  int _correct = 0;
  late final Ticker _ticker;
  double _t = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((d) {
      _t = d.inMilliseconds / 1000;
      var moving = false;
      for (final o in _inTank) {
        if (o.settled) continue;
        moving = true;
        final inWater = o.y < _water;
        o.vy -= inWater ? 0.004 : 0.012;
        if (inWater) o.vy *= 0.9; // nước cản
        o.y += o.vy;
        if (o.item.floats && o.y < o.targetY) {
          o.y = o.targetY;
          o.settled = true;
        } else if (!o.item.floats && o.y <= o.targetY) {
          o.y = o.targetY;
          o.settled = true;
        }
      }
      if (!moving && !_inTank.any((o) => o.item.floats)) _ticker.stop();
      scene.repaint();
    });
    startLab('Đây là bể nước.');
  }

  @override
  void dispose() {
    _ticker.dispose();
    stopLab();
    super.dispose();
  }

  @override
  void onMissionStart() {
    if (current.id == 'predict3') {
      _inTank.clear();
      _tried.clear();
      _correct = 0;
    }
    _pending = null;
  }

  void _choose(String id) {
    final it = floatItems.firstWhere((f) => f.id == id);
    if (_inTank.any((o) => o.item.id == id)) {
      say('${it.name} đã ở trong bể rồi. Chọn vật khác nhé!');
      return;
    }
    ref.read(soundProvider).pop();
    setState(() => _pending = it);
    say('${it.name} sẽ nổi hay chìm?');
  }

  void _guess(bool floats) {
    final it = _pending;
    if (it == null) return;
    final n = _inTank.length;
    final x = -1.5 + (n % 4) * 1.0;
    final z = n < 4 ? -0.35 : 0.4;
    setState(() {
      _pending = null;
      _inTank.add(_Dropped(it, x, z));
      _tried.add(it.id);
    });
    if (!_ticker.isActive) _ticker.start();
    final right = floats == it.floats;
    if (right) _correct++;
    Future.delayed(const Duration(milliseconds: 1400), () {
      if (!mounted) return;
      right ? ref.read(soundProvider).ting() : ref.read(soundProvider).oops();
      say(right
          ? 'Đúng rồi! ${it.name} ${it.floats ? 'nổi' : 'chìm'}.'
          : 'Ồ, ${it.name} lại ${it.floats ? 'nổi' : 'chìm'}!');
      if (!allDone && current.id == 'predict3' && _correct >= 3) {
        Future.delayed(const Duration(milliseconds: 1500), () {
          if (mounted) complete('predict3');
        });
      } else if (!allDone && current.id == 'all' && _tried.length >= floatItems.length) {
        Future.delayed(const Duration(milliseconds: 1500), () {
          if (mounted) complete('all');
        });
      }
    });
  }

  List<Mesh> _meshes() {
    final out = <Mesh>[
      box(const V3(0, -0.15, 0), const V3(7, 0.3, 4.4), const Color(0xFFBCAAA4)).layer(-2),
      shadow(const V3(0, -0.29, 0), 2.6, sz: 0.6, opacity: 0.14).layer(-3), // bóng của bàn: dưới bàn
      box(const V3(0, 0.03, 0), const V3(4.3, 0.06, 2.5), const Color(0xFF90A4AE)).layer(-1), // đáy bể
    ];
    for (final o in _inTank) {
      final bob = o.settled && o.item.floats ? math.sin(_t * 2 + o.x) * 0.03 : 0.0;
      out.add(_itemMesh(o.item, V3(o.x, o.y + bob, o.z)));
    }
    // nước + thành kính (trong suốt, vẽ sau cùng theo độ sâu)
    out.add(box(const V3(0, _water / 2 + 0.06, 0), const V3(4.2, _water, 2.4), const Color(0xFF4FC3F7), opacity: 0.32));
    out.add(box(const V3(0, 1.35, 0), const V3(4.3, 2.6, 2.5), const Color(0xFFE3F2FD), opacity: 0.16).layer(1));
    return out;
  }

  Mesh _itemMesh(FloatItem it, V3 c) {
    final col = Color(it.color);
    switch (it.id) {
      case 'wood':
        return cylinder(c, it.size * 0.45, it.size * 1.6, col, capColor: const Color(0xFFD7B48A)).rotateZ(math.pi / 2, c);
      case 'coin':
        return cylinder(c, it.size, 0.07, col, seg: 16);
      case 'nail':
        return rod(c + const V3(-0.35, 0, 0), c + const V3(0.35, 0, 0), 0.07, col) +
            cylinder(c + const V3(-0.37, 0, 0), 0.12, 0.05, col).rotateZ(math.pi / 2, c + const V3(-0.37, 0, 0));
      case 'ice':
        return box(c, V3(it.size, it.size, it.size), col, opacity: 0.85);
      case 'apple':
        return sphere(c, it.size * 0.55, col) + rod(c + V3(0, it.size * 0.5, 0), c + V3(0.05, it.size * 0.8, 0), 0.04, const Color(0xFF6D4C41));
      default:
        return sphere(c, it.size * 0.55, col);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pending = _pending;
    return LabShell(
      emoji: '🛁',
      title: 'Nổi hay chìm',
      lab: this,
      onDrop: (id, _) => _choose(id),
      scene: Scene3D(controller: scene, meshes: _meshes),
      tray: [
        for (final f in floatItems)
          PartChip(
            id: f.id,
            emoji: f.emoji,
            label: f.name,
            selected: pending?.id == f.id,
            enabled: !_inTank.any((o) => o.item.id == f.id),
            onTap: () => _choose(f.id),
          ),
      ],
      actions: [
        if (pending != null)
          Row(children: [
            Expanded(child: LabButton('🎈 Nổi', () => _guess(true), color: const Color(0xFF29B6F6))),
            const SizedBox(width: 8),
            Expanded(child: LabButton('⚓ Chìm', () => _guess(false), color: const Color(0xFF5D4037))),
          ])
        else
          LabButton('🔄 Đổ nước', () {
            setState(() {
              _inTank.clear();
              if (!allDone && current.id == 'predict3') _correct = 0;
            });
            scene.repaint();
          }, color: const Color(0xFF5C6BC0)),
      ],
    );
  }
}
