import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/owl_view.dart';
import '../../widgets/sky_background.dart';
import '../tutor/widgets/celebration_overlay.dart';
import 'engine3d.dart';

/// Một nhiệm vụ trong hoạt cảnh: [short] hiện trên màn hình (ít chữ), [say] Einstein đọc khi bắt đầu,
/// [explain] Einstein giải thích kiến thức khi bé làm được.
class LabMission {
  final String id, short, say, explain;
  const LabMission(this.id, this.short, this.say, this.explain);
}

String _missionKey(String? childId, String lab, String mission) => 'phy|${childId ?? ''}|$lab|$mission';

/// Số nhiệm vụ đã xong của một hoạt cảnh (cho màn hình đảo).
int labDoneCount(WidgetRef ref, String lab, List<LabMission> missions) {
  final store = ref.read(localStoreProvider);
  final child = ref.read(activeChildProvider)?.id;
  return missions.where((m) => store.metaString(_missionKey(child, lab, m.id)) != null).length;
}

/// Phần dùng chung của các hoạt cảnh: thời gian học, nhiệm vụ, thưởng sao, Einstein nói.
mixin LabProgress<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  String get labId;
  List<LabMission> get missions;

  late final StudyTimer _timer;
  final scene = SceneController();
  final sceneKey = GlobalKey(); // vùng cảnh – đổi toạ độ khi thả linh kiện
  int mission = 0;
  int celebrate = 0;
  String owlText = '';

  LabMission get current => missions[mission.clamp(0, missions.length - 1)];
  bool get allDone => mission >= missions.length;

  bool isDone(String id) => ref
          .read(localStoreProvider)
          .metaString(_missionKey(ref.read(activeChildProvider)?.id, labId, id)) !=
      null;

  void startLab(String intro) {
    _timer = ref.read(studyTimerProvider.notifier);
    _timer.enter();
    // bắt đầu từ nhiệm vụ đầu tiên chưa làm
    final first = missions.indexWhere((m) => !isDone(m.id));
    mission = first < 0 ? 0 : first;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      onMissionStart();
      say('$intro ${current.say}');
    });
  }

  void stopLab() {
    _timer.leave();
    scene.dispose();
  }

  /// Gọi khi một nhiệm vụ bắt đầu (đặt lại cảnh cho nhiệm vụ đó).
  void onMissionStart() {}

  int _sayGen = 0;

  /// Einstein nói: chuẩn bị tiếng xong mới hiện chữ → chữ và tiếng ra cùng lúc. Câu mới thay câu cũ.
  void say(String text, {bool speak = true}) {
    final g = ++_sayGen;
    if (!speak) {
      setState(() => owlText = text);
      return;
    }
    final tts = ref.read(ttsProvider);
    tts.prepare(text).then((_) {
      if (!mounted || g != _sayGen) return;
      setState(() => owlText = text);
      tts.say(text);
    });
  }

  /// Bé hoàn thành nhiệm vụ [id] → +1 ⭐ (lần đầu), Einstein giải thích, sang nhiệm vụ sau.
  Future<void> complete(String id) async {
    if (allDone || current.id != id) return;
    final m = current;
    ref.read(soundProvider).ting();
    final key = _missionKey(ref.read(activeChildProvider)?.id, labId, id);
    final store = ref.read(localStoreProvider);
    if (store.metaString(key) == null) {
      await store.setMeta(key, '1');
      await ref.read(profilesProvider.notifier).addStars(1);
    }
    if (!mounted) return;
    setState(() {
      celebrate++;
      mission++;
    });
    if (allDone) {
      say('${m.explain} Bạn hoàn thành hết rồi, giỏi quá!');
    } else {
      onMissionStart();
      say('${m.explain} Tiếp nhé: ${current.say}');
    }
  }

  void restart() {
    setState(() => mission = 0);
    onMissionStart();
    say(current.say);
  }
}

/// Khung màn hình hoạt cảnh: [scene] 3D bên trái (nhận linh kiện kéo vào), khay linh kiện + nút bên phải.
class LabShell extends ConsumerWidget {
  const LabShell({
    super.key,
    required this.emoji,
    required this.title,
    required this.lab,
    required this.scene,
    required this.tray,
    this.actions = const [],
    this.onDrop,
  });
  final String emoji, title;
  final LabProgress lab;
  final Widget scene;
  final List<Widget> tray;
  final List<Widget> actions;

