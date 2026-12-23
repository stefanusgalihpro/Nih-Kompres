import 'dart:math' as math;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Simbol yang tidak ada di font bawaan aplikasi: butir daftar, kotak centang,
/// dan simbol Wingdings. Bentuknya digambar sendiri; hanya ukurannya (lebar
/// langkah dan kotak tinta, per 1 pt) yang mengikuti font di Word.
class DocxSymbol {
  final String shape;
  final double advance, left, bottom, right, top;
  const DocxSymbol(this.shape, this.advance, this.left, this.bottom, this.right, this.top);

  static const _wingdings = {
    0x6C: DocxSymbol('disc', 0.747, 0.084, 0.072, 0.663, 0.650),
    0x6D: DocxSymbol('ring', 0.953, 0.084, 0, 0.807, 0.723),
    0x6E: DocxSymbol('square', 0.747, 0.084, 0.072, 0.663, 0.650),
    0x6F: DocxSymbol('box', 0.891, 0.084, 0, 0.807, 0.723),
    0x70: DocxSymbol('box', 0.891, 0.084, 0, 0.807, 0.723),
    0x71: DocxSymbol('box', 0.891, 0.084, 0, 0.807, 0.723),
    0x72: DocxSymbol('box', 0.891, 0.084, 0, 0.807, 0.723),
    0x73: DocxSymbol('diamond', 0.458, 0.084, 0.157, 0.374, 0.566),
    0x74: DocxSymbol('diamond', 0.747, 0.084, -0.047, 0.663, 0.771),
    0x75: DocxSymbol('diamond', 0.986, 0.084, -0.047, 0.902, 0.771),
    0x76: DocxSymbol('diamonds', 0.891, 0.084, 0, 0.807, 0.723),
    0x77: DocxSymbol('diamond', 0.578, 0.084, 0.157, 0.493, 0.566),
    0x9F: DocxSymbol('disc', 0.458, 0.084, 0.217, 0.374, 0.506),
    0xA1: DocxSymbol('ring', 0.891, 0.084, 0, 0.807, 0.723),
    0xA7: DocxSymbol('square', 0.458, 0.084, 0.217, 0.374, 0.506),
    0xA8: DocxSymbol('box', 0.891, 0.084, 0, 0.807, 0.723),
    0xAB: DocxSymbol('star', 0.891, 0.102, 0.069, 0.789, 0.723),
    0xD8: DocxSymbol('pointer', 0.794, 0.084, 0, 0.710, 0.723),
    0xDF: DocxSymbol('left', 0.979, 0.084, 0, 0.896, 0.723),
    0xE0: DocxSymbol('right', 0.979, 0.084, 0, 0.896, 0.723),
    0xE1: DocxSymbol('up', 0.891, 0.084, -0.088, 0.807, 0.723),
    0xE2: DocxSymbol('down', 0.891, 0.084, 0, 0.807, 0.811),
    0xE8: DocxSymbol('right', 1.067, 0.084, 0, 0.983, 0.723),
    0xF0: DocxSymbol('hollow', 0.891, 0.084, 0.052, 0.807, 0.670),
    0xFB: DocxSymbol('cross', 0.635, 0.072, 0.144, 0.563, 0.599),
    0xFC: DocxSymbol('check', 0.786, 0.072, 0.123, 0.750, 0.766),
    0xFD: DocxSymbol('boxCross', 0.892, 0.084, 0, 0.807, 0.723),
    0xFE: DocxSymbol('boxCheck', 0.892, 0.084, 0, 0.807, 0.723),
  };

  /// Kotak centang isian Word memakai MS Gothic.
  static const _gothic = {
    0x2610: DocxSymbol('box', 1, 0.133, 0, 0.871, 0.734),
    0x2611: DocxSymbol('boxCheck', 1, 0.133, 0, 0.871, 0.734),
    0x2612: DocxSymbol('boxCross', 1, 0.133, -0.012, 0.867, 0.723),
  };

