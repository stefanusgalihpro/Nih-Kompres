import 'dart:math' as math;
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'docx_font_shape_data.dart';

typedef _Point = ({double x, double y, bool on});
typedef _Box = (double left, double bottom, double right, double top);
typedef _Fit = ({double sx, double dx, double sy, double dy, double advance, double scaleAdvance});

/// Menyesuaikan font pengganti dengan font asli dokumen: tiap huruf ditarik ke
/// kotak tinta aslinya dan tebal batangnya disamakan. Hasilnya font baru yang
/// hanya dipakai di dalam PDF.
class DocxFontShape {
  static const _digits = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+-';

  /// Font pengganti yang bentuknya paling mirip untuk tiap keluarga.
  static const bases = {
    'arial narrow': 'libsans',
    'book antiqua': 'libserif',
    'bookman old style': 'caladea',
    'calibri light': 'carlito',
    'cambria': 'caladea',
    'cambria math': 'caladea',
    'candara': 'carlito',
    'century': 'caladea',
    'comic sans ms': 'carlito',
    'consolas': 'libmono',
    'constantia': 'libserif',
    'corbel': 'carlito',
    'garamond': 'libserif',
    'georgia': 'caladea',
    'impact': 'libsans',
    'microsoft sans serif': 'libsans',
    'palatino linotype': 'libserif',
    'segoe ui': 'carlito',
    'segoe ui light': 'carlito',
    'tahoma': 'carlito',
    'trebuchet ms': 'carlito',
    'verdana': 'carlito',
  };

  /// Gaya yang benar-benar dimiliki [family] untuk [suffix] ('r', 'b', 'i',
  /// 'bi'): Calibri Light tidak punya tebal, Tahoma tidak punya miring.
  static String style(String family, String suffix) {
    if (family == 'cambria math') family = 'cambria';
    if (!docxShapeData.containsKey('$family/r') || docxShapeData.containsKey('$family/$suffix')) return suffix;
    if (suffix == 'bi') {
      for (final s in const ['b', 'i']) {
        if (docxShapeData.containsKey('$family/$s')) return s;
      }
    }
    return 'r';
  }

  final TtfParser _font;
  final ByteData _d;
  final int _glyf, _loca, _hmtx, _metrics;
  final bool _long;
  DocxFontShape._(this._font)
      : _d = _font.bytes,
        _glyf = _font.tableOffsets['glyf']!,
        _loca = _font.tableOffsets['loca']!,
        _hmtx = _font.tableOffsets['hmtx']!,
        _metrics = _font.bytes.getUint16(_font.tableOffsets['hhea']! + 34),
        _long = _font.bytes.getInt16(_font.tableOffsets['head']! + 50) == 1;

  /// Font yang sudah disesuaikan, atau null bila [family] tidak dikenal.
  /// [advance] memberi lebar huruf aslinya (em); [slant] memiringkan
  /// dan [embolden] menebalkan hasilnya.
  static ByteData? build(TtfParser base, String family, String suffix, double? Function(int rune) advance,
      {bool slant = false, bool embolden = false}) {
    final row = docxShapeData['$family/$suffix'];
    if (row == null) return null;
    return DocxFontShape._(base)._build(row, advance, slant, embolden);
  }

  /// Font yang sama dengan huruf dimiringkan atau ditebalkan.
  static ByteData restyle(TtfParser font, {bool slant = false, bool embolden = false}) {
    final shape = DocxFontShape._(font);
    final extra = embolden ? font.unitsPerEm / 64 : 0.0;
    const same = (sx: 1.0, dx: 0.0, sy: 1.0, dy: 0.0, advance: 0.0, scaleAdvance: 1.0);
    return shape._write((g) => same, shape._advance, (_) => (extra, extra), slant);
  }

