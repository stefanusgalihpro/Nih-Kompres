import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'document_edge_detector.dart';

enum ScanFilterMode {
  bwDocument('Dokumen B&W'),
  grayscale('Abu-abu'),
  enhanced('Cerah & Tajam'),
  original('Asli');

  final String label;
  const ScanFilterMode(this.label);
}

/// Meluruskan dan memberi filter satu halaman scan.
///
/// Sengaja berupa fungsi statis: closure yang dikirim ke isolate hanya
/// membawa parameter ini, bukan State layar (yang tidak bisa dikirim dan
/// dulu membuat filter diam-diam gagal sehingga foto asli yang dipakai).
abstract final class ScanPageProcessor {
  static Future<void> processToFile({
    required Uint8List bytes,
    required DocumentCorners corners,
    required ScanFilterMode mode,
    required String outputPath,
  }) {
    return Isolate.run(() {
      final out = process(bytes, corners, mode);
      File(outputPath).writeAsBytesSync(out);
    });
  }

  /// Mengembalikan JPG hasil. Melempar [FormatException] bila foto tidak terbaca.
  static Uint8List process(Uint8List bytes, DocumentCorners corners, ScanFilterMode mode) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) throw const FormatException('Foto tidak bisa dibaca.');
    var current = img.bakeOrientation(decoded);

    if (!corners.isFull) {
      current = DocumentEdgeDetector.straighten(current, corners);
    }

    // Batasi resolusi supaya RAM aman.
    if (current.width > 2400 || current.height > 2400) {
      current = img.copyResize(
        current,
        width: current.width > current.height ? 2400 : null,
        height: current.height >= current.width ? 2400 : null,
      );
    }

    switch (mode) {
      case ScanFilterMode.bwDocument:
        current = _blackAndWhite(current);
      case ScanFilterMode.grayscale:
        current = img.grayscale(current);
      case ScanFilterMode.enhanced:
        current = img.adjustColor(current, contrast: 1.25, brightness: 1.05);
      case ScanFilterMode.original:
        break;
    }
    return Uint8List.fromList(img.encodeJpg(current, quality: 88));
  }

  /// Kertas jadi putih bersih, tulisan jadi hitam, tepi huruf tetap halus.
  static img.Image _blackAndWhite(img.Image src) {
    final gray = img.grayscale(src);
    // Cari tingkat terang kertas dan tulisan dari histogram (persentil 5 & 90).
    final hist = List<int>.filled(256, 0);
    for (final p in gray) {
      hist[p.r.toInt().clamp(0, 255)]++;
    }
    final total = gray.width * gray.height;
    int percentile(double q) {
      var acc = 0;
      for (var i = 0; i < 256; i++) {
        acc += hist[i];
        if (acc >= total * q) return i;
      }
      return 255;
    }

    final dark = percentile(0.05);
    final paper = percentile(0.90);
    final lo = dark + (paper - dark) * 0.35;
    final hi = paper - (paper - dark) * 0.12;
    final range = (hi - lo).abs() < 1 ? 1.0 : hi - lo;

    final out = img.Image(width: gray.width, height: gray.height, numChannels: 3);
    for (final p in gray) {
      final v = (((p.r - lo) * 255 / range).clamp(0, 255)).round();
      out.setPixelRgb(p.x, p.y, v, v, v);
    }
    return out;
  }
}
