import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import 'engine3d.dart';
import 'lab_common.dart';
import 'physics_logic.dart';

const circuitMissions = [
  LabMission('light', 'Làm đèn sáng', 'Lắp pin, bóng đèn, công tắc vào bảng rồi bật công tắc nhé!',
      'Đèn sáng vì mạch điện kín: điện chạy từ pin, qua dây, qua bóng đèn rồi về pin.'),
  LabMission('switch', 'Tắt đèn', 'Bạn chạm vào công tắc để tắt đèn nhé!',
      'Công tắc mở làm mạch hở, điện không chạy được nên đèn tắt.'),
  LabMission('conduct', 'Vật nào dẫn điện?', 'Thay dây đồng bằng chìa khóa, cục tẩy, bút chì. Vật nào làm đèn sáng?',
      'Kim loại như chìa khóa, dây đồng cho điện đi qua, gọi là vật dẫn điện. Cao su, gỗ thì không, gọi là vật cách điện.'),
];

/// ⚡ Hoạt cảnh mạch điện: lắp pin – bóng đèn – công tắc – vật nối lên bảng mạch 3D.
class CircuitLab extends ConsumerStatefulWidget {
  const CircuitLab({super.key});

  @override
  ConsumerState<CircuitLab> createState() => _CircuitLabState();
}

class _CircuitLabState extends ConsumerState<CircuitLab> with SingleTickerProviderStateMixin, LabProgress {
  @override
  String get labId => 'circuit';
  @override
  List<LabMission> get missions => circuitMissions;

  static const _slotPos = {
    'power': V3(-2, 0.1, -1.3),
    'lamp': V3(2, 0.1, -1.3),
    'switch': V3(2, 0.1, 1.3),
    'gap': V3(-2, 0.1, 1.3),
  };
  static const _slotName = {'power': 'pin', 'lamp': 'bóng đèn', 'switch': 'công tắc', 'gap': 'chỗ nối'};

  final Map<String, CircuitPart> _slots = {};
  bool _switchOn = false;
  final Set<CircuitPart> _tested = {};
  late final Ticker _ticker;
  double _t = 0;

