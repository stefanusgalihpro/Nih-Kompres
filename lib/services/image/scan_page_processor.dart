import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'document_edge_detector.dart';

enum ScanFilterMode {
  magic('Ajaib'),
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
    int quarterTurns = 0,
    int maxSide = 2400,
  }) {
    return Isolate.run(() {
      final out = process(bytes, corners, mode, quarterTurns: quarterTurns, maxSide: maxSide);
      File(outputPath).writeAsBytesSync(out);
    });
  }

  /// Mengembalikan JPG hasil. Melempar [FormatException] bila foto tidak terbaca.
  static Uint8List process(Uint8List bytes, DocumentCorners corners, ScanFilterMode mode,
      {int quarterTurns = 0, int maxSide = 2400}) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) throw const FormatException('Foto tidak bisa dibaca.');
    var current = img.bakeOrientation(decoded);

    if (!corners.isFull) {
      current = DocumentEdgeDetector.straighten(current, corners);
    }

    // Batasi resolusi supaya RAM aman.
    if (current.width > maxSide || current.height > maxSide) {
      current = img.copyResize(
        current,
        width: current.width > current.height ? maxSide : null,
        height: current.height >= current.width ? maxSide : null,
      );
    }

    switch (mode) {
      case ScanFilterMode.magic:
        current = magicClean(current);
      case ScanFilterMode.bwDocument:
        current = _blackAndWhite(magicClean(current));
      case ScanFilterMode.grayscale:
        current = img.grayscale(current);
      case ScanFilterMode.enhanced:
        current = img.adjustColor(current, contrast: 1.25, brightness: 1.05);
      case ScanFilterMode.original:
        break;
    }
    if (quarterTurns % 4 != 0) {
      current = img.copyRotate(current, angle: (quarterTurns % 4) * 90);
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

  /// "Ajaib": buang bayangan dan cahaya tidak rata, kertas jadi putih,
  /// warna tinta tetap. Caranya: perkirakan terang kertas di tiap area
  /// (gambar kecil yang diburamkan), lalu bagi tiap piksel dengan nilai itu.
  static img.Image magicClean(img.Image src) {
    final w = src.width, h = src.height;
    final sw = (w / 16).ceil().clamp(8, 400);
    final sh = (h / 16).ceil().clamp(8, 400);
    var bg = img.copyResize(src, width: sw, height: sh, interpolation: img.Interpolation.average);
    // Ambil sisi terang (kertas), abaikan tulisan gelap: max-filter 3x3 dua kali.
    for (var k = 0; k < 2; k++) {
      final next = img.Image.from(bg);
      for (var y = 0; y < sh; y++) {
        for (var x = 0; x < sw; x++) {
          num r = 0, g = 0, b = 0;
          for (var dy = -1; dy <= 1; dy++) {
            for (var dx = -1; dx <= 1; dx++) {
              final p = bg.getPixelClamped(x + dx, y + dy);
              if (p.r > r) r = p.r;
              if (p.g > g) g = p.g;
              if (p.b > b) b = p.b;
            }
          }
          next.setPixelRgb(x, y, r, g, b);
        }
      }
      bg = next;
    }
    bg = img.gaussianBlur(bg, radius: 2);
    bg = img.copyResize(bg, width: w, height: h, interpolation: img.Interpolation.linear);

    final out = img.Image(width: w, height: h, numChannels: 3);
    int ch(num v, num base) {
      final n = base < 1 ? 255.0 : v * 255 / base;
      // Dorong abu-abu terang jadi putih, sedikit tambah kontras tinta.
      final c = ((n - 40) * 255 / (235 - 40)).clamp(0, 255);
      return c.round();
    }
    for (final p in src) {
      final q = bg.getPixel(p.x, p.y);
      out.setPixelRgb(p.x, p.y, ch(p.r, q.r), ch(p.g, q.g), ch(p.b, q.b));
    }
    return out;
  }
}
