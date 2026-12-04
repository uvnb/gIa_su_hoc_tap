import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Rect;
import 'package:image/image.dart' as img;

/// Xử lý ảnh – chạy trong isolate bằng compute() để không giật giao diện trên máy yếu (mục 14.3).

/// Nén ảnh: cạnh dài ≤ 1280px, JPEG 80% (~150–300KB).
Uint8List shrinkJpeg(Uint8List raw, {int maxSide = 1280, int quality = 80}) {
  final decoded = img.decodeImage(raw);
  if (decoded == null) return raw;
  return _shrinkEncode(img.bakeOrientation(decoded), maxSide: maxSide, quality: quality);
}

Uint8List _shrinkEncode(img.Image o, {int maxSide = 1280, int quality = 80}) {
  final img.Image resized;
  if (o.width >= o.height) {
    resized = o.width > maxSide ? img.copyResize(o, width: maxSide, interpolation: img.Interpolation.average) : o;
  } else {
    resized = o.height > maxSide ? img.copyResize(o, height: maxSide, interpolation: img.Interpolation.average) : o;
  }
  return Uint8List.fromList(img.encodeJpg(resized, quality: quality));
}

/// Tham số cho compute(): ảnh + vùng cắt (tỉ lệ 0..1).
class CropRequest {
  final Uint8List bytes;
  final double left, top, right, bottom;
  const CropRequest(this.bytes, this.left, this.top, this.right, this.bottom);
}

/// FR-12: cắt vùng câu muốn làm rồi nén.
Uint8List cropAndShrink(CropRequest r) {
  final decoded = img.decodeImage(r.bytes);
  if (decoded == null) return r.bytes;
  final o = img.bakeOrientation(decoded);
  final int x = (r.left * o.width).round().clamp(0, o.width - 1).toInt();
  final int y = (r.top * o.height).round().clamp(0, o.height - 1).toInt();
  final int w = ((r.right - r.left) * o.width).round().clamp(1, o.width - x).toInt();
  final int h = ((r.bottom - r.top) * o.height).round().clamp(1, o.height - y).toInt();
  final cropped = img.copyCrop(o, x: x, y: y, width: w, height: h);
  // Thu nhỏ + nén một lần (trước đây nén JPEG 92% rồi giải nén lại – tốn vài giây trên máy yếu).
  // Vùng đã cắt chỉ còn đề bài → 1024 px, JPEG 75% là đủ rõ cho AI đọc, ảnh nhẹ hơn ~40% → gửi nhanh hơn.
  return _shrinkEncode(cropped, maxSide: 1024, quality: 75);
}

/// Kết quả kiểm tra chất lượng ảnh (FR-11).
class ImageQuality {
  final bool dark;
  final bool blurry;
  final double brightness;
  final double sharpness;
  const ImageQuality(this.dark, this.blurry, this.brightness, this.sharpness);
  bool get ok => !dark && !blurry;
}

/// Độ sáng trung bình + phương sai Laplacian (độ nét) trên ảnh thu nhỏ 320px.
/// Ngưỡng là kinh nghiệm – chỉnh lại sau khi thử với ảnh thật trên Tab 10 Edu.
ImageQuality checkQuality(Uint8List bytes) {
  const darkThreshold = 60.0;
  const blurThreshold = 45.0;
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return const ImageQuality(true, true, 0, 0);
  final small = img.grayscale(img.copyResize(img.bakeOrientation(decoded), width: 320));
  final w = small.width, h = small.height;
  final lum = List<double>.filled(w * h, 0);
  var sum = 0.0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final v = small.getPixel(x, y).r.toDouble();
      lum[y * w + x] = v;
      sum += v;
    }
  }
  final mean = sum / (w * h);
  var lapSum = 0.0, lapSq = 0.0, n = 0;
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      final c = lum[y * w + x];
      final l = 4 * c - lum[y * w + x - 1] - lum[y * w + x + 1] - lum[(y - 1) * w + x] - lum[(y + 1) * w + x];
      lapSum += l;
      lapSq += l * l;
      n++;
    }
  }
  final lapMean = lapSum / n;
  final variance = lapSq / n - lapMean * lapMean;
  return ImageQuality(mean < darkThreshold, variance < blurThreshold, mean, variance);
}

Future<Uint8List> shrinkInBackground(Uint8List raw) => compute(shrinkJpeg, raw);
Future<Uint8List> cropInBackground(CropRequest r) => compute(cropAndShrink, r);
Future<ImageQuality> qualityInBackground(Uint8List raw) => compute(checkQuality, raw);

