import 'dart:math' as math;
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'docx_model.dart';

/// Menggambar isi gradien, pola, dan bayangan bentuk Word.
class DocxFillPainter {
  /// Pola isi 8 x 8 titik, satu bita per baris (bit tertinggi paling kiri).
  static const _patterns = {
    'pct5': [0x80, 0, 0, 0, 0x08, 0, 0, 0],
    'pct10': [0x80, 0, 0x08, 0, 0x80, 0, 0x08, 0],
    'pct20': [0x88, 0, 0x22, 0, 0x88, 0, 0x22, 0],
    'pct25': [0x88, 0x22, 0x88, 0x22, 0x88, 0x22, 0x88, 0x22],
    'pct30': [0xAA, 0x44, 0xAA, 0x11, 0xAA, 0x44, 0xAA, 0x11],
    'pct40': [0xAA, 0x55, 0xAA, 0x51, 0xAA, 0x55, 0xAA, 0x15],
    'pct50': [0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55],
    'pct60': [0xEE, 0x55, 0xBB, 0x55, 0xEE, 0x55, 0xBB, 0x55],
    'pct70': [0x77, 0xDD, 0x77, 0xDD, 0x77, 0xDD, 0x77, 0xDD],
    'pct75': [0x77, 0xFF, 0xDD, 0xFF, 0x77, 0xFF, 0xDD, 0xFF],
    'pct80': [0xEF, 0xFF, 0xFE, 0xFF, 0xEF, 0xFF, 0xFE, 0xFF],
    'pct90': [0xFF, 0xFF, 0xFF, 0xF7, 0xFF, 0xFF, 0xFF, 0x7F],
    'horz': [0xFF, 0, 0, 0, 0, 0, 0, 0],
    'ltHorz': [0xFF, 0, 0, 0, 0xFF, 0, 0, 0],
    'narHorz': [0xFF, 0, 0xFF, 0, 0xFF, 0, 0xFF, 0],
    'dkHorz': [0xFF, 0xFF, 0, 0, 0xFF, 0xFF, 0, 0],
    'vert': [0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80],
    'ltVert': [0x88, 0x88, 0x88, 0x88, 0x88, 0x88, 0x88, 0x88],
    'narVert': [0x55, 0x55, 0x55, 0x55, 0x55, 0x55, 0x55, 0x55],
    'dkVert': [0xCC, 0xCC, 0xCC, 0xCC, 0xCC, 0xCC, 0xCC, 0xCC],
    'dnDiag': [0x80, 0x40, 0x20, 0x10, 0x08, 0x04, 0x02, 0x01],
    'upDiag': [0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x40, 0x80],
    'ltDnDiag': [0x88, 0x44, 0x22, 0x11, 0x88, 0x44, 0x22, 0x11],
    'ltUpDiag': [0x11, 0x22, 0x44, 0x88, 0x11, 0x22, 0x44, 0x88],
    'dkDnDiag': [0xCC, 0x66, 0x33, 0x99, 0xCC, 0x66, 0x33, 0x99],
    'dkUpDiag': [0x33, 0x66, 0xCC, 0x99, 0x33, 0x66, 0xCC, 0x99],
    'wdDnDiag': [0xC1, 0xE0, 0x70, 0x38, 0x1C, 0x0E, 0x07, 0x83],
    'wdUpDiag': [0x83, 0x07, 0x0E, 0x1C, 0x38, 0x70, 0xE0, 0xC1],
    'dashDnDiag': [0, 0, 0x88, 0x44, 0x22, 0x11, 0, 0],
    'dashUpDiag': [0, 0, 0x11, 0x22, 0x44, 0x88, 0, 0],
    'dashHorz': [0xF0, 0, 0, 0, 0x0F, 0, 0, 0],
    'dashVert': [0x80, 0x80, 0x80, 0x80, 0x08, 0x08, 0x08, 0x08],
    'cross': [0xFF, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80],
    'lgGrid': [0xFF, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80],
    'smGrid': [0xFF, 0x88, 0x88, 0x88, 0xFF, 0x88, 0x88, 0x88],
    'dotGrid': [0xAA, 0, 0x80, 0, 0x80, 0, 0x80, 0],
    'diagCross': [0x81, 0x42, 0x24, 0x18, 0x18, 0x24, 0x42, 0x81],
    'openDmnd': [0x82, 0x44, 0x28, 0x10, 0x28, 0x44, 0x82, 0x01],
    'dotDmnd': [0x80, 0, 0x22, 0, 0x08, 0, 0x22, 0],
    'solidDmnd': [0x10, 0x38, 0x7C, 0xFE, 0x7C, 0x38, 0x10, 0],
    'smCheck': [0x99, 0x66, 0x66, 0x99, 0x99, 0x66, 0x66, 0x99],
    'lgCheck': [0xF0, 0xF0, 0xF0, 0xF0, 0x0F, 0x0F, 0x0F, 0x0F],
    'horzBrick': [0xFF, 0x80, 0x80, 0x80, 0xFF, 0x08, 0x08, 0x08],
    'diagBrick': [0x01, 0x02, 0x04, 0x08, 0x18, 0x24, 0x42, 0x81],
    'zigZag': [0x81, 0x42, 0x24, 0x18, 0x81, 0x42, 0x24, 0x18],
    'trellis': [0xFF, 0x66, 0xFF, 0x99, 0xFF, 0x66, 0xFF, 0x99],
    'lgConfetti': [0xB1, 0x30, 0x03, 0x1B, 0xD8, 0xC0, 0x0C, 0x8D],
    'smConfetti': [0x80, 0x08, 0x40, 0x02, 0x10, 0x01, 0x20, 0x04],
    'plaid': [0xAA, 0x55, 0xAA, 0x55, 0xF0, 0xF0, 0xF0, 0xF0],
    'sphere': [0x77, 0x89, 0x8F, 0x8F, 0x77, 0x98, 0xF8, 0xF8],
    'weave': [0x88, 0x54, 0x22, 0x45, 0x88, 0x14, 0x22, 0x51],
    'divot': [0, 0x10, 0x08, 0x10, 0, 0x80, 0x01, 0x80],
    'shingle': [0x03, 0x84, 0x48, 0x30, 0x0C, 0x02, 0x01, 0x01],
    'wave': [0, 0x18, 0x25, 0xC0, 0, 0x18, 0x25, 0xC0],
  };

