import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../theme/app_theme.dart';
import 'engine3d.dart';
import 'lab_common.dart';
import 'physics_logic.dart';

const rampMissions = [
  LabMission('build', 'Lắp dốc và xe', 'Kéo tấm dốc vào giá, rồi đặt xe lên đỉnh dốc nhé!', 'Bạn lắp xong dốc nghiêng rồi!'),
  LabMission('far', 'Xe chạy xa hơn 5 m', 'Chỉnh độ dốc và mặt đường để xe chạy thật xa, hơn 5 mét nhé!',
      'Dốc càng cao, mặt càng trơn thì xe chạy càng xa.'),
  LabMission('near', 'Xe dừng trước 1 m', 'Giờ cho xe lăn xuống nhưng dừng lại trước 1 mét trên sàn nhé!',
      'Mặt nhám như thảm tạo lực ma sát lớn, làm xe chậm lại và dừng sớm.'),
];

/// 🛝 Hoạt cảnh dốc nghiêng & ma sát: lắp dốc, đặt xe, chọn mặt đường + độ dốc, thả xe.
class RampLab extends ConsumerStatefulWidget {
  const RampLab({super.key});

  @override
  ConsumerState<RampLab> createState() => _RampLabState();
}

class _RampLabState extends ConsumerState<RampLab> with SingleTickerProviderStateMixin, LabProgress {
  @override
  String get labId => 'ramp';
  @override
  List<LabMission> get missions => rampMissions;

  bool _hasRamp = false, _hasCar = false;
  Surface _surface = surfaces[1];
  double _deg = 25;
  late final Ticker _ticker;
  RampRun? _run;
  double _t = 0;
  bool _running = false;

  double get _th => _deg * math.pi / 180;
  V3 get _top => V3(-rampLength * math.cos(_th), rampLength * math.sin(_th), 0);

  @override
  void initState() {
    super.initState();
    scene.camera
      ..target = const V3(1.5, 0.8, 0)
      ..dist = 12
      ..yaw = -0.25;
    _ticker = createTicker((d) {
      _t = d.inMilliseconds / 1000 * 1.2;
      final r = _run;
      if (r == null || _t >= r.totalTime + 0.2) {
        _ticker.stop();
        _finish();
      }
      scene.repaint();
    });
    startLab('Đây là cầu trượt cho xe.');
  }

  @override
  void dispose() {
    _ticker.dispose();
    stopLab();
    super.dispose();
  }

  void _drop(String id, Offset local) => _use(id);

  void _use(String id) {
    if (id == 'car' && !_hasRamp) {
      say('Lắp tấm dốc trước rồi mới đặt xe nhé!');
      return;
    }
    ref.read(soundProvider).pop();
    final s = surfaces.where((x) => x.id == id);
    setState(() {
      if (id == 'ramp') _hasRamp = true;
      if (id == 'car') _hasCar = true;
      if (s.isNotEmpty) _surface = s.first;
      _run = null;
    });
    scene.repaint();
    if (s.isNotEmpty) say('Mặt ${_surface.name.toLowerCase()}.');
    if (!allDone && current.id == 'build' && _hasRamp && _hasCar) complete('build');
  }

  void _go() {
    if (!_hasRamp || !_hasCar) {
      say('Bạn lắp dốc và đặt xe lên đã nhé!');
      return;
    }
    setState(() {
      _run = simulateRamp(_deg, _surface.mu);
      _running = true;
      _t = 0;
    });
    if (_run!.moves) {
      _ticker.stop();
      _ticker.start();
    } else {
      _finish();
    }
  }

  void _finish() {
    final r = _run;
    if (r == null) return;
    setState(() => _running = false);
    if (!r.moves) {
      say('Xe không chạy! Dốc thoải quá mà mặt đường lại nhám.');
      return;
    }
    final d = math.min(r.floorDist, floorLength);
    final txt = r.offTheEnd ? 'Xe chạy ra khỏi sàn luôn!' : 'Xe chạy được ${d.toStringAsFixed(1).replaceAll('.', ',')} mét.';
    say(txt);
    if (allDone) return;
    if (current.id == 'far' && d > 5) complete('far');
    if (current.id == 'near' && d < 1) complete('near');
  }