  ByteData _build(String row, double? Function(int) advance, bool slant, bool embolden) {
    final em = _font.unitsPerEm.toDouble();
    var at = 0;
    double next() {
      final v = _digits.indexOf(row[at]) * 64 + _digits.indexOf(row[at + 1]) - 1200;
      at += 2;
      return v * em / 2048;
    }

    final extra = embolden ? em / 32 : 0.0;
    final stemX = next() + extra, stemY = next() + extra;
    final (ownX, ownY) = _stems();
    final fits = <int, _Fit>{};
    var sumX = 0.0, sumY = 0.0, sumA = 0.0;
    var letters = 0;
    for (var k = 0; k < 94 + docxShapeExtra.length; k++) {
      final rune = k < 94 ? 33 + k : docxShapeExtra[k - 94];
      final box = (next(), next(), next(), next());
      final g = _font.charToGlyphIndexMap[rune] ?? 0;
      if (g == 0 || fits.containsKey(g) || box.$3 <= box.$1) continue;
      final own = _bounds(_outline(g));
      if (own == null) continue;
      double scale(double want, double have) => have < em * 0.01 ? 1 : (want / have).clamp(0.3, 3.0).toDouble();
      final sx = scale(box.$3 - box.$1, own.$3 - own.$1), sy = scale(box.$4 - box.$2, own.$4 - own.$2);
      final a = _advance(g), want = (advance(rune) ?? a / em) * em;
      fits[g] = (
        sx: sx,
        dx: box.$1 - own.$1 * sx,
        sy: sy,
        dy: box.$2 - own.$2 * sy,
        advance: want,
        scaleAdvance: a <= 0 ? 1 : want / a,
      );
      if (rune >= 97 && rune <= 122) {
        sumX += sx;
        sumY += sy;
        sumA += a <= 0 ? 1 : want / a;
        letters++;
      }
    }
    if (letters == 0) return _d;
    // Huruf lain (aksen, Yunani, simbol) memakai perbandingan rata-rata.
    final meanX = sumX / letters, meanY = sumY / letters, meanA = sumA / letters;

    final space = _font.charToGlyphIndexMap[32], blank = advance(32);
    _Fit fitOf(int g) =>
        fits[g] ??
        fits[_firstPart(g)] ??
        (sx: meanX, dx: 0.0, sy: meanY, dy: 0.0, advance: 0, scaleAdvance: meanA);
    return _write(
      fitOf,
      (g) => g == space && blank != null ? blank * em : fits[g]?.advance ?? _advance(g) * fitOf(g).scaleAdvance,
      (f) => ((stemX - ownX * f.sx) / 2, (stemY - ownY * f.sy) / 2),
      slant,
    );
  }

  /// Menulis semua huruf dengan ukuran, lebar, dan tebal yang baru.
  ByteData _write(
    _Fit Function(int glyph) fitOf,
    double Function(int glyph) widthOf,
    (double, double) Function(_Fit fit) weightOf,
    bool slant,
  ) {
    final em = _font.unitsPerEm.toDouble(), count = _font.numGlyphs;
    final glyphs = BytesBuilder();
    final loca = ByteData((count + 1) * 4), hmtx = ByteData(count * 4);
    var points = 0, contours = 0;
    for (var g = 0; g < count; g++) {
      loca.setUint32(g * 4, glyphs.length);
      final lines = _outline(g);
      var left = 0;
      if (lines.isNotEmpty) {
        final fit = fitOf(g);
        final (dx, dy) = weightOf(fit);
        final bold = _weight(
          [
            for (final c in lines)
              [for (final p in c) (x: p.x * fit.sx + fit.dx, y: p.y * fit.sy + fit.dy, on: p.on)],
          ],
          dx.clamp(-em * 0.05, em * 0.08).toDouble(),
          dy.clamp(-em * 0.05, em * 0.08).toDouble(),
        );
        final (data, x, n) = _encode(!slant
            ? bold
            : [
                for (final c in bold) [for (final p in c) (x: p.x + p.y * 0.33, y: p.y, on: p.on)],
              ]);
        glyphs.add(data);
        left = x;
        points = math.max(points, n);
        contours = math.max(contours, lines.length);
      }
      hmtx
        ..setUint16(g * 4, widthOf(g).round().clamp(0, 65535))
        ..setInt16(g * 4 + 2, left);
    }
    loca.setUint32(count * 4, glyphs.length);
    return _assemble(glyphs.takeBytes(), loca, hmtx, count, points, contours);
  }

  /// Tebal batang tegak ("l") dan batang datar ("H") font pengganti.
  (double, double) _stems() {
    double inner(int rune, bool upright) {
      final lines = [
        for (final c in _outline(_font.charToGlyphIndexMap[rune] ?? 0))
          [for (final p in c) upright ? p : (x: p.y, y: -p.x, on: p.on)],
      ];
      final box = _bounds(lines);
      if (box == null) return 0;
      final y = (box.$2 + box.$4) / 2, cuts = <double>[];
      for (final c in lines) {
        for (var i = 0; i < c.length; i++) {
          final a = c[i], b = c[(i + 1) % c.length];
          if ((a.y <= y) != (b.y <= y)) cuts.add(a.x + (y - a.y) / (b.y - a.y) * (b.x - a.x));
        }
      }
      cuts.sort();
      var best = double.infinity;
      for (var i = 0; i + 1 < cuts.length; i += 2) {
        best = math.min(best, cuts[i + 1] - cuts[i]);
      }
      return best.isFinite ? best : 0;
    }

    return (inner(0x6C, true), inner(0x48, false));
  }

  double _advance(int g) => _d.getUint16(_hmtx + math.min(g, _metrics - 1) * 4).toDouble();