  bool get _lit => circuitClosed(_slots, switchOn: _switchOn);

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((d) {
      _t = d.inMilliseconds / 1000;
      scene.repaint();
    });
    scene.camera
      ..dist = 7.6
      ..pitch = 0.6;
    startLab('Đây là phòng thí nghiệm điện.');
  }

  @override
  void dispose() {
    _ticker.dispose();
    stopLab();
    super.dispose();
  }

  @override
  void onMissionStart() {
    if (current.id == 'light') {
      _slots
        ..clear()
        ..['gap'] = CircuitPart.copper;
      _switchOn = false;
    }
    if (current.id == 'conduct') _tested.clear();
    _sync();
  }

  void _sync() {
    if (_lit && !_ticker.isActive) _ticker.start();
    if (!_lit && _ticker.isActive) _ticker.stop();
    scene.repaint();
  }

  void _place(CircuitPart part) {
    final info = circuitInfo(part);
    final wasLit = _lit;
    setState(() => _slots[info.slot] = part);
    ref.read(soundProvider).pop();
    _sync();
    _check(placed: part, wasLit: wasLit);
  }

  void _drop(String id, Offset local) {
    final part = CircuitPart.values.firstWhere((p) => p.name == id);
    final info = circuitInfo(part);
    final keys = _slotPos.keys.toList();
    final i = nearestSlot(scene, _slotPos.values.toList(), local);
    if (i != null && keys[i] != info.slot) {
      ref.read(soundProvider).oops();
      say('Chỗ này để lắp ${_slotName[keys[i]]}. ${info.name} lắp ở chỗ ${_slotName[info.slot]} nhé!');
      return;
    }
    _place(part);
  }

  void _toggle() {
    if (_slots['switch'] == null) {
      say('Bạn lắp công tắc trước đã nhé!');
      return;
    }
    final wasLit = _lit;
    setState(() => _switchOn = !_switchOn);
    ref.read(soundProvider).pop();
    _sync();
    _check(wasLit: wasLit);
  }

  void _check({CircuitPart? placed, required bool wasLit}) {
    final lit = _lit;
    final readyExceptGap = _slots['power'] == CircuitPart.battery &&
        _slots['lamp'] == CircuitPart.bulb &&
        _slots['switch'] == CircuitPart.switcher &&
        _switchOn;
    if (!allDone && current.id == 'light' && lit) {
      complete('light');
      return;
    }
    if (!allDone && current.id == 'switch' && wasLit && !lit && placed == null) {
      complete('switch');
      return;
    }
    if (placed != null && circuitInfo(placed).slot == 'gap' && readyExceptGap) {
      _tested.add(placed);
      final info = circuitInfo(placed);
      say(lit ? '${info.name}: đèn sáng! Điện đi qua được.' : '${info.name}: đèn tắt. Điện không đi qua được.');
      if (!allDone &&
          current.id == 'conduct' &&
          _tested.contains(CircuitPart.key) &&
          (_tested.contains(CircuitPart.eraser) || _tested.contains(CircuitPart.pencil))) {
        Future.delayed(const Duration(milliseconds: 1600), () {
          if (mounted) complete('conduct');
        });
      }
      return;
    }
    if (lit && !wasLit) say('Đèn sáng rồi! 💡');
  }

  // ------------------------------------------------------------------ vẽ cảnh
  List<Mesh> _meshes() {
    final out = <Mesh>[
      box(const V3(0, -0.15, 0), const V3(6.2, 0.3, 4.2), const Color(0xFFCFA46A)).layer(-2),
      shadow(const V3(0, -0.3, 0), 3.4, sz: 0.7, opacity: 0.12).layer(-3), // bóng của bảng: dưới bảng
    ];
    // dây điện quanh mạch (màu đỏ / đen)
    const y = 0.12;
    out.add(rod(const V3(-1.4, y, -1.3), const V3(1.4, y, -1.3), 0.07, const Color(0xFFD32F2F)));
    out.add(rod(const V3(2, y, -0.8), const V3(2, y, 0.8), 0.07, const Color(0xFFD32F2F)));
    out.add(rod(const V3(1.4, y, 1.3), const V3(-1.3, y, 1.3), 0.07, const Color(0xFF263238)));
    out.add(rod(const V3(-2, y, 0.8), const V3(-2, y, -0.8), 0.07, const Color(0xFF263238)));
    for (final e in _slotPos.entries) {
      final part = _slots[e.key];
      final c = e.value;
      if (part == null) {
        out.add(cylinder(c, 0.5, 0.04, const Color(0xFFFFD54F), opacity: 0.55, seg: 18).layer(-1));
        continue;
      }
      out.add(_partMesh(part, c));
    }
    if (_lit) {
      // hạt điện chạy quanh mạch
      const corners = [V3(-2, 0.22, -1.3), V3(2, 0.22, -1.3), V3(2, 0.22, 1.3), V3(-2, 0.22, 1.3)];
      for (var k = 0; k < 10; k++) {
        final u = ((_t * 0.5 + k / 10) % 1.0) * 4;
        final i = u.floor() % 4;
        final p = corners[i] + (corners[(i + 1) % 4] - corners[i]) * (u - u.floor());
        out.add(sphere(p, 0.09, const Color(0xFFFFEB3B), lat: 4, lon: 6, glow: 0.4));
      }
    }
    return out;
  }

  Mesh _partMesh(CircuitPart part, V3 c) {
    switch (part) {
      case CircuitPart.battery:
        return cylinder(c + const V3(0, 0.3, 0), 0.3, 1.0, const Color(0xFF1E3A8A)).rotateZ(math.pi / 2, c + const V3(0, 0.3, 0)) +
            cylinder(c + const V3(0.58, 0.3, 0), 0.12, 0.16, const Color(0xFFC0A060)).rotateZ(math.pi / 2, c + const V3(0.58, 0.3, 0)) +
            box(c + const V3(-0.1, 0.62, 0), const V3(0.3, 0.02, 0.08), const Color(0xFFFFFFFF)) +
            shadow(c, 0.55, sz: 0.6);
      case CircuitPart.bulb:
        return cylinder(c + const V3(0, 0.18, 0), 0.22, 0.36, const Color(0xFF9E9E9E)) +
            sphere(c + const V3(0, 0.72, 0), 0.4, _lit ? const Color(0xFFFFF176) : const Color(0xFFDDE8F0),
                glow: _lit ? 1 : 0, opacity: _lit ? 1 : 0.85) +
            shadow(c, 0.45);
      case CircuitPart.switcher:
        final end = c + V3(0.42, _switchOn ? 0.2 : 0.62, 0);
        return box(c + const V3(0, 0.08, 0), const V3(1.0, 0.16, 0.55), const Color(0xFF37474F)) +
            rod(c + const V3(-0.35, 0.2, 0), end, 0.1, _switchOn ? const Color(0xFF43A047) : const Color(0xFFE53935)) +
            sphere(end, 0.11, const Color(0xFFFFFFFF), lat: 4, lon: 8);
      case CircuitPart.copper:
        return rod(c + const V3(0, 0.15, -0.55), c + const V3(0, 0.15, 0.55), 0.09, const Color(0xFFE67E22));
      case CircuitPart.key:
        return box(c + const V3(0, 0.12, 0.1), const V3(0.16, 0.08, 0.9), const Color(0xFF9EA7B3)) +
            cylinder(c + const V3(0, 0.12, -0.45), 0.22, 0.08, const Color(0xFF9EA7B3), seg: 12) +
            shadow(c, 0.4, sz: 1.3);
      case CircuitPart.eraser:
        return box(c + const V3(0, 0.15, 0), const V3(0.45, 0.3, 0.8), const Color(0xFFF48FB1)) + shadow(c, 0.45, sz: 1.2);
      case CircuitPart.pencil:
        return box(c + const V3(0, 0.12, 0), const V3(0.16, 0.16, 1.0), const Color(0xFFFFC107)) +
            cone(c + const V3(0, 0.12, 0.62), 0.09, 0.25, const Color(0xFF8D6E63)).rotateX(math.pi / 2, c + const V3(0, 0.12, 0.62));
    }
  }

  List<(V3, String)> _labels() => [
        for (final e in _slotPos.entries)
          if (_slots[e.key] == null) (e.value + const V3(0, 0.45, 0), '+ ${_emoji(e.key)}'),
      ];

  String _emoji(String slot) => switch (slot) { 'power' => '🔋', 'lamp' => '💡', 'switch' => '🔘', _ => '🔗' };

  @override
  Widget build(BuildContext context) {
    return LabShell(
      emoji: '⚡',
      title: 'Mạch điện',
      lab: this,
      onDrop: _drop,
      scene: Scene3D(
        controller: scene,
        meshes: _meshes,
        labels: _labels,
        onTap: (local) {
          final i = nearestSlot(scene, [_slotPos['switch']!], local, maxPx: 90);
          if (i != null) _toggle();
        },
      ),
      tray: [
        for (final p in circuitParts)
          PartChip(
            id: p.id.name,
            emoji: p.emoji,
            label: p.name,
            selected: _slots[p.slot] == p.id,
            onTap: () => _place(p.id),
          ),
      ],
      actions: [
        LabButton(_switchOn ? '🔘 Tắt' : '🔘 Bật', _toggle,
            color: _switchOn ? const Color(0xFFE53935) : const Color(0xFF43A047)),
      ],
    );
  }
}
