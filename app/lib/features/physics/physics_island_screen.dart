import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/owl_view.dart';
import '../../widgets/sky_background.dart';
import 'lab_circuit.dart';
import 'lab_common.dart';
import 'lab_float.dart';
import 'lab_lever.dart';
import 'lab_ramp.dart';
import 'lab_shadow.dart';
import 'phet_sims.dart';

class LabInfo {
  final String id, emoji, title;
  final List<LabMission> missions;
  final List<Color> colors;
  const LabInfo(this.id, this.emoji, this.title, this.missions, this.colors);
}

const physicsLabs = [
  LabInfo('circuit', '⚡', 'Mạch điện', circuitMissions, [Color(0xFFFFB300), Color(0xFFFF7043)]),
  LabInfo('lever', '⚖️', 'Đòn bẩy', leverMissions, [Color(0xFF66BB6A), Color(0xFF26A69A)]),
  LabInfo('float', '🛁', 'Nổi hay chìm', floatMissions, [Color(0xFF29B6F6), Color(0xFF5C6BC0)]),
  LabInfo('ramp', '🚗', 'Dốc & ma sát', rampMissions, [Color(0xFFEC407A), Color(0xFFAB47BC)]),
  LabInfo('shadow', '☀️', 'Mặt trời & bóng', shadowMissions, [Color(0xFFFFCA28), Color(0xFF8D6E63)]),
];

Widget physicsLabScreen(String id) => switch (id) {
      'lever' => const LeverLab(),
      'float' => const FloatLab(),
      'ramp' => const RampLab(),
      'shadow' => const ShadowLab(),
      _ => const CircuitLab(),
    };

/// ⚛️ Đảo Vật lý – STEM: các phòng thí nghiệm 3D tự lắp ráp.
class PhysicsIslandScreen extends ConsumerStatefulWidget {
  const PhysicsIslandScreen({super.key});

  @override
  ConsumerState<PhysicsIslandScreen> createState() => _PhysicsIslandScreenState();
}

class _PhysicsIslandScreenState extends ConsumerState<PhysicsIslandScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
        (_) => ref.read(ttsProvider).say('Chào mừng em đến phòng thí nghiệm! Em chọn một thí nghiệm để tự lắp ráp nhé.'));
  }

  @override
  Widget build(BuildContext context) {
    final compact = isCompact(context);
    final child = ref.watch(activeChildProvider);
    return Scaffold(
      body: SkyBackground(
        theme: SkyTheme.space,
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.all(compact ? 10 : 18),
            child: Column(children: [
              Row(children: [
                OutlinedButton(
                  onPressed: () => context.go('/home'),
                  style: OutlinedButton.styleFrom(backgroundColor: Colors.white),
                  child: const Text('← Về nhà'),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text('⚛️ Vật lý – STEM', style: titleStyle(compact ? 30 : 38, Colors.white)),
                  ),
                ),
                if (child != null) StarBadge(stars: child.stars),
              ]),
              const SizedBox(height: 10),
              Expanded(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SizedBox(
                    width: compact ? 170 : 220,
                    child: Column(children: [
                      Bobbing(child: OwlView(mood: 'celebrating', size: compact ? 110 : 150)),
                      const Spacer(),
                      PressBounce(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(minimumSize: const Size(double.infinity, 64)),
                          onPressed: () => context.push('/ask', extra: 'physics'),
                          child: const Text('🎤 Hỏi Einstein'),
                        ),
                      ),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: CustomScrollView(slivers: [
                      _header('🧩 Tự lắp ráp 3D'),
                      SliverGrid.count(
                        crossAxisCount: 3,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: compact ? 1.25 : 1.3,
                        children: [
                          for (final lab in physicsLabs)
                            _LabCard(
                              lab: lab,
                              done: labDoneCount(ref, lab.id, lab.missions),
                              onOpen: () async {
                                await context.push('/physics/lab', extra: lab.id);
                                if (mounted) setState(() {}); // cập nhật số sao
                              },
                            ),
                        ],
                      ),
                      // 🔬 Mô phỏng PhET (tiếng Việt) chạy ngay trên máy, không cần mạng
                      ...switch (ref.watch(phetAvailableProvider).valueOrNull ?? const <PhetSim>[]) {
                        final sims when sims.isNotEmpty => [
                            _header('🔬 Phòng thí nghiệm PhET'),
                            SliverGrid.count(
                              crossAxisCount: 4,
                              mainAxisSpacing: 10,
                              crossAxisSpacing: 10,
                              childAspectRatio: 1.15,
                              children: [
                                for (final s in sims)
                                  _PhetCard(sim: s, onOpen: () => context.push('/physics/phet', extra: s.id)),
                              ],
                            ),
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                child: Text(phetCredit,
                                    textAlign: TextAlign.center, style: bodyStyle(12, Colors.white54, FontWeight.w600)),
                              ),
                            ),
                          ],
                        _ => const <Widget>[],
                      },
                    ]),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

Widget _header(String text) => SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 10, 4, 10),
        child: Text(text, style: titleStyle(24, Colors.white)),
      ),
    );

/// Thẻ mô phỏng PhET: kính mờ trên nền vũ trụ.
class _PhetCard extends StatelessWidget {
  const _PhetCard({required this.sim, required this.onOpen});
  final PhetSim sim;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return PressBounce(
      child: GestureDetector(
        onTap: onOpen,
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Colors.white.withValues(alpha: 0.22), Colors.white.withValues(alpha: 0.08)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0xFF80D8FF).withValues(alpha: 0.6), width: 2),
          ),
          padding: const EdgeInsets.all(8),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(sim.emoji, style: const TextStyle(fontSize: 40)),
            const SizedBox(height: 4),
            FittedBox(child: Text(sim.title, style: titleStyle(19, Colors.white))),
          ]),
        ),
      ),
    );
  }
}

class _LabCard extends StatelessWidget {
  const _LabCard({required this.lab, required this.done, required this.onOpen});
  final LabInfo lab;
  final int done;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final total = lab.missions.length;
    return PressBounce(
      child: GestureDetector(
        onTap: onOpen,
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: lab.colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(26),
            boxShadow: [BoxShadow(color: lab.colors.last.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 6))],
          ),
          padding: const EdgeInsets.all(10),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(lab.emoji, style: const TextStyle(fontSize: 52)),
            FittedBox(child: Text(lab.title, style: titleStyle(24, Colors.white))),
            const SizedBox(height: 4),
            Text(done == total ? '🏆' : '${'⭐' * done}${'☆' * (total - done)}',
                style: const TextStyle(fontSize: 20, color: Colors.white)),
          ]),
        ),
      ),
    );
  }
}
