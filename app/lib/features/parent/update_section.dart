import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/updater.dart';
import '../../theme/app_theme.dart';

/// Góc phụ huynh → Cài đặt → ⬆️ Cập nhật app (từ xa, không cần cáp).
class UpdateSection extends ConsumerStatefulWidget {
  const UpdateSection({super.key});

  @override
  ConsumerState<UpdateSection> createState() => _UpdateSectionState();
}

class _UpdateSectionState extends ConsumerState<UpdateSection> {
  String _note = '';

  Future<void> _install() async {
    final msg = await ref.read(updaterProvider.notifier).install();
    if (mounted) setState(() => _note = msg ?? 'Android đang hỏi "Cài đặt?" – bấm Cài đặt nhé. Cài xong app tự mở lại.');
  }

  @override
  Widget build(BuildContext context) {
    final u = ref.watch(updaterProvider);
    final upd = ref.read(updaterProvider.notifier);
    if (!upd.enabled) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('⬆️ Cập nhật app', style: titleStyle(26)),
      const SizedBox(height: 4),
      Text(
          'App tự kiểm tra bản mới (6 giờ một lần), tự tải ở nền khi bé không học. Tải xong, bố mẹ bấm '
          '"Cập nhật ngay" → Android hỏi "Cài đặt?" → bấm Cài đặt. Hồ sơ và sao của bé được giữ nguyên.',
          style: bodyStyle(16, Colors.grey.shade700, FontWeight.w500)),
      const SizedBox(height: 10),
      Text('Đang dùng bản #${Updater.currentBuild} · ${u.label}', style: bodyStyle(18, AppColors.ink, FontWeight.w800)),
      if (u.phase == UpdatePhase.downloading)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: SizedBox(width: 360, child: LinearProgressIndicator(value: u.progress, minHeight: 10)),
        ),
      const SizedBox(height: 10),
      Wrap(spacing: 10, runSpacing: 8, children: [
        if (u.phase == UpdatePhase.ready)
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.success),
            onPressed: _install,
            child: Text('⬆️ Cập nhật ngay (bản #${u.latest})'),
          )
        else
          OutlinedButton(
            onPressed: u.phase == UpdatePhase.checking || u.phase == UpdatePhase.downloading ? null : upd.check,
            child: const Text('🔍 Kiểm tra bản mới'),
          ),
      ]),
      if (_note.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(_note, style: bodyStyle(16, AppColors.sky, FontWeight.w700)),
        ),
    ]);
  }
}
