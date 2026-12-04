import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// 🧑‍🚀 Ảnh mặt bé trong mũ phi hành gia (ảnh vuông nhỏ, PNG).
/// CHỈ lưu trên máy tính bảng – không bao giờ gửi lên máy chủ. Xóa hồ sơ bé là xóa luôn ảnh.
class AstronautFaces {
  static final _web = <String, Uint8List>{}; // bản web: chỉ giữ trong phiên

  static Future<File> _file(String childId) async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/astronaut/$childId.png');
  }

  static Future<Uint8List?> load(String childId) async {
    if (kIsWeb) return _web[childId];
    try {
      final f = await _file(childId);
      return await f.exists() ? await f.readAsBytes() : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(String childId, Uint8List png) async {
    if (kIsWeb) {
      _web[childId] = png;
      return;
    }
    final f = await _file(childId);
    await f.parent.create(recursive: true);
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsBytes(png, flush: true);
    await tmp.rename(f.path);
  }

  static Future<void> delete(String childId) async {
    if (kIsWeb) {
      _web.remove(childId);
      return;
    }
    try {
      final f = await _file(childId);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }
}

/// Ảnh mặt phi hành gia của từng bé (null = chưa hóa thân).
final astronautFaceProvider = FutureProvider.family<ui.Image?, String>((ref, childId) async {
  final bytes = await AstronautFaces.load(childId);
  if (bytes == null) return null;
  try {
    final codec = await ui.instantiateImageCodec(bytes);
    return (await codec.getNextFrame()).image;
  } catch (_) {
    return null;
  }
});
