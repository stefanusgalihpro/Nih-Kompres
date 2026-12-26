import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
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
  /// warna tinta dan gambar tetap. Caranya: perkirakan cahaya yang jatuh di
  /// tiap area dari kertasnya, lalu bagi tiap piksel dengan nilai itu.
  static img.Image magicClean(img.Image src) {
    final w = src.width, h = src.height;
    final sw = (w / 16).ceil().clamp(8, 400);
    final sh = (h / 16).ceil().clamp(8, 400);
    final light = _paperLight(src, sw, sh);

    final out = img.Image(width: w, height: h, numChannels: 3);
    for (final p in src) {
      final fx = ((p.x + 0.5) * sw / w - 0.5).clamp(0.0, sw - 1.0), fy = ((p.y + 0.5) * sh / h - 0.5).clamp(0.0, sh - 1.0);
      final x0 = fx.floor(), y0 = fy.floor();
      final tx = fx - x0, ty = fy - y0;
      final a = (y0 * sw + x0) * 3, right = x0 < sw - 1 ? 3 : 0, down = y0 < sh - 1 ? sw * 3 : 0;
      double base(int c) =>
          (light[a + c] * (1 - tx) + light[a + right + c] * tx) * (1 - ty) +
          (light[a + down + c] * (1 - tx) + light[a + down + right + c] * tx) * ty;
      final r = p.r * 255 / base(0), g = p.g * 255 / base(1), b = p.b * 255 / base(2);
      // Dorong abu-abu terang jadi putih dan tambah kontras tinta. Warna
      // digeser lebih sedikit supaya tidak berubah menjadi hitam.
      final high = math.max(r, math.max(g, b)), low = math.min(r, math.min(g, b));
      final black = high < 1 ? 40.0 : 40 - 30 * (high - low) / high;
      int tone(double n) => ((n - black) * 255 / (235 - black)).clamp(0, 255).round();
      out.setPixelRgb(p.x, p.y, tone(r), tone(g), tone(b));
    }
    return out;
  }

  /// Warna kertas (merah, hijau, biru) di tiap petak [sw] x [sh].
  ///
  /// Petak yang berwarna atau terlalu gelap bukan kertas, jadi cahayanya
  /// diambil dari kertas di sekitarnya. Tanpa ini bidang hijau atau meja
  /// hitam ikut diputihkan: warnanya belang dan bintiknya membesar.
  static Float32List _paperLight(img.Image src, int sw, int sh) {
    var cells = img.copyResize(src, width: sw, height: sh, interpolation: img.Interpolation.average);
    double lum(img.Pixel p) => 0.3 * p.r + 0.59 * p.g + 0.11 * p.b;
    // Ambil petak paling terang di sekitarnya (kertas), abaikan tulisan gelap.
    // Petaknya dipilih utuh: bila tiap warna dipilih sendiri, merah di sebelah
    // hijau akan terbaca sebagai abu-abu.
    for (var k = 0; k < 2; k++) {
      final next = img.Image(width: sw, height: sh);
      for (var y = 0; y < sh; y++) {
        for (var x = 0; x < sw; x++) {
          var best = cells.getPixel(x, y);
          for (var dy = -1; dy <= 1; dy++) {
            for (var dx = -1; dx <= 1; dx++) {
              final p = cells.getPixelClamped(x + dx, y + dy);
              if (lum(p) > lum(best)) best = p;
            }
          }
          next.setPixelRgb(x, y, math.max(1, best.r), math.max(1, best.g), math.max(1, best.b));
        }
      }
      cells = next;
    }

    final n = sw * sh;
    final sorted = [for (final p in cells) lum(p)]..sort();
    final bright = sorted[(n * 0.95).floor().clamp(0, n - 1)];

    // Warna kertas di bawah lampu ini, dari petak-petak yang paling terang.
    final tint = [0.0, 0.0, 0.0];
    for (final p in cells) {
      if (lum(p) < bright * 0.8) continue;
      tint[0] += p.r;
      tint[1] += p.g;
      tint[2] += p.b;
    }
    final top = math.max(tint[0], math.max(tint[1], tint[2]));
    for (var c = 0; c < 3; c++) {
      tint[c] = math.max(tint[c] / top, 0.55);
    }

    // Seberapa yakin tiap petak adalah kertas (0..1).
    double fade(double v, double none, double sure) => ((v - none) / (sure - none)).clamp(0.0, 1.0);
    final known = Float32List(n * 4);
    for (final p in cells) {
      final r = p.r / tint[0], g = p.g / tint[1], b = p.b / tint[2];
      final high = math.max(r, math.max(g, b)), low = math.min(r, math.min(g, b));
      final level = lum(p) / bright;
      // Kertas di tempat teduh lebih pekat (kemerahan atau kebiruan, tidak pernah
      // kehijauan), jadi batasnya lebih longgar.
      final loose = fade(level, 0.65, 0.35) * fade(g / math.max(r, b), 1.12, 1.04);
      final sure = fade((high - low) / high, 0.32 + 0.12 * loose, 0.18 + 0.2 * loose) * fade(level, 0.13, 0.2);
      final i = (p.y * sw + p.x) * 4;
      known[i] = p.r * sure;
      known[i + 1] = p.g * sure;
      known[i + 2] = p.b * sure;
      known[i + 3] = sure;
    }

    // Kertas berupa bidang luas. Petak kecil yang terpencar biasanya hiasan
    // atau garis di atas warna lain, jadi tidak dijadikan patokan.
    final spread = _boxBlur(known, sw, sh, 3);
    for (var i = 0; i < n; i++) {
      final keep = fade(spread[i * 4 + 3], 0.35, 0.65);
      for (var c = 0; c < 4; c++) {
        known[i * 4 + c] *= keep;
      }
    }

    // Isi dari yang paling umum ke yang paling dekat.
    final light = Float32List(n * 3);
    for (var i = 0; i < n * 3; i++) {
      light[i] = bright * tint[i % 3] / (0.3 * tint[0] + 0.59 * tint[1] + 0.11 * tint[2]);
    }
    for (var radius = math.max(sw, sh) ~/ 2; ; radius = radius ~/ 2) {
      final near = _boxBlur(_boxBlur(known, sw, sh, radius), sw, sh, radius);
      for (var i = 0; i < n; i++) {
        final weight = near[i * 4 + 3];
        if (weight < 1e-4) continue;
        final trust = math.min(1.0, weight * 4);
        for (var c = 0; c < 3; c++) {
          light[i * 3 + c] += (near[i * 4 + c] / weight - light[i * 3 + c]) * trust;
        }
      }
      if (radius <= 1) break;
    }
    return light;
  }

  /// Rata-rata bergeser empat kanal pada jendela 2 x [radius] + 1.
  static Float32List _boxBlur(Float32List v, int w, int h, int radius) {
    Float32List pass(Float32List from, int lines, int length, int lineStep, int step) {
      final to = Float32List(from.length);
      final sum = Float64List(length + 1);
      for (var line = 0; line < lines; line++) {
        for (var c = 0; c < 4; c++) {
          final start = line * lineStep + c;
          for (var k = 0; k < length; k++) {
            sum[k + 1] = sum[k] + from[start + k * step];
          }
          for (var k = 0; k < length; k++) {
            final a = math.max(0, k - radius), b = math.min(length, k + radius + 1);
            to[start + k * step] = (sum[b] - sum[a]) / (b - a);
          }
        }
      }
      return to;
    }

    return pass(pass(v, h, w, w * 4, 4), w, h, 4, w * 4);
  }
}