// ------------------------------------------------------------------ đường nhanh: giải mã bằng engine
// Giải mã JPEG bằng engine của máy (libjpeg-turbo, nhanh hơn Dart thuần nhiều lần trên chip yếu) và tự xoay
// theo EXIF (đã kiểm: giống bakeOrientation). Dart chỉ còn việc nén JPEG – chạy trong isolate.

/// Giải mã ảnh chụp (đã xoay đúng chiều).
Future<ui.Image> decodeNative(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  codec.dispose();
  return frame.image;
}

Future<(Uint8List, int, int)> _drawRgba(ui.Image image, Rect src, int tw, int th,
    {ui.FilterQuality filter = ui.FilterQuality.medium}) async {
  final rec = ui.PictureRecorder();
  ui.Canvas(rec).drawImageRect(image, src, Rect.fromLTWH(0, 0, tw.toDouble(), th.toDouble()), ui.Paint()..filterQuality = filter);
  final out = await rec.endRecording().toImage(tw, th);
  final bd = await out.toByteData(format: ui.ImageByteFormat.rawRgba);
  out.dispose();
  return (bd!.buffer.asUint8List(), tw, th);
}

/// Cắt vùng [r] (tỉ lệ 0..1), thu nhỏ cạnh dài ≤ [maxSide], nén JPEG.
Future<Uint8List> cropNative(ui.Image image, Rect r, {int maxSide = 1024, int quality = 75}) async {
  final w = image.width.toDouble(), h = image.height.toDouble();
  final src = Rect.fromLTRB(r.left * w, r.top * h, r.right * w, r.bottom * h);
  final scale = math.min(1.0, maxSide / math.max(src.width, src.height));
  final tw = math.max(1, (src.width * scale).round()), th = math.max(1, (src.height * scale).round());
  final (rgba, ow, oh) = await _drawRgba(image, src, tw, th);
  return compute(_encodeRgbaJpeg, _Rgba(rgba, ow, oh, quality));
}

class _Rgba {
  final Uint8List data;
  final int w, h, quality;
  const _Rgba(this.data, this.w, this.h, this.quality);
}

Uint8List _encodeRgbaJpeg(_Rgba r) {
  final im = img.Image.fromBytes(width: r.w, height: r.h, bytes: r.data.buffer, numChannels: 4, order: img.ChannelOrder.rgba);
  return Uint8List.fromList(img.encodeJpg(im, quality: r.quality));
}

/// Kiểm tra sáng/nét như [checkQuality] nhưng trên bản 320 px do engine vẽ (nhanh).
Future<ImageQuality> qualityNative(ui.Image image) async {
  const tw = 320;
  final th = math.max(1, (image.height * tw / image.width).round());
  // lấy mẫu "điểm gần nhất" giống copyResize của đường cũ → chỉ số độ nét tương đương, giữ nguyên ngưỡng
  final (rgba, w, h) = await _drawRgba(
      image, Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()), tw, th,
      filter: ui.FilterQuality.none);
  return qualityFromRgba(rgba, w, h);
}

/// Độ sáng trung bình + phương sai Laplacian từ ảnh RGBA nhỏ (cùng ngưỡng với [checkQuality]).
ImageQuality qualityFromRgba(Uint8List rgba, int w, int h) {
  const darkThreshold = 60.0;
  const blurThreshold = 45.0;
  final lum = List<double>.filled(w * h, 0);
  var sum = 0.0;
  for (var i = 0; i < w * h; i++) {
    final v = 0.299 * rgba[i * 4] + 0.587 * rgba[i * 4 + 1] + 0.114 * rgba[i * 4 + 2];
    lum[i] = v;
    sum += v;
  }
  final mean = sum / (w * h);
  var lapSum = 0.0, lapSq = 0.0, n = 0;
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      final c = lum[y * w + x];
      final l = 4 * c - lum[y * w + x - 1] - lum[y * w + x + 1] - lum[(y - 1) * w + x] - lum[(y + 1) * w + x];
      lapSum += l;
      lapSq += l * l;
      n++;
    }
  }
  final lapMean = n == 0 ? 0.0 : lapSum / n;
  final variance = n == 0 ? 0.0 : lapSq / n - lapMean * lapMean;
  return ImageQuality(mean < darkThreshold, variance < blurThreshold, mean, variance);
}
