import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/astronaut_store.dart';
import '../../core/image_utils.dart';
import '../../core/permissions.dart';
import '../../core/providers.dart';
import '../../core/web_env.dart';
import '../../theme/app_theme.dart';
import '../../widgets/sky_background.dart';
import '../../widgets/space/astronaut_art.dart';
import '../tutor/widgets/celebration_overlay.dart';

/// 🧑‍🚀 Hóa thân phi hành gia: camera trước hiện NGAY trong kính mũ phi hành gia – bé thấy mặt mình,
/// bấm chụp (đếm 3-2-1) → mặt bé nằm trong bộ đồ, lên tàu vũ trụ ở trang chủ.
/// Không cần nhận diện khuôn mặt: bé tự đưa mặt vào khung. Ảnh chỉ lưu trên máy ([AstronautFaces]).
class AstronautScreen extends ConsumerStatefulWidget {
  const AstronautScreen({super.key});

  @override
  ConsumerState<AstronautScreen> createState() => _AstronautScreenState();
}

class _AstronautScreenState extends ConsumerState<AstronautScreen> with WidgetsBindingObserver {
  /// Phóng to khung hình trong kính (mặt bé to rõ hơn); ảnh chụp cắt đúng vùng này.
  static const _zoom = 1.45;
  static const _outSize = 384;

