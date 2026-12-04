import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/kiosk.dart';
import '../../core/providers.dart';
import '../../theme/app_theme.dart';

/// Góc phụ huynh → Cài đặt → 🔒 Khóa máy cho bé (chỉ dùng được Albert Einstein).
class KioskSection extends ConsumerStatefulWidget {
  const KioskSection({super.key});

  @override
  ConsumerState<KioskSection> createState() => _KioskSectionState();
}

class _KioskSectionState extends ConsumerState<KioskSection> {
  bool _locked = false;
  bool _home = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final l = await Kiosk.isLocked(), h = await Kiosk.isHome();
    if (mounted) {
      setState(() {
        _locked = l;
        _home = h;
      });
    }
  }

  Future<void> _toggle(bool on) async {
    final s = ref.read(settingsProvider);
    await ref.read(settingsProvider.notifier).save(s.copyWith(kioskMode: on));
    on ? await Kiosk.lock() : await Kiosk.unlock();
    await Future.delayed(const Duration(milliseconds: 600));
    await _refresh();
  }

  Widget _chip(String label, bool ok) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: ok ? const Color(0xFFE8F8EE) : const Color(0xFFFFF4E0),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text('${ok ? '✅' : '⚪'} $label', style: bodyStyle(16, AppColors.ink, FontWeight.w700)),
      );

  @override
  Widget build(BuildContext context) {
    if (!Kiosk.supported) return const SizedBox.shrink();
    final on = ref.watch(settingsProvider.select((s) => s.kioskMode));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('🔒 Khóa máy cho bé', style: titleStyle(26)),
      const SizedBox(height: 4),
      Text(
          'Bật: mở máy là vào thẳng Albert Einstein; bé không thoát ra được, không vào được Google hay app khác. '
          'Sau khi bật lại máy, Android có thể hỏi "Ghim ứng dụng?" – bố mẹ bấm "Đã hiểu".',
          style: bodyStyle(16, Colors.grey.shade700, FontWeight.w500)),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: on,
        onChanged: _toggle,
        title: Text('Chỉ dùng được app này', style: bodyStyle(20, AppColors.ink, FontWeight.w800)),
      ),
      Wrap(spacing: 8, runSpacing: 8, children: [
        _chip(_locked ? 'Đang ghim app' : 'Chưa ghim', _locked),
        _chip(_home ? 'Là màn hình chính của máy' : 'Chưa là màn hình chính', _home),
      ]),
      const SizedBox(height: 10),
      Wrap(spacing: 10, runSpacing: 8, children: [
        if (!_home)
          OutlinedButton(onPressed: Kiosk.openHomeSettings, child: const Text('🏠 Đặt làm màn hình chính')),
        OutlinedButton(onPressed: Kiosk.openSettings, child: const Text('⚙️ Mở Cài đặt Android')),
        if (_home)
          TextButton(onPressed: Kiosk.openHomeSettings, child: const Text('Đổi màn hình chính')),
      ]),
      const SizedBox(height: 6),
      Text(
          'Mở Cài đặt Android sẽ tạm bỏ ghim; quay lại app là tự ghim lại. Thoát khẩn cấp: giữ cùng lúc nút '
          '◀ Quay lại và ■ Tổng quan, rồi vẽ hình mở khóa của máy.',
          style: bodyStyle(14, Colors.grey.shade600, FontWeight.w500)),
    ]);
  }
}
