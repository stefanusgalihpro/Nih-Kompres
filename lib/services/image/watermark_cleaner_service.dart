import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:image/image.dart' as img;

/// Menghapus tanda "Scanned with CamScanner" di pojok kanan bawah halaman
/// hasil scan milik pengguna sendiri. Hanya area pita bawah-kanan yang
/// disentuh; sisa halaman tidak diubah.
abstract final class WatermarkCleaner {
  /// Pita yang diperiksa: 8% tinggi terbawah, 55% lebar paling kanan.
  static const double bandHeight = 0.08;
  static const double bandWidth = 0.55;

  /// Mengembalikan null bila tidak ada tanda yang ditemukan.
  static img.Image? clean(img.Image page) {
    final w = page.width, h = page.height;
    final y0 = (h * (1 - bandHeight)).floor();
    final x0 = (w * (1 - bandWidth)).floor();

    // Warna kertas = median baris tepat di atas pita.
    final ref = <int>[];
    final rows = <List<int>>[[], [], []];
    final yRef = (y0 - 2).clamp(0, h - 1);
    for (var x = x0; x < w; x++) {
      final p = page.getPixel(x, yRef);
      rows[0].add(p.r.toInt());
      rows[1].add(p.g.toInt());
      rows[2].add(p.b.toInt());
    }
    for (final r in rows) {
      r.sort();
      ref.add(r[r.length ~/ 2]);
    }
    bool ink(img.Pixel p) =>
        (p.r - ref[0]).abs() + (p.g - ref[1]).abs() + (p.b - ref[2]).abs() > 60;

    var minX = w, minY = h, maxX = -1, maxY = -1, count = 0;
    for (var y = y0; y < h; y++) {
      for (var x = x0; x < w; x++) {
        if (ink(page.getPixel(x, y))) {
          count++;
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }
    }
    // Terlalu sedikit = tidak ada tanda.
    if (maxX < 0 || count < (w * h * 0.0004)) return null;

    final out = img.Image.from(page);
    final pad = (w * 0.01).round();
    img.fillRect(out,
        x1: (minX - pad).clamp(0, w - 1),
        y1: (minY - pad).clamp(y0, h - 1),
        x2: (maxX + pad).clamp(0, w - 1),
        y2: (maxY + pad).clamp(0, h - 1),
        color: img.ColorRgb8(ref[0], ref[1], ref[2]));
    return out;
  }

  /// Membersihkan satu berkas gambar. Hasil JPG ditulis ke [outputPath].
  /// Mengembalikan true bila tanda ditemukan dan dihapus.
  static Future<bool> cleanFile(String inputPath, String outputPath) {
    return Isolate.run(() {
      final decoded = img.decodeImage(File(inputPath).readAsBytesSync());
      if (decoded == null) throw const FormatException('Gambar tidak bisa dibaca.');
      final page = img.bakeOrientation(decoded);
      final cleaned = clean(page);
      File(outputPath).writeAsBytesSync(img.encodeJpg(cleaned ?? page, quality: 90));
      return cleaned != null;
    });
  }

  static Uint8List encode(img.Image im) => Uint8List.fromList(img.encodeJpg(im, quality: 90));
}
