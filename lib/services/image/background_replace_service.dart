import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:google_mlkit_selfie_segmentation/google_mlkit_selfie_segmentation.dart';
import 'package:image/image.dart' as img;

/// Ganti latar pas foto. Pemisah orang-latar berjalan di HP
/// (model ikut di dalam aplikasi), foto tidak dikirim ke mana pun.
class BackgroundReplaceService {
  /// Menyiapkan foto (orientasi benar, maks. 1600 px) ke [workPath]
  /// supaya mask dan foto punya ukuran yang sama.
  static Future<void> prepare(String input, String workPath) {
    return Isolate.run(() {
      final decoded = img.decodeImage(File(input).readAsBytesSync());
      if (decoded == null) throw const FormatException('Foto tidak bisa dibaca.');
      var im = img.bakeOrientation(decoded);
      if (math.max(im.width, im.height) > 1600) {
        im = img.copyResize(im,
            width: im.width >= im.height ? 1600 : null, height: im.height > im.width ? 1600 : null);
      }
      File(workPath).writeAsBytesSync(img.encodeJpg(im, quality: 95));
    });
  }

  Future<SegmentationMask> segment(String workPath) async {
    final seg = SelfieSegmenter(mode: SegmenterMode.single, enableRawSizeMask: true);
    try {
      final mask = await seg.processImage(InputImage.fromFilePath(workPath));
      if (mask == null) throw const FormatException('Orang di foto tidak terdeteksi.');
      return mask;
    } finally {
      await seg.close();
    }
  }

  /// Gabungkan orang dengan warna latar baru, tepi dihaluskan.
  static Future<Uint8List> compose(String workPath, SegmentationMask mask, int rgb) {
    final mw = mask.width, mh = mask.height;
    final conf = Float32List.fromList(mask.confidences);
    return Isolate.run(() => composeImage(img.decodeJpg(File(workPath).readAsBytesSync())!, conf, mw, mh, rgb));
  }

  static Uint8List composeImage(img.Image photo, Float32List conf, int mw, int mh, int rgb) {
    final br = (rgb >> 16) & 0xFF, bg = (rgb >> 8) & 0xFF, bb = rgb & 0xFF;
    final out = img.Image(width: photo.width, height: photo.height, numChannels: 3);
    for (final p in photo) {
      final mx = (p.x * mw / photo.width).floor().clamp(0, mw - 1);
      final my = (p.y * mh / photo.height).floor().clamp(0, mh - 1);
      // Pertegas: <0.35 latar, >0.75 orang, di antaranya transisi halus.
      final c = conf[my * mw + mx];
      final a = ((c - 0.35) / 0.4).clamp(0.0, 1.0);
      out.setPixelRgb(
        p.x,
        p.y,
        (p.r * a + br * (1 - a)).round(),
        (p.g * a + bg * (1 - a)).round(),
        (p.b * a + bb * (1 - a)).round(),
      );
    }
    return Uint8List.fromList(img.encodeJpg(out, quality: 95));
  }
}