  static const _unicode = {
    0x2610: DocxSymbol('box', 0.861, 0.081, 0, 0.781, 0.700),
    0x2611: DocxSymbol('boxCheck', 0.861, 0.081, 0, 0.781, 0.700),
    0x2612: DocxSymbol('boxCross', 0.861, 0.081, 0, 0.781, 0.700),
    0x2713: DocxSymbol('check', 0.749, 0.046, -0.005, 0.703, 0.740),
    0x2714: DocxSymbol('check', 0.801, 0.046, -0.012, 0.755, 0.740),
    0x2717: DocxSymbol('cross', 0.817, 0.116, -0.111, 0.704, 0.740),
    0x2718: DocxSymbol('cross', 0.817, 0.079, -0.140, 0.712, 0.740),
    0x2605: DocxSymbol('star', 0.833, 0.049, 0, 0.784, 0.700),
    0x2606: DocxSymbol('starLine', 0.833, 0.049, 0, 0.784, 0.700),
    0x25A0: DocxSymbol('square', 0.861, 0.081, 0, 0.781, 0.700),
    0x25A1: DocxSymbol('box', 0.861, 0.081, 0, 0.781, 0.700),
    0x25AA: DocxSymbol('square', 0.861, 0.321, 0.241, 0.540, 0.459),
    0x25CF: DocxSymbol('disc', 0.861, 0.068, -0.012, 0.793, 0.712),
    0x25CB: DocxSymbol('ring', 0.861, 0.068, -0.012, 0.793, 0.712),
    0x25C6: DocxSymbol('diamond', 0.861, 0.081, 0, 0.781, 0.700),
    0x2756: DocxSymbol('diamonds', 0.888, 0.082, -0.013, 0.806, 0.711),
    0x27A2: DocxSymbol('pointer', 0.960, 0.073, 0.114, 0.887, 0.586),
    0x2190: DocxSymbol('left', 0.863, 0.073, 0.129, 0.750, 0.455),
    0x2191: DocxSymbol('up', 0.472, 0.073, -0.006, 0.399, 0.671),
    0x2192: DocxSymbol('right', 0.863, 0.113, 0.129, 0.790, 0.455),
    0x2193: DocxSymbol('down', 0.472, 0.073, -0.005, 0.399, 0.672),
  };

  static const _bullet = DocxSymbol('disc', 0.460, 0, 0.103, 0.357, 0.460);

  /// Simbol untuk huruf [rune] pada font [family]. [known]: hurufnya ada di
  /// font yang dipakai, jadi hanya font simbol yang digambar sendiri.
  static DocxSymbol? find(String family, int rune, {required bool known}) {
    final fam = family.toLowerCase();
    if (fam == 'symbol') return rune == 0x2022 || rune == 0xF0B7 || rune == 0xB7 ? _bullet : null;
    if (fam.startsWith('wingdings') || rune >= 0xF020 && rune <= 0xF0FF) {
      if (rune == 0x20 || rune == 0xF020) return null;
      final code = rune >= 0xF000 && rune <= 0xF0FF ? rune - 0xF000 : rune;
      return (fam == 'wingdings' ? _wingdings[code] : null) ?? _unicode[rune] ?? _wingdings[0x9F];
    }
    if (known) return null;
    return (fam.contains('gothic') ? _gothic[rune] : null) ?? _unicode[rune];
  }