  /// Satu titik pola selebar 1/96 inci.
  static const _dot = 0.75;

  static int _mix(int a, int b, double t) {
    double lin(int c) {
      final v = c / 255;
      return v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    }

    int ch(int shift) {
      final v = lin((a >> shift) & 0xFF) * (1 - t) + lin((b >> shift) & 0xFF) * t;
      final s = v <= 0.0031308 ? v * 12.92 : 1.055 * math.pow(v, 1 / 2.4) - 0.055;
      return (s * 255).round().clamp(0, 255) << shift;
    }

    return 0xFF000000 | ch(16) | ch(8) | ch(0);
  }

  /// Mengisi garis tepi yang digambar [outline] pada bidang [area].
  static void paint(pw.Context context, DocxFill fill, PdfRect area, void Function() outline) {
    final w = area.width, h = area.height, g = context.canvas;
    if (w <= 0 || h <= 0) return;
    if (fill.pattern case final name?) {
      g.saveContext();
      outline();
      g
        ..clipPath()
        ..drawImage(_tile(context, name, fill, w, h), area.left, area.bottom, w, h)
        ..restoreContext();
      return;
    }
    final (colors, stops) = _ramp(fill.stops);
    if (fill.focus case (final fl, final ft, final fr, final fb)) {
      // Kotak bersarang dari tepi sampai titik fokusnya.
      final x0 = area.left + w * fl, x1 = area.right - w * fr, y0 = area.bottom + h * fb, y1 = area.top - h * ft;
      final n = (math.max(w, h) * 1.5).round().clamp(24, 256);
      g.saveContext();
      outline();
      g.clipPath();
      for (var k = 0; k <= n; k++) {
        final t = 1 - k / n;
        var i = 1;
        while (i < stops.length - 1 && stops[i] < t) {
          i++;
        }
        final gap = stops[i] - stops[i - 1], u = gap <= 0 ? 1.0 : ((t - stops[i - 1]) / gap).clamp(0.0, 1.0);
        final a = colors[i - 1], b = colors[i];
        final l = x0 + (area.left - x0) * t, r = x1 + (area.right - x1) * t;
        final d = y0 + (area.bottom - y0) * t, e = y1 + (area.top - y1) * t;
        g
          ..setFillColor(PdfColor(a.red + (b.red - a.red) * u, a.green + (b.green - a.green) * u, a.blue + (b.blue - a.blue) * u))
          ..drawRect(l, d, math.max(0, r - l), math.max(0, e - d))
          ..fillPath();
      }
      g.restoreContext();
      return;
    }
    outline();
    if (fill.radial) {
      // Pusatnya selalu di tengah, sampai ke pojok bentuk.
      final reach = math.sqrt(w * w + h * h) / 2 / math.min(w, h);
      pw.RadialGradient(colors: colors, stops: stops, radius: reach).paint(context, area);
      return;
    }
    final a = fill.angle * math.pi / 180;
    var c = math.cos(a), s = math.sin(a);
    if (fill.scaled) {
      // Arahnya ikut tertarik bersama perbandingan sisi bentuk.
      final len = math.sqrt(c * c * h * h + s * s * w * w);
      (c, s) = (c * h / len, s * w / len);
    }
    final half = (w * c.abs() + h * s.abs()) / 2;
    final x = half * c / (w / 2), y = half * s / (h / 2);
    pw.LinearGradient(begin: pw.Alignment(-x, y), end: pw.Alignment(x, -y), colors: colors, stops: stops)
        .paint(context, area);
  }