  CameraController? _cam;
  String? _error;
  bool _busy = false;
  int _count = 0; // đếm ngược 3-2-1 đang hiện
  ui.Image? _shot;
  Uint8List? _png;
  int _celebrate = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
    ref.read(ttsProvider).say('Hóa thân thành phi hành gia nào! Bạn nhìn vào camera, đưa mặt vào trong mũ nhé.');
  }

  Future<void> _init() async {
    if (isInsecureWebContext) {
      setState(() => _error = 'Camera chưa bật trên trình duyệt.');
      return;
    }
    if (!await ensurePermission(Permission.camera)) {
      if (mounted) setState(() => _error = 'Nhờ bố mẹ bật quyền Camera cho ứng dụng nhé!');
      return;
    }
    try {
      final cams = await availableCameras();
      final front = cams.firstWhere((c) => c.lensDirection == CameraLensDirection.front, orElse: () => cams.first);
      final c = CameraController(front, ResolutionPreset.medium,
          enableAudio: false, imageFormatGroup: ImageFormatGroup.jpeg);
      await c.initialize();
      if (!mounted || _shot != null) {
        await c.dispose();
        return;
      }
      setState(() {
        _cam = c;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'Không mở được camera. Bạn thử lại nhé!');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final c = _cam;
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      _cam = null;
      c?.dispose();
    } else if (state == AppLifecycleState.resumed && _cam == null && _shot == null && !_busy) {
      _init();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cam?.dispose();
    super.dispose();
  }

  Future<void> _shoot() async {
    final c = _cam;
    if (c == null || _busy) return;
    setState(() => _busy = true);
    for (var i = 3; i >= 1; i--) {
      if (!mounted) return;
      setState(() => _count = i);
      ref.read(soundProvider).pop();
      await Future.delayed(const Duration(milliseconds: 800));
    }
    if (!mounted) return;
    setState(() => _count = 0);
    try {
      final file = await c.takePicture();
      final bytes = await file.readAsBytes();
      _cam = null;
      unawaited(c.dispose()); // tắt camera ngay
      final img = await decodeNative(bytes); // đã xoay đúng chiều theo EXIF
      // cắt hình vuông ở giữa đúng bằng vùng bé thấy trong kính mũ
      final side = math.min(img.width, img.height) / _zoom;
      final src = Rect.fromCenter(center: Offset(img.width / 2, img.height / 2), width: side, height: side);
      final rec = ui.PictureRecorder();
      Canvas(rec).drawImageRect(img, src, Rect.fromLTWH(0, 0, _outSize.toDouble(), _outSize.toDouble()),
          Paint()..filterQuality = FilterQuality.medium);
      final out = await rec.endRecording().toImage(_outSize, _outSize);
      final png = (await out.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
      img.dispose();
      if (!mounted) return;
      setState(() {
        _shot = out;
        _png = png;
        _busy = false;
        _celebrate++;
      });
      ref.read(soundProvider).ting();
      final name = ref.read(activeChildProvider)?.nickname ?? 'bạn';
      ref.read(ttsProvider).say('Tuyệt quá! Phi hành gia $name đã sẵn sàng bay vào vũ trụ!');
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Chụp chưa được. Bạn thử lại nhé!';
        });
        _init();
      }
    }
  }

  Future<void> _fly() async {
    final child = ref.read(activeChildProvider);
    final png = _png;
    if (child == null || png == null) return;
    await AstronautFaces.save(child.id, png);
    ref.invalidate(astronautFaceProvider(child.id));
    if (mounted) context.pop();
  }

  void _retake() {
    setState(() {
      _shot = null;
      _png = null;
    });
    _init();
  }

  Future<void> _delete() async {
    final child = ref.read(activeChildProvider);
    if (child == null) return;
    await AstronautFaces.delete(child.id);
    ref.invalidate(astronautFaceProvider(child.id));
    ref.read(ttsProvider).say('Đã xóa ảnh phi hành gia.');
  }

  @override
  Widget build(BuildContext context) {
    final child = ref.watch(activeChildProvider);
    final saved = child == null ? null : ref.watch(astronautFaceProvider(child.id)).valueOrNull;
    final compact = isCompact(context);
    return Scaffold(
      body: SkyBackground(
        theme: SkyTheme.space,
        child: SafeArea(
          child: Stack(children: [
            Padding(
              padding: EdgeInsets.all(compact ? 10 : 18),
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: _suit(saved)),
                SizedBox(width: compact ? 250 : 300, child: _controls(saved != null)),
              ]),
            ),
            Positioned(
              left: 12,
              top: 10,
              child: OutlinedButton(
                onPressed: () => context.pop(),
                style: OutlinedButton.styleFrom(backgroundColor: Colors.white),
                child: const Text('← Về'),
              ),
            ),
            Positioned.fill(child: CelebrationOverlay(tick: _celebrate, text: '🚀 Phi hành gia!')),
          ]),
        ),
      ),
    );
  }

  /// Bộ đồ phi hành gia; trong kính: camera trực tiếp / ảnh vừa chụp / ảnh đã lưu.
  Widget _suit(ui.Image? saved) {
    return LayoutBuilder(builder: (context, box) {
      final s = AstronautPainter.scaleFor(box.biggest) * 0.96;
      final w = AstronautArt.size.width * s, h = AstronautArt.size.height * s;
      final vr = AstronautArt.visorRadius * s;
      final vc = AstronautArt.visorCenter * s;
      final c = _cam;
      Widget visor;
      if (_shot != null) {
        visor = RawImage(image: _shot, fit: BoxFit.cover);
      } else if (c != null && c.value.isInitialized) {
        final landscape = MediaQuery.orientationOf(context) == Orientation.landscape;
        final ar = landscape ? c.value.aspectRatio : 1 / c.value.aspectRatio;
        final short = vr * 2 * _zoom;
        final pw = ar >= 1 ? short * ar : short, ph = ar >= 1 ? short : short / ar;
        visor = OverflowBox(
          minWidth: pw,
          maxWidth: pw,
          minHeight: ph,
          maxHeight: ph,
          child: SizedBox(width: pw, height: ph, child: CameraPreview(c)),
        );
      } else if (saved != null) {
        visor = RawImage(image: saved, fit: BoxFit.cover);
      } else {
        visor = CustomPaint(painter: _DefaultVisor(s));
      }
      return Center(
        child: SizedBox(
          width: w,
          height: h,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned.fill(child: CustomPaint(painter: AstronautPainter(part: 'body', wave: _shot != null))),
            Positioned(
              left: vc.dx - vr,
              top: vc.dy - vr,
              width: vr * 2,
              height: vr * 2,
              child: ClipOval(child: visor),
            ),
            const Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: AstronautPainter(part: 'glass')))),
            if (_count > 0)
              Positioned(
                left: vc.dx - vr,
                top: vc.dy - vr,
                width: vr * 2,
                height: vr * 2,
                child: Center(
                  child: Text('$_count',
                      style: titleStyle(vr * 1.1, Colors.white)
                          .copyWith(shadows: const [Shadow(color: Colors.black87, blurRadius: 12)])),
                ),
              ),
          ]),
        ),
      );
    });
  }

  Widget _controls(bool hasSaved) {
    final shot = _shot != null;
    return Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('🧑‍🚀 Hóa thân', textAlign: TextAlign.center, style: titleStyle(34, Colors.white)),
      const SizedBox(height: 6),
      Text(
        _error ?? (shot ? 'Đẹp quá!' : 'Đưa mặt vào trong mũ'),
        textAlign: TextAlign.center,
        style: bodyStyle(20, Colors.white, FontWeight.w800),
      ),
      const SizedBox(height: 22),
      if (!shot)
        Center(
          child: PressBounce(
            child: GestureDetector(
              onTap: _shoot,
              child: Container(
                width: 150,
                height: 150,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                      colors: _busy || _cam == null
                          ? [Colors.grey.shade400, Colors.grey.shade600]
                          : const [Color(0xFFFFB347), Color(0xFFFF6B6B)]),
                  border: Border.all(color: Colors.white, width: 6),
                  boxShadow: [BoxShadow(color: const Color(0xFFFF6B6B).withValues(alpha: 0.5), blurRadius: 24)],
                ),
                child: Text(_busy ? '⏳' : '📸\nChụp',
                    textAlign: TextAlign.center, style: titleStyle(28, Colors.white)),
              ),
            ),
          ),
        )
      else ...[
        PressBounce(
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.success, minimumSize: const Size(double.infinity, 76)),
            onPressed: _fly,
            child: Text('🚀 Bay thôi!', style: titleStyle(28, Colors.white)),
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          style: OutlinedButton.styleFrom(backgroundColor: Colors.white, minimumSize: const Size(double.infinity, 60)),
          onPressed: _retake,
          child: const Text('🔄 Chụp lại'),
        ),
      ],
      if (hasSaved && !shot) ...[
        const SizedBox(height: 26),
        Center(
          child: TextButton(
            onPressed: _delete,
            child: Text('🗑️ Xóa ảnh cũ', style: bodyStyle(17, Colors.white70, FontWeight.w700)),
          ),
        ),
      ],
      if (_error != null && _cam == null && !shot) ...[
        const SizedBox(height: 12),
        OutlinedButton(
          style: OutlinedButton.styleFrom(backgroundColor: Colors.white),
          onPressed: _init,
          child: const Text('🔄 Thử lại'),
        ),
      ],
    ]);
  }
}

/// Kính mũ khi chưa có camera/ảnh: khuôn mặt hoạt hình mặc định.
class _DefaultVisor extends CustomPainter {
  _DefaultVisor(this.s);
  final double s;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(s);
    canvas.translate(-(AstronautArt.visorCenter.dx - AstronautArt.visorRadius),
        -(AstronautArt.visorCenter.dy - AstronautArt.visorRadius));
    AstronautArt.paintVisorContent(canvas, null);
  }

  @override
  bool shouldRepaint(_DefaultVisor old) => old.s != s;
}