  /// Huruf Unicode untuk kode font Symbol (huruf Yunani dan tanda hitung).
  static String fromSymbolFont(int code) {
    const upper = 'ΑΒΧΔΕΦΓΗΙϑΚΛΜΝΟΠΘΡΣΤΥςΩΞΨΖ', lower = 'αβχδεφγηιϕκλμνοπθρστυϖωξψζ';
    final c = code >= 0xF000 ? code - 0xF000 : code;
    if (c >= 0x41 && c <= 0x5A) return upper[c - 0x41];
    if (c >= 0x61 && c <= 0x7A) return lower[c - 0x61];
    const other = {
      0x22: 0x2200, 0x24: 0x2203, 0x27: 0x220B, 0x40: 0x2245, 0x5E: 0x22A5, 0xA3: 0x2264, 0xA5: 0x221E, //
      0xA6: 0x192, 0xAB: 0x2194, 0xAC: 0x2190, 0xAD: 0x2191, 0xAE: 0x2192, 0xAF: 0x2193, 0xB0: 0xB0, 0xB1: 0xB1,
      0xB3: 0x2265, 0xB4: 0xD7, 0xB5: 0x221D, 0xB6: 0x2202, 0xB7: 0x2022, 0xB8: 0xF7, 0xB9: 0x2260, 0xBA: 0x2261,
      0xBB: 0x2248, 0xBC: 0x2026, 0xC5: 0x2295, 0xC6: 0x2205, 0xC7: 0x2229, 0xC8: 0x222A, 0xCC: 0x2282, 0xCD: 0x2286,
      0xCE: 0x2208, 0xCF: 0x2209, 0xD0: 0x2220, 0xD1: 0x2207, 0xD2: 0xAE, 0xD3: 0xA9, 0xD5: 0x220F, 0xD6: 0x221A,
      0xD7: 0x22C5, 0xD8: 0xAC, 0xD9: 0x2227, 0xDA: 0x2228, 0xDB: 0x21D4, 0xDC: 0x21D0, 0xDE: 0x21D2, 0xE5: 0x2211,
      0xF2: 0x222B,
    };
    return String.fromCharCode(other[c] ?? (c < 0x7F ? c : 0x2022));
  }
}

/// Satu simbol di dalam baris teks.
class DocxSymbolWidget extends pw.Widget {
  final DocxSymbol symbol;
  final double size;
  final PdfColor color;
  /// Tinggi baris font aslinya di atas dan di bawah garis dasar, em.
  final (double, double)? line;
  DocxSymbolWidget(this.symbol, this.size, this.color, [this.line]);

  /// Font simbol yang ditulis langsung di dokumen meninggikan barisnya.
  static (double, double)? lineOf(String family) => switch (family.toLowerCase()) {
        'segoe ui symbol' => (1.079, 0.251),
        'ms gothic' || 'ms mincho' => (1.009, 0.291),
        _ => null,
      };

  /// Letak bawah widget terhadap garis dasar teks.
  double get baseline => math.min(-(line?.$2 ?? 0), symbol.bottom) * size;

  @override
  void layout(pw.Context context, pw.BoxConstraints constraints, {bool parentUsesSize = false}) {
    box = PdfRect(0, 0, symbol.advance * size, math.max(line?.$1 ?? 0, symbol.top) * size - baseline);
  }