  /// Lengkung peralihan dua warna di Word (hitam ke putih, tiap 8/255).
  static const _bell = [
    0, 28, 42, 53, 63, 74, 84, 95, 106, 116, 127, 138, 148, 158, 168, 177, //
    187, 195, 203, 211, 217, 224, 229, 234, 238, 242, 245, 248, 250, 252, 253, 254, 255,
  ];

  /// Warna dan letak titik gradien seperti yang dihasilkan Word: dua warna
  /// berpindah halus di cahaya linear, selebihnya dicampur lurus.
  static (List<PdfColor>, List<double>) _ramp(List<(double, int)> stops) {
    final pair = stops.length == 2 && stops.first.$1 <= 0 && stops.last.$1 >= 1;
    final mirrored =
        stops.length == 3 && stops.first.$1 <= 0 && stops.last.$1 >= 1 && stops.first.$2 == stops.last.$2;
    if (!pair && !mirrored) {
      return ([for (final (_, c) in stops) PdfColor.fromInt(c)], [for (final (at, _) in stops) at]);
    }
    final a = stops[0].$2, b = stops[1].$2;
    final half = [
      for (final v in _bell)
        PdfColor.fromInt(_mix(a, b, v <= 10 ? v / 255 / 12.92 : math.pow((v / 255 + 0.055) / 1.055, 2.4).toDouble())),
    ];
    final at = [for (var i = 0; i < _bell.length; i++) math.min(1.0, i * 8 / 255)];
    if (pair) return (half, at);
    return (
      [...half, ...half.reversed.skip(1)],
      [for (final t in at) t / 2, for (final t in at.reversed.skip(1)) 1 - t / 2],
    );
  }

  static PdfImage _tile(pw.Context context, String name, DocxFill fill, double w, double h) {
    final rows = _patterns[name] ?? _patterns['pct50']!;
    final cols = (w / _dot).round().clamp(1, 1600), lines = (h / _dot).round().clamp(1, 1600);
    final rgb = Uint8List(cols * lines * 3);
    for (var y = 0, at = 0; y < lines; y++) {
      for (var x = 0; x < cols; x++, at += 3) {
        final c = rows[y & 7] & (0x80 >> (x & 7)) != 0 ? fill.front : fill.back;
        rgb[at] = c >> 16 & 0xFF;
        rgb[at + 1] = c >> 8 & 0xFF;
        rgb[at + 2] = c & 0xFF;
      }
    }
    final picture = img.Image.fromBytes(width: cols, height: lines, bytes: rgb.buffer, numChannels: 3);
    return pw.MemoryImage(img.encodePng(picture)).resolve(context, PdfPoint(w, h));
  }

  /// Bayangan kabur: lapisan tipis yang makin menyempit, dengan tepi bentuk di
  /// tengah kaburnya. [outline] mengisi bentuk yang dilebarkan sekian point.
  static void shadow(PdfGraphics g, DocxShadow s, void Function(double grow) outline) {
    final layers = s.blur < 0.5 ? 1 : 14;
    g
      ..saveContext()
      ..setFillColor(PdfColor.fromInt(s.color));
    var covered = 0.0;
    for (var k = 0; k < layers; k++) {
      // Kepekatan naik mulus dari tepi luar ke dalam.
      final t = (k + 1) / layers, level = s.opacity * t * t * (3 - 2 * t);
      final alpha = ((level - covered) / (1 - math.min(0.999, covered))).clamp(0.0, 1.0);
      covered = level;
      g.setGraphicState(PdfGraphicState(opacity: alpha));
      outline(layers == 1 ? 0 : s.blur * (0.5 - (k + 0.5) / layers));
    }
    g.restoreContext();
  }
}