  /// Linh kiện thả xuống cảnh: (mã linh kiện, toạ độ trong vùng cảnh).
  final void Function(String part, Offset local)? onDrop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final compact = isCompact(context);
    final child = ref.watch(activeChildProvider);
    return Scaffold(
      body: SkyBackground(
        theme: SkyTheme.space,
        child: SafeArea(
          child: Stack(children: [
            Padding(
              padding: EdgeInsets.all(compact ? 8 : 14),
              child: Column(children: [
                Row(children: [
                  OutlinedButton(
                    onPressed: () => context.canPop() ? context.pop() : context.go('/physics'),
                    style: OutlinedButton.styleFrom(backgroundColor: Colors.white),
                    child: const Text('← Về'),
                  ),
                  const SizedBox(width: 10),
                  Text('$emoji $title', style: titleStyle(compact ? 24 : 30, Colors.white)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: lab.allDone ? AppColors.success : AppColors.sun,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            lab.allDone
                                ? '🏆 Xong hết!'
                                : '🎯 ${lab.mission + 1}/${lab.missions.length}: ${lab.current.short}',
                            style: bodyStyle(compact ? 17 : 20, AppColors.ink, FontWeight.w800),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (child != null) StarBadge(stars: child.stars),
                ]),
                const SizedBox(height: 8),
                Expanded(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(28),
                        child: Container(
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0xFFEAF4FF), Color(0xFFFFF7E8)],
                            ),
                          ),
                          child: Stack(children: [
                            Positioned.fill(
                              child: DragTarget<String>(
                                onAcceptWithDetails: (d) {
                                  final box = lab.sceneKey.currentContext?.findRenderObject() as RenderBox?;
                                  if (box == null) return;
                                  onDrop?.call(d.data, box.globalToLocal(d.offset));
                                },
                                builder: (context, cand, _) => Container(
                                  key: lab.sceneKey,
                                  decoration: cand.isNotEmpty
                                      ? BoxDecoration(
                                          border: Border.all(color: AppColors.sun, width: 4),
                                          borderRadius: BorderRadius.circular(28))
                                      : null,
                                  child: scene,
                                ),
                              ),
                            ),
                            const Positioned(
                              left: 12,
                              bottom: 10,
                              child: Text('👆↔️ xoay', style: TextStyle(fontSize: 15, color: Color(0xFF6B7A90))),
                            ),
                          ]),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: compact ? 230 : 290,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        _OwlBubble(text: lab.owlText),
                        const SizedBox(height: 8),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.85),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: SingleChildScrollView(
                              child: Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: tray),
                            ),
                          ),
                        ),
                        for (final a in actions) ...[const SizedBox(height: 8), a],
                      ]),
                    ),
                  ]),
                ),
              ]),
            ),
            Positioned.fill(child: CelebrationOverlay(tick: lab.celebrate, text: '⭐ +1 sao!')),
          ]),
        ),
      ),
    );
  }
}

class _OwlBubble extends ConsumerWidget {
  const _OwlBubble({required this.text});
  final String text;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GestureDetector(
      onTap: () => ref.read(ttsProvider).say(text),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const OwlView(mood: 'asking', size: 58),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text.isEmpty ? '…' : text,
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
              style: bodyStyle(15, AppColors.ink, FontWeight.w600),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Linh kiện trong khay: kéo vào cảnh để lắp (hoặc chạm để tự lắp vào đúng chỗ).
class PartChip extends StatelessWidget {
  const PartChip({
    super.key,
    required this.id,
    required this.emoji,
    required this.label,
    this.onTap,
    this.selected = false,
    this.enabled = true,
  });
  final String id, emoji, label;
  final VoidCallback? onTap;
  final bool selected, enabled;

  @override
  Widget build(BuildContext context) {
    final chip = Container(
      width: 96,
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      decoration: BoxDecoration(
        color: selected ? AppColors.sun : (enabled ? const Color(0xFFF2F7FF) : const Color(0xFFE5E5E5)),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: selected ? AppColors.orange : const Color(0xFFBFD7F5), width: 2),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(emoji, style: TextStyle(fontSize: 30, color: enabled ? null : Colors.grey)),
        Text(label,
            textAlign: TextAlign.center,
            maxLines: 2,
            style: bodyStyle(13, enabled ? AppColors.ink : Colors.grey, FontWeight.w700)),
      ]),
    );
    if (!enabled) return chip;
    return Draggable<String>(
      data: id,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: Material(
        color: Colors.transparent,
        child: Transform.translate(offset: const Offset(-28, -36), child: Text(emoji, style: const TextStyle(fontSize: 56))),
      ),
      childWhenDragging: Opacity(opacity: 0.4, child: chip),
      child: GestureDetector(onTap: onTap, child: chip),
    );
  }
}

/// Nút hành động to, rõ (▶ Thả xe, 🔄 Làm lại…).
class LabButton extends StatelessWidget {
  const LabButton(this.label, this.onPressed, {super.key, this.color = AppColors.success});
  final String label;
  final VoidCallback? onPressed;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 56),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      onPressed: onPressed,
      child: FittedBox(child: Text(label, style: titleStyle(22, Colors.white))),
    );
  }
}