  @override
  void paint(pw.Context context) {
    super.paint(context);
    final g = context.canvas, s = symbol;
    final x0 = box!.left + s.left * size, y0 = box!.bottom - baseline + s.bottom * size;
    final w = (s.right - s.left) * size, h = (s.top - s.bottom) * size;
    void path(List<double> p, {bool close = true}) {
      for (var i = 0; i < p.length; i += 2) {
        final x = x0 + p[i] * w, y = y0 + p[i + 1] * h;
        i == 0 ? g.moveTo(x, y) : g.lineTo(x, y);
      }
      if (close) g.closePath();
    }

    void fill(List<double> p) {
      path(p);
      g.fillPath();
    }

    void stroke(List<double> p, {bool close = false}) {
      path(p, close: close);
      g.strokePath();
    }

    g
      ..saveContext()
      ..setFillColor(color)
      ..setStrokeColor(color);
    final pen = 0.055 * size;
    g.setLineWidth(pen);
    final ix = pen / 2 / w, iy = pen / 2 / h;
    void frame() => stroke([ix, iy, 1 - ix, iy, 1 - ix, 1 - iy, ix, 1 - iy], close: true);
    const check = [0.0, 0.42, 0.10, 0.50, 0.30, 0.22, 0.92, 1.0, 1.0, 0.94, 0.34, 0.0, 0.26, 0.0];
    List<double> star() => [
          for (var k = 0; k < 10; k++) ...[
            0.5 + 0.5257 * (k.isEven ? 1 : 0.381966) * math.sin(k * math.pi / 5),
            0.4472 + 0.5528 * (k.isEven ? 1 : 0.381966) * math.cos(k * math.pi / 5),
          ],
        ];
    switch (s.shape) {
      case 'disc':
        g
          ..drawEllipse(x0 + w / 2, y0 + h / 2, w / 2, h / 2)
          ..fillPath();
      case 'ring':
        g
          ..drawEllipse(x0 + w / 2, y0 + h / 2, (w - pen) / 2, (h - pen) / 2)
          ..strokePath();
      case 'square':
        fill([0, 0, 1, 0, 1, 1, 0, 1]);
      case 'box':
        frame();
      case 'boxCheck':
        frame();
        fill([for (final (i, v) in check.indexed) i.isEven ? 0.17 + v * 0.66 : 0.2 + v * 0.62]);
      case 'boxCross':
        frame();
        stroke([0.2, 0.2, 0.8, 0.8]);
        stroke([0.2, 0.8, 0.8, 0.2]);
      case 'check':
        fill(check);
      case 'cross':
        g.setLineWidth(pen * 1.6);
        stroke([0.06, 0.06, 0.94, 0.94]);
        stroke([0.06, 0.94, 0.94, 0.06]);
      case 'diamond':
        fill([0.5, 0, 1, 0.5, 0.5, 1, 0, 0.5]);
      case 'diamonds':
        for (final (cx, cy) in const [(0.5, 0.79), (0.21, 0.5), (0.79, 0.5), (0.5, 0.21)]) {
          fill([cx, cy - 0.21, cx + 0.21, cy, cx, cy + 0.21, cx - 0.21, cy]);
        }
      case 'star':
        fill(star());
      case 'starLine':
        stroke(star(), close: true);
      case 'pointer':
        // Setengah atas berongga, setengah bawah terisi.
        g.setLineWidth(pen * 0.7);
        fill([0, 0.06, 1, 0.5, 0.34, 0.5]);
        stroke([0.04, 0.9, 0.95, 0.5, 0.34, 0.5], close: true);
      case 'hollow':
        stroke([0.03, 0.3, 0.55, 0.3, 0.55, 0.06, 0.97, 0.5, 0.55, 0.94, 0.55, 0.7, 0.03, 0.7], close: true);
      case 'left' || 'right' || 'up' || 'down':
        final across = s.shape == 'left' || s.shape == 'right';
        // Panah memakai bujur sangkar di tengah kotaknya.
        final flip = s.shape == 'left' || s.shape == 'down';
        final long = across ? w : h, wide = across ? h : w, tip = math.min(0.45 * long, 0.5 * wide);
        (double, double) at(double along, double side) {
          final a = flip ? long - along : along;
          return across ? (x0 + a, y0 + h / 2 + side) : (x0 + w / 2 + side, y0 + a);
        }

        g.setLineWidth(pen * 1.3);
        for (final pts in [
          [at(0, 0), at(long - pen, 0)],
          [at(long - tip, tip * 0.75), at(long - pen * 0.6, 0), at(long - tip, -tip * 0.75)],
        ]) {
          for (final (i, (x, y)) in pts.indexed) {
            i == 0 ? g.moveTo(x, y) : g.lineTo(x, y);
          }
          g.strokePath();
        }
    }
    g.restoreContext();
  }
}

/// Ruang kosong di awal baris; boleh negatif untuk baris pertama yang
/// menjorok ke luar (daftar pustaka).
class DocxShift extends pw.Widget {
  final double width;
  final double height;
  DocxShift(this.width, [this.height = 1]);

  @override
  void layout(pw.Context context, pw.BoxConstraints constraints, {bool parentUsesSize = false}) {
    box = PdfRect(0, 0, width, height);
  }
}