  int? _record(int g) {
    if (g < 0 || g >= _font.numGlyphs) return null;
    final a = _long ? _d.getUint32(_loca + g * 4) : _d.getUint16(_loca + g * 2) * 2;
    final b = _long ? _d.getUint32(_loca + g * 4 + 4) : _d.getUint16(_loca + g * 2 + 2) * 2;
    return b <= a ? null : _glyf + a;
  }

  /// Huruf dasar dari huruf gabungan ("e" untuk "é").
  int? _firstPart(int g) {
    final o = _record(g);
    return o == null || _d.getInt16(o) >= 0 ? null : _d.getUint16(o + 12);
  }

  List<List<_Point>> _outline(int g, [int depth = 0]) {
    final o = _record(g);
    if (o == null || depth > 5) return const [];
    final n = _d.getInt16(o);
    var p = o + 10;
    if (n < 0) {
      final out = <List<_Point>>[];
      while (true) {
        final f = _d.getUint16(p), part = _d.getUint16(p + 2);
        p += 4;
        double dx, dy;
        if (f & 1 != 0) {
          dx = _d.getInt16(p).toDouble();
          dy = _d.getInt16(p + 2).toDouble();
          p += 4;
        } else {
          dx = _d.getInt8(p).toDouble();
          dy = _d.getInt8(p + 1).toDouble();
          p += 2;
        }
        double q() {
          p += 2;
          return _d.getInt16(p - 2) / 16384;
        }

        var a = 1.0, b = 0.0, c = 0.0, e = 1.0;
        if (f & 8 != 0) {
          a = e = q();
        } else if (f & 0x40 != 0) {
          a = q();
          e = q();
        } else if (f & 0x80 != 0) {
          a = q();
          b = q();
          c = q();
          e = q();
        }
        for (final line in _outline(part, depth + 1)) {
          out.add([for (final s in line) (x: a * s.x + c * s.y + dx, y: b * s.x + e * s.y + dy, on: s.on)]);
        }
        if (f & 0x20 == 0) return out;
      }
    }
    final ends = [for (var i = 0; i < n; i++) _d.getUint16(p + 2 * i)];
    p += 2 * n;
    p += 2 + _d.getUint16(p);
    final total = ends.isEmpty ? 0 : ends.last + 1;
    final flags = <int>[];
    while (flags.length < total) {
      final f = _d.getUint8(p++);
      flags.add(f);
      if (f & 8 != 0) {
        for (var r = _d.getUint8(p++); r > 0; r--) {
          flags.add(f);
        }
      }
    }
    List<double> read(int short, int same) {
      var v = 0;
      return [
        for (var i = 0; i < total; i++)
          () {
            final f = flags[i];
            if (f & short != 0) {
              final d = _d.getUint8(p++);
              v += f & same != 0 ? d : -d;
            } else if (f & same == 0) {
              v += _d.getInt16(p);
              p += 2;
            }
            return v.toDouble();
          }(),
      ];
    }

    final xs = read(2, 16), ys = read(4, 32);
    final out = <List<_Point>>[];
    var from = 0;
    for (final e in ends) {
      out.add([for (var i = from; i <= e; i++) (x: xs[i], y: ys[i], on: flags[i] & 1 != 0)]);
      from = e + 1;
    }
    return out;
  }

  /// Kotak tinta sebenarnya: lengkung bisa tidak menyentuh titik kendalinya.
  static _Box? _bounds(List<List<_Point>> lines) {
    var l = double.infinity, b = double.infinity, r = -double.infinity, t = -double.infinity;
    void add(double x, double y) {
      l = math.min(l, x);
      r = math.max(r, x);
      b = math.min(b, y);
      t = math.max(t, y);
    }

    for (final c in lines) {
      if (c.length < 2) continue;
      for (var i = 0; i < c.length; i++) {
        final p = c[i];
        if (p.on) {
          add(p.x, p.y);
          continue;
        }
        final a = c[(i - 1 + c.length) % c.length], z = c[(i + 1) % c.length];
        final sx = a.on ? a.x : (a.x + p.x) / 2, sy = a.on ? a.y : (a.y + p.y) / 2;
        final ex = z.on ? z.x : (z.x + p.x) / 2, ey = z.on ? z.y : (z.y + p.y) / 2;
        for (final k in const [0.25, 0.5, 0.75, 1.0]) {
          final m = 1 - k;
          add(m * m * sx + 2 * m * k * p.x + k * k * ex, m * m * sy + 2 * m * k * p.y + k * k * ey);
        }
      }
    }
    return l.isFinite ? (l, b, r, t) : null;
  }