  // ------------------------------------------------------------------ vẽ
  List<Mesh> _meshes() {
    final out = <Mesh>[
      box(const V3(3.5, -0.1, 0), const V3(15, 0.2, 3.6), const Color(0xFFE0E0E0)).layer(-2),
      box(const V3(4.5, 0.005, 0), const V3(9, 0.01, 1.8), Color(_surface.color)).layer(-1),
    ];
    for (var m = 1; m <= 9; m++) {
      out.add(box(V3(m.toDouble(), 0.02, 1.0), const V3(0.05, 0.02, 0.35), const Color(0xFF455A64)).layer(-1));
    }
    final top = _top;
    // giá đỡ đỉnh dốc
    out.add(box(V3(top.x - 0.1, top.y / 2, 0), V3(0.3, top.y, 1.6), const Color(0xFF78909C)));
    if (!_hasRamp) {
      out.add(rod(top, V3.zero, 0.05, const Color(0x99FFC107)));
    } else {
      final mid = top * 0.5;
      out.add(box(mid + const V3(0, 0.05, 0), const V3(rampLength, 0.1, 1.8), Color(_surface.color))
          .rotateZ(-_th, mid + const V3(0, 0.05, 0)));
      out.add(shadow(V3(top.x / 2, 0, 0), rampLength / 2, sz: 0.4, opacity: 0.1));
    }
    if (_hasCar) out.add(_car());
    return out;
  }

  Mesh _car() {
    final r = _run;
    var onRamp = true;
    var s = 0.0;
    if (r != null && r.moves) {
      final p = rampPosition(r, _deg, _surface.mu, _t);
      onRamp = p.onRamp;
      s = p.s;
    }
    final V3 c;
    final double tilt;
    if (onRamp) {
      final dir = V3(math.cos(_th), -math.sin(_th), 0);
      final normal = V3(math.sin(_th), math.cos(_th), 0);
      c = _top + dir * (s + 0.55) + normal * 0.36;
      tilt = -_th;
    } else {
      c = V3(math.min(s, floorLength) + 0.55, 0.36, 0);
      tilt = 0;
    }
    final spin = s / 0.17;
    final wheels = <Mesh>[
      for (final w in const [V3(-0.32, -0.18, 0.34), V3(0.32, -0.18, 0.34), V3(-0.32, -0.18, -0.34), V3(0.32, -0.18, -0.34)])
        cylinder(c + w, 0.17, 0.1, const Color(0xFF212121), seg: 10).rotateX(math.pi / 2, c + w).rotateZ(-spin, c + w),
    ];
    var m = box(c, const V3(1.0, 0.3, 0.6), const Color(0xFFE53935)) +
        box(c + const V3(-0.08, 0.26, 0), const V3(0.5, 0.24, 0.52), const Color(0xFF90CAF9));
    for (final w in wheels) {
      m = m + w;
    }
    return m.rotateZ(tilt, c) + shadow(V3(c.x, onRamp ? c.y - 0.5 : 0, 0), 0.5, sz: 0.6, opacity: 0.12);
  }

  List<(V3, String)> _labels() => [
        for (var m = 1; m <= 9; m += 2) (V3(m.toDouble(), 0.05, 1.4), '$m m'),
        if (!_hasRamp) (_top * 0.5 + const V3(0, 0.5, 0), '+ 📐'),
        if (_hasRamp && !_hasCar) (_top + const V3(0.6, 0.7, 0), '+ 🚗'),
        if (_run != null && _run!.moves && !_running)
          (V3(math.min(_run!.floorDist, floorLength) + 0.55, 1.0, 0),
              '${math.min(_run!.floorDist, floorLength).toStringAsFixed(1).replaceAll('.', ',')} m'),
      ];

  @override
  Widget build(BuildContext context) {
    return LabShell(
      emoji: '🚗',
      title: 'Dốc & ma sát',
      lab: this,
      onDrop: _drop,
      scene: Scene3D(controller: scene, meshes: _meshes, labels: _labels),
      tray: [
        PartChip(id: 'ramp', emoji: '📐', label: 'Tấm dốc', selected: _hasRamp, onTap: () => _use('ramp')),
        PartChip(id: 'car', emoji: '🚗', label: 'Xe', selected: _hasCar, onTap: () => _use('car')),
        for (final s in surfaces)
          PartChip(id: s.id, emoji: s.emoji, label: s.name, selected: _surface.id == s.id, onTap: () => _use(s.id)),
      ],
      actions: [
        Text('📐 ${_deg.round()}°', textAlign: TextAlign.center, style: titleStyle(22)),
        Slider(
          value: _deg,
          min: 10,
          max: 45,
          divisions: 7,
          onChanged: _running
              ? null
              : (v) {
                  setState(() {
                    _deg = v;
                    _run = null;
                  });
                  scene.repaint();
                },
        ),
        LabButton('▶ Thả xe', _running ? null : _go),
      ],
    );
  }
}