  /// Menebalkan atau menipiskan garis huruf sebesar [dx], [dy] di tiap sisi
  /// tanpa mengubah kotak tintanya.
  static List<List<_Point>> _weight(List<List<_Point>> lines, double dx, double dy) {
    final before = _bounds(lines);
    if (before == null) return lines;
    // Huruf yang sangat kecil (titik, koma) tidak ditipiskan sampai hilang.
    final room = math.min(before.$3 - before.$1, before.$4 - before.$2) / 6;
    dx = dx.clamp(-room, room).toDouble();
    dy = dy.clamp(-room, room).toDouble();
    if (dx.abs() < 1 && dy.abs() < 1) return lines;
    final out = [
      for (final c in lines)
        [
          for (var i = 0; i < c.length; i++)
            () {
              final p = c[i], n = c.length;
              (double, double)? way(_Point a, _Point b) {
                final x = b.x - a.x, y = b.y - a.y, l = math.sqrt(x * x + y * y);
                return l < 0.5 ? null : (x / l, y / l);
              }

              (double, double)? u, v;
              for (var k = 1; k < n && u == null; k++) {
                u = way(c[(i - k + n) % n], p);
              }
              for (var k = 1; k < n && v == null; k++) {
                v = way(p, c[(i + k) % n]);
              }
              if (u == null || v == null) return p;
              final k = math.max(0.5, 1 + u.$1 * v.$1 + u.$2 * v.$2);
              return (x: p.x - (u.$2 + v.$2) / k * dx, y: p.y + (u.$1 + v.$1) / k * dy, on: p.on);
            }(),
        ],
    ];
    final after = _bounds(out);
    if (after == null) return lines;
    final sx = after.$3 - after.$1 < 1 ? 1.0 : (before.$3 - before.$1) / (after.$3 - after.$1);
    final sy = after.$4 - after.$2 < 1 ? 1.0 : (before.$4 - before.$2) / (after.$4 - after.$2);
    return [
      for (final c in out)
        [
          for (final p in c)
            (x: before.$1 + (p.x - after.$1) * sx, y: before.$2 + (p.y - after.$2) * sy, on: p.on),
        ],
    ];
  }

  static (Uint8List, int, int) _encode(List<List<_Point>> lines) {
    final total = lines.fold(0, (s, c) => s + c.length);
    final size = 10 + lines.length * 2 + 2 + total * 5;
    final out = ByteData((size + 3) & ~3);
    var l = 32767, b = 32767, r = -32768, t = -32768;
    var p = 10, end = -1;
    for (final c in lines) {
      end += c.length;
      out.setUint16(p, end);
      p += 2;
    }
    p += 2; // tanpa instruksi
    var fx = p + total, fy = fx + total * 2;
    var px = 0, py = 0;
    for (final c in lines) {
      for (final q in c) {
        final x = q.x.round().clamp(-16000, 16000), y = q.y.round().clamp(-16000, 16000);
        out
          ..setUint8(p++, q.on ? 1 : 0)
          ..setInt16(fx, x - px)
          ..setInt16(fy, y - py);
        fx += 2;
        fy += 2;
        px = x;
        py = y;
        l = math.min(l, x);
        r = math.max(r, x);
        b = math.min(b, y);
        t = math.max(t, y);
      }
    }
    out
      ..setInt16(0, lines.length)
      ..setInt16(2, l)
      ..setInt16(4, b)
      ..setInt16(6, r)
      ..setInt16(8, t);
    return (out.buffer.asUint8List(), l, total);
  }

  /// Berkas font baru: isi lama, dengan tabel yang berubah ditambahkan di ujung.
  ByteData _assemble(Uint8List glyf, ByteData loca, ByteData hmtx, int count, int points, int contours) {
    final old = _d.buffer.asUint8List(_d.offsetInBytes, _d.lengthInBytes);
    int pad(int n) => (n + 3) & ~3;
    final start = pad(old.length);
    final out = Uint8List(start + pad(glyf.length) + loca.lengthInBytes + hmtx.lengthInBytes)..setAll(0, old);
    final d = ByteData.sublistView(out);
    final tables = {
      'glyf': (start, glyf),
      'loca': (start + pad(glyf.length), loca.buffer.asUint8List()),
      'hmtx': (start + pad(glyf.length) + loca.lengthInBytes, hmtx.buffer.asUint8List()),
    };
    for (var i = 0; i < d.getUint16(4); i++) {
      final e = 12 + i * 16;
      if (tables[String.fromCharCodes(out, e, e + 4)] case (final at, final data)?) {
        out.setAll(at, data);
        d
          ..setUint32(e + 8, at)
          ..setUint32(e + 12, data.length);
      }
    }
    d
      ..setInt16(_font.tableOffsets['head']! + 50, 1)
      ..setUint16(_font.tableOffsets['hhea']! + 34, count);
    final maxp = _font.tableOffsets['maxp']!;
    d
      ..setUint16(maxp + 6, math.max(points, d.getUint16(maxp + 6)))
      ..setUint16(maxp + 8, math.max(contours, d.getUint16(maxp + 8)));
    return d;
  }
}
