import 'dart:math' as math;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'docx_math_metrics.dart';
import 'docx_shapes.dart';

/// Pohon rumus matematika (OMML) dari dokumen Word.
sealed class MathNode {
  const MathNode();
}

/// Beberapa bagian berurutan.
class MathRow extends MathNode {
  final List<MathNode> items;
  const MathRow(this.items);
}

/// Huruf, angka, dan tanda.
class MathText extends MathNode {
  final String text;
  final bool italic, bold;
  /// Teks biasa di dalam rumus: tanpa jarak khusus di sekitar tanda.
  final bool normal;
  const MathText(this.text, {this.italic = true, this.bold = false, this.normal = false});
}

class MathFraction extends MathNode {
  final MathNode top, bottom;
  /// 'bar', 'noBar', 'lin' (a/b), atau 'skw' (miring).
  final String type;
  const MathFraction(this.top, this.bottom, [this.type = 'bar']);
}

/// Pangkat dan indeks; [before] berarti ditulis di depan.
class MathScript extends MathNode {
  final MathNode base;
  final MathNode? sub, sup;
  final bool before;
  const MathScript(this.base, {this.sub, this.sup, this.before = false});
}

class MathRadical extends MathNode {
  final MathNode body;
  final MathNode? degree;
  const MathRadical(this.body, [this.degree]);
}

/// Operator besar (jumlah, integral, dan sejenisnya) dengan batasnya.
class MathNary extends MathNode {
  final int sign;
  final MathNode? sub, sup;
  final MathNode body;
  /// Batas di atas dan bawah tanda; null mengikuti kebiasaan Word.
  final bool? stacked;
  const MathNary(this.sign, this.body, {this.sub, this.sup, this.stacked});
}

class MathDelimiter extends MathNode {
  final String begin, end, separator;
  final List<MathNode> items;
  const MathDelimiter(this.items, {this.begin = '(', this.end = ')', this.separator = '|'});
}

/// Matriks, atau susunan persamaan bila [equations].
class MathMatrix extends MathNode {
  final List<List<MathNode>> rows;
  /// Perataan kolom: 'left', 'center', 'right'.
  final List<String> align;
  final bool equations;
  const MathMatrix(this.rows, {this.align = const [], this.equations = false});
}

/// Batas di bawah atau di atas, misalnya "lim".
class MathLimit extends MathNode {
  final MathNode base, limit;
  final bool upper;
  const MathLimit(this.base, this.limit, {this.upper = false});
}

class MathFunction extends MathNode {
  final MathNode name, argument;
  const MathFunction(this.name, this.argument);
}

/// Tanda atau garis di atas/bawah isinya. [sign] 0 berarti garis lurus.
class MathAccent extends MathNode {
  final MathNode body;
  final int sign;
  final bool below, stretch;
  const MathAccent(this.body, this.sign, {this.below = false, this.stretch = false});
}

/// Isi berbingkai.
class MathBoxed extends MathNode {
  final MathNode body;
  const MathBoxed(this.body);
}

/// Hasil susunan: ukuran terhadap garis dasar dan cara menggambarnya.
class MathLayout {
  final double width, ascent, descent;
  /// Koreksi miring di ujung kanan, sudah termasuk di [width].
  final double italic;
  final List<(double, double, void Function(pw.Context c, double x, double y))> _parts;
  /// Satu huruf atau kurung berukuran biasa: letak pangkatnya tetap.
  final bool simple;
  /// Huruf tunggal beserta kemiringannya, untuk geseran pangkat dan indeks.
  final (int, bool)? letter;
  const MathLayout._(this.width, this.ascent, this.descent, this._parts, {this.italic = 0, this.simple = false, this.letter});

  /// [x], [y]: ujung kiri garis dasar.
  void paint(pw.Context c, double x, double y) {
    for (final (dx, dy, draw) in _parts) {
      draw(c, x + dx, y + dy);
    }
  }
}

/// [integral]: integral berbatas di samping; isinya menempel.
enum _Kind { inner, ord, op, integral, frac, bin, rel, open, close, punct }

/// [wide]: operator besar dengan batas di atas dan bawahnya.
typedef _Atom = ({_Kind kind, MathLayout box, bool breakable, bool wide});

/// Font untuk satu huruf: font pdf dan metriknya, atau null bila tidak punya.
typedef MathFonts = (pw.Font, TtfParser)? Function(int rune, bool italic, bool bold);

/// Menyusun rumus dengan aturan tabel MATH OpenType memakai angka Cambria Math,
/// sama seperti Word.
class MathTypesetter {
  final double size;
  final PdfColor color;
  final MathFonts fonts;
  MathTypesetter(this.size, this.color, this.fonts);

  static const _axis = 0.2856, _rule = 0.0649;
  static final Map<TtfParser, GlyphReader> _readers = {};

  static const _bins = '+−±∓×÷·∗∘∙∪∩∧∨⊕⊗∖*';
  static const _rels = '=<>≤≥≠≈≡∼≅≃∝→←↔↑↓⇒⇐⇔∈∉∋⊂⊃⊆⊇≪≫∣∥⊥:∴∵';

  /// Pecahan di dalam pecahan tetap berukuran penuh pada rumus yang berdiri
  /// sendiri, tetapi mengecil pada rumus di dalam kalimat.
  bool _display = true;

  /// Potongan rumus yang boleh dipisah baris. Rumus yang berdiri sendiri dipisah
  /// sebelum tanda hubungan dan operasi; rumus di dalam kalimat dipisah sesudah
  /// tanda hubungan.
  List<MathLayout> pieces(MathNode node, {required bool display}) {
    _display = display;
    final atoms = _atoms(node, display ? 0 : 1, false);
    final gaps = _gaps(atoms, false);
    final out = <MathLayout>[];
    void add(int from, int to, [double after = 0]) =>
        out.add(_join(atoms.sublist(from, to), gaps.sublist(from, to), after));
    if (display) {
      var from = 0;
      for (var i = 1; i <= atoms.length; i++) {
        // Tanda minus di depan suku bukan tempat patah.
        if (i < atoms.length && (!atoms[i].breakable || _effective(atoms, i) == _Kind.ord)) continue;
        add(from, i);
        from = i;
      }
      return out;
    }
    final hasRel = atoms.any((a) => a.kind == _Kind.rel);
    var from = 0;
    var w = 0.0;
    for (var i = 1; i <= atoms.length; i++) {
      w += gaps[i - 1] + atoms[i - 1].box.width;
      final prev = atoms[i - 1].kind;
      final split = i == atoms.length ||
          prev == _Kind.rel ||
          (prev == _Kind.bin && (!hasRel || w > 15 * size));
      if (!split) continue;
      // Jaraknya ikut potongan sebelumnya supaya baris baru mulai tepat di tepi.
      final after = i < atoms.length ? gaps[i] : 0.0;
      add(from, i, after);
      if (i < atoms.length) gaps[i] = 0;
      from = i;
      w = 0;
    }
    return out;
  }

  // Tingkat: 0 tampilan, 1 teks, 2 pangkat, 3 pangkat dari pangkat.
  double _em(int level) => size * switch (level) { 0 || 1 => 1.0, 2 => 0.73, _ => 0.6 };
  static int _script(int level) => level < 2 ? 2 : 3;

  MathLayout _node(MathNode? n, int level, bool cramped) {
    final atoms = _atoms(n, level, cramped);
    if (atoms.length == 1) return atoms.first.box;
    return _join(atoms, _gaps(atoms, level >= 2));
  }

  /// Jarak di depan tiap bagian, em.
  List<double> _gaps(List<_Atom> atoms, bool tight) {
    final out = List.filled(atoms.length, 0.0);
    _Kind? prev;
    for (var i = 0; i < atoms.length; i++) {
      var k = _effective(atoms, i);
      if (prev != null) {
        final p = prev;
        double g = 0;
        if (k == _Kind.rel || p == _Kind.rel) {
          g = k == p || p == _Kind.open || k == _Kind.close ? 0 : 5 / 18;
        } else if (k == _Kind.bin || p == _Kind.bin) {
          g = 4 / 18;
        } else if (p == _Kind.punct) {
          g = 3 / 18;
        } else if ((k == _Kind.op || k == _Kind.integral) && p != _Kind.open) {
          g = 3 / 18;
        } else if ((p == _Kind.frac && k != _Kind.close) || (k == _Kind.frac && p != _Kind.open)) {
          // Celah tipis di kedua sisi pecahan.
          g = 3 / 18;
        } else if (p == _Kind.op && (k == _Kind.ord || k == _Kind.op || (k == _Kind.inner && !tight && atoms[i - 1].wide))) {
          g = 3 / 18;
        }
        out[i] = tight ? 0 : g * size;
      }
      prev = k;
    }
    return out;
  }

  /// Tanda operasi di awal, atau sesudah tanda lain, menjadi tanda biasa
  /// (misalnya "−b").
  static _Kind _effective(List<_Atom> atoms, int i) {
    final k = atoms[i].kind;
    if (k != _Kind.bin) return k;
    if (i == 0) return _Kind.ord;
    final p = atoms[i - 1].kind;
    if (p == _Kind.bin || p == _Kind.rel || p == _Kind.open || p == _Kind.punct || p == _Kind.op || p == _Kind.integral) return _Kind.ord;
    if (i == atoms.length - 1) return _Kind.ord;
    return k;
  }

  MathLayout _join(List<_Atom> atoms, List<double> gaps, [double after = 0]) {
    var x = 0.0, a = 0.0, d = 0.0;
    final parts = <(double, double, void Function(pw.Context, double, double))>[];
    for (final (i, t) in atoms.indexed) {
      x += gaps[i];
      parts.add((x, 0, t.box.paint));
      x += t.box.width;
      a = i == 0 ? t.box.ascent : math.max(a, t.box.ascent);
      d = i == 0 ? t.box.descent : math.max(d, t.box.descent);
    }
    return MathLayout._(x + after, a, d, parts, italic: atoms.isEmpty ? 0 : atoms.last.box.italic);
  }

  List<_Atom> _atoms(MathNode? n, int level, bool cramped) {
    _Atom ord(MathLayout b, [_Kind k = _Kind.ord]) => (kind: k, box: b, breakable: false, wide: false);
    switch (n) {
      case null:
        return const [];
      case MathRow():
        return [for (final i in n.items) ..._atoms(i, level, cramped)];
      case MathText():
        // Satu spasi sesudah koma diabaikan; spasi beruntun menjadi jarak lebar.
        final text = n.normal ? n.text : n.text.replaceAll(RegExp(r'(?<=[,;]) (?! )'), '');
        if (!n.normal && text.contains('  ')) {
          return [
            for (final m in RegExp(r' {2,}|(?:(?! {2}).)+', dotAll: true).allMatches(text))
              if (m[0]!.startsWith('  '))
                ord(MathLayout._(m[0]!.length * 0.95 * _em(level), 0, 0, const []), _Kind.open)
              else
                ..._atoms(MathText(m[0]!, italic: n.italic, bold: n.bold), level, cramped),
          ];
        }
        return [
          for (final r in text.runes)
            () {
              final rune = n.normal ? r : _fold(r);
              final c = String.fromCharCode(rune);
              final kind = n.normal
                  ? _Kind.ord
                  : _bins.contains(c)
                      ? _Kind.bin
                      : _rels.contains(c)
                          ? _Kind.rel
                          : '([{⟨⌊⌈'.contains(c)
                              ? _Kind.open
                              : ')]}⟩⌋⌉!'.contains(c)
                                  ? _Kind.close
                                  : ',;'.contains(c)
                                      ? _Kind.punct
                                      : _Kind.ord;
              return (
                kind: kind,
                box: _glyph(rune, level, n.italic, n.bold),
                breakable: kind == _Kind.bin || kind == _Kind.rel,
                wide: false,
              );
            }(),
        ];
      case MathFraction():
        return [ord(_fraction(n, level, cramped), n.type == 'lin' || n.type == 'skw' ? _Kind.ord : _Kind.frac)];
      case MathScript():
        return [ord(_scripts(n, level, cramped), n.base is MathDelimiter ? _Kind.inner : _Kind.ord)];
      case MathRadical():
        return [ord(_radical(n, level))];
      case MathNary():
        final integral = n.sign >= 0x222B && n.sign <= 0x2233;
        return [
          (
            kind: integral && (n.sub ?? n.sup) != null && n.stacked != true && _atoms(n.body, level, cramped).isNotEmpty ? _Kind.integral : _Kind.op,
            box: _nary(n, level, cramped),
            breakable: false,
            wide: level == 0 && (n.stacked ?? !integral) && (n.sub != null || n.sup != null),
          ),
          ..._slot(n.body, level, cramped),
        ];
      case MathDelimiter():
        return [ord(_delimiter(n, level, cramped), _Kind.inner)];
      case MathMatrix():
        return [ord(_matrix(n, level))];
      case MathLimit():
        return [ord(_limit(n, level, cramped))];
      case MathFunction():
        final name = _node(n.name, level, cramped), arg = _atoms(n.argument, level, cramped);
        final bare = n.argument is MathDelimiter || (n.argument is MathRow && (n.argument as MathRow).items.firstOrNull is MathDelimiter);
        final thin = level < 2 && !bare ? size / 6 : 0.0;
        final gaps = _gaps(arg, level >= 2);
        if (gaps.isNotEmpty) gaps[0] = thin;
        return [ord(_join([ord(name), ...arg], [0, ...gaps]), _Kind.op)];
      case MathAccent():
        return [ord(_accent(n, level))];
      case MathBoxed():
        final em = _em(level), e = 0.2 * em, r = _rule * em, b = _pad(_node(n.body, level, cramped), 0.03 * em);
        return [
          ord(MathLayout._(b.width + 2 * e, b.ascent + e, b.descent + e, [
            (e, 0, b.paint),
            (0, 0, _bar(0, b.ascent + e - r, b.width + 2 * e, r)),
            (0, 0, _bar(0, -b.descent - e, b.width + 2 * e, r)),
            (0, 0, _bar(0, -b.descent - e, r, b.ascent + b.descent + 2 * e)),
            (0, 0, _bar(b.width + 2 * e - r, -b.descent - e, r, b.ascent + b.descent + 2 * e)),
          ])),
        ];
    }
  }

  static MathLayout _pad(MathLayout b, double v) => MathLayout._(b.width, b.ascent + v, b.descent + v, [(0, 0, b.paint)]);

  /// Isian yang dibiarkan kosong tetap mengambil tempat, seperti di Word.
  List<_Atom> _slot(MathNode n, int level, bool cramped) {
    final atoms = _atoms(n, level, cramped);
    if (atoms.isNotEmpty) return atoms;
    final em = _em(level);
    return [(kind: _Kind.ord, box: MathLayout._(0.919 * em, 0.778 * em, 0.000 * em, const []), breakable: false, wide: false)];
  }

  MathLayout _filled(MathNode n, int level, bool cramped) {
    final atoms = _slot(n, level, cramped);
    return atoms.length == 1 ? atoms.first.box : _join(atoms, _gaps(atoms, level >= 2));
  }

  static int _fold(int r) => switch (r) { 0x2D => 0x2212, 0x2A => 0x2217, _ => r };

  void Function(pw.Context, double, double) _bar(double x, double y, double w, double h) => (c, px, py) {
        c.canvas
          ..setFillColor(color)
          ..drawRect(px + x, py + y, w, h)
          ..fillPath();
      };

  // ---------- Huruf ----------

  MathLayout _glyph(int rune, int level, bool italic, bool bold) {
    final em = _em(level);
    // Huruf matematika Unicode kembali ke huruf biasa beserta gayanya.
    if (rune >= 0x1D400 && rune < 0x1D6A4) {
      final k = rune - 0x1D400, style = k ~/ 52, at = k % 52;
      rune = at < 26 ? 65 + at : 97 + at - 26;
      italic = const {1, 2, 4, 5, 10, 11}.contains(style);
      bold = const {0, 2, 4, 6, 7, 9, 11}.contains(style);
    } else if (rune == 0x210E) {
      rune = 0x68;
      italic = true;
    } else if (rune >= 0x1D6A8 && rune < 0x1D7CB) {
      final k = rune - 0x1D6A8, at = k % 58;
      italic = (k ~/ 58).isOdd || k ~/ 58 == 2;
      bold = k ~/ 58 != 1;
      rune = at < 25 ? 0x391 + at : (at == 25 ? 0x2207 : (at < 51 ? 0x3B1 + at - 26 : 0x3F5));
    } else if (rune >= 0x1D7CE && rune < 0x1D800) {
      bold = (rune - 0x1D7CE) ~/ 10 == 0;
      rune = 0x30 + (rune - 0x1D7CE) % 10;
      italic = false;
    }
    final slanted = italic &&
        ((rune >= 65 && rune <= 90) || (rune >= 97 && rune <= 122) || (rune >= 0x391 && rune <= 0x3F5));
    final m = MathMetrics.of(rune, italic: slanted, small: level >= 2);
    final plain = const {0x211D: 0x52, 0x2115: 0x4E, 0x2124: 0x5A, 0x211A: 0x51, 0x2102: 0x43, 0x2113: 0x6C}[rune];
    final font = fonts(plain ?? rune, slanted || rune == 0x2113, bold || (plain != null && rune != 0x2113));
    double own = 0.5, low = 0, high = 0.7;
    if (font != null) {
      final info = font.$2.glyphInfoMap[font.$2.charToGlyphIndexMap[plain ?? rune] ?? 0];
      own = info?.advanceWidth ?? 0.5;
      // Paket pdf memberi nama atas dan bawah terbalik.
      low = math.min(info?.bottom ?? 0, info?.top ?? 0.7);
      high = math.max(info?.bottom ?? 0, info?.top ?? 0.7);
    }
    final adv = m?.advance ?? own, ic = m?.italic ?? 0;
    // Tanda operasi mengikuti tinggi tanda Cambria Math terhadap garis dasar.
    final c = String.fromCharCode(rune);
    final lift = m != null && (_bins.contains(c) || _rels.contains(c)) ? (m.top + m.bottom - high - low) / 2 : 0.0;
    final scale = own <= 0 ? 1.0 : (adv / own).clamp(0.85, 1.2).toDouble();
    final text = String.fromCharCode(plain ?? rune);
    final curves = _curves[rune];
    final strokes = font == null ? _symbols[rune] : null;
    // Beberapa simbol di font aplikasi jauh lebih kecil daripada Cambria Math.
    final grow = m != null && (rune == 0x221E || rune == 0x2202) && high > low ? ((m.top - m.bottom) / (high - low)).clamp(0.8, 1.6).toDouble() : 1.0;
    final hollow = plain != null && rune != 0x2113;
    return MathLayout._(
      (adv + ic) * em,
      (m?.top ?? high) * em,
      math.max(0, -(m?.bottom ?? low)) * em,
      [
        if (curves != null)
          (0, 0, (c, x, y) {
            final tall = 0.62 * em, base = y + _axis * em - tall / 2, side = 0.07 * em;
            c.canvas
              ..saveContext()
              ..setStrokeColor(color)
              ..setLineWidth(_rule * em);
            DocxShapeWidget.trace(c.canvas, curves, (px, py) => (x + side + px * (adv * em - 2 * side), base + py * tall));
            c.canvas
              ..strokePath()
              ..restoreContext();
          })
        else if (rune != 0x20 && font != null)
          ((adv - own * scale) / 2 * em, grow == 1 ? lift * em : (m!.bottom - low * grow) * em, (c, x, y) {
            if (hollow) {
              // Huruf bergaris ganda (himpunan bilangan): garis luar huruf tebal.
              c.canvas
                ..saveContext()
                ..setStrokeColor(color)
                ..setLineWidth(0.035 * em)
                ..drawString(font.$1.getFont(c), em, text, x, y, scale: scale, mode: PdfTextRenderingMode.stroke)
                ..restoreContext();
            } else {
              // Skala teks menetap di PDF, jadi dibatasi dengan simpan/pulihkan.
              c.canvas
                ..saveContext()
                ..setFillColor(color)
                ..drawString(font.$1.getFont(c), em * grow, text, x, y, scale: scale / grow)
                ..restoreContext();
            }
          })
        else if (strokes != null)
          (0, 0, (c, x, y) => _stroke(c.canvas, strokes, x, y, em, adv)),
      ],
      italic: ic * em,
      simple: true,
      letter: (rune, slanted),
    );
  }

  /// Simbol yang tidak ada di font aplikasi: garis di kotak 0..1 x 0..1 yang
  /// membentang dari sumbu; 'o' untuk lingkaran (x, y, jari-jari).
  static const Map<int, List<List<double>>> _symbols = {
    0x2227: [[.12, .05, .5, .95, .88, .05]],
    0x2228: [[.12, .95, .5, .05, .88, .95]],
    0x2295: [[.5, .5, .42], [.08, .5, .92, .5], [.5, .08, .5, .92]],
    0x2297: [[.5, .5, .42], [.2, .2, .8, .8], [.2, .8, .8, .2]],
    0x2205: [[.5, .5, .38], [.15, .05, .85, .95]],
    0x2207: [[.05, 1.08, .95, 1.08, .5, 0, .05, 1.08]],
    0x2200: [[.08, 1.05, .5, 0, .92, 1.05], [.25, .62, .75, .62]],
    0x2203: [[.15, 1.05, .85, 1.05, .85, 0, .15, 0], [.2, .52, .85, .52]],
    0x22EF: [[.18, .5, .06], [.5, .5, .06], [.82, .5, .06]],
    0x22EE: [[.5, .1, .06], [.5, .5, .06], [.5, .9, .06]],
    0x22F1: [[.18, .85, .06], [.5, .5, .06], [.82, .15, .06]],
    0x21D2: [[.08, .62, .8, .62], [.08, .38, .8, .38], [.65, .85, .95, .5, .65, .15]],
    0x21D0: [[.92, .62, .2, .62], [.92, .38, .2, .38], [.35, .85, .05, .5, .35, .15]],
    0x21D4: [[.2, .62, .8, .62], [.2, .38, .8, .38], [.7, .85, .95, .5, .7, .15], [.3, .85, .05, .5, .3, .15]],
    0x2194: [[.06, .5, .94, .5], [.75, .72, .94, .5, .75, .28], [.25, .72, .06, .5, .25, .28]],
    0x2191: [[.5, 0, .5, 1], [.25, .75, .5, 1, .75, .75]],
    0x2193: [[.5, 1, .5, 0], [.25, .25, .5, 0, .75, .25]],
    0x2234: [[.5, .85, .06], [.2, .2, .06], [.8, .2, .06]],
    0x2235: [[.5, .15, .06], [.2, .8, .06], [.8, .8, .06]],
    0x2225: [[.35, -.1, .35, 1.1], [.65, -.1, .65, 1.1]],
    0x2016: [[.35, -.1, .35, 1.1], [.65, -.1, .65, 1.1]],
    0x2223: [[.5, -.1, .5, 1.1]],
    0x22A5: [[.08, .05, .92, .05], [.5, .05, .5, 1]],
    0x2220: [[.9, .05, .08, .05, .8, .9]],
    0x27E8: [[.75, 1.2, .3, .5, .75, -.2]],
    0x27E9: [[.25, 1.2, .7, .5, .25, -.2]],
    0x2218: [[.5, .5, .2]],
    0x2219: [[.5, .5, .1]],
    0x2217: [[.5, .2, .5, .8], [.24, .35, .76, .65], [.24, .65, .76, .35]],
    0x2213: [[.1, .95, .9, .95], [.1, .4, .9, .4], [.5, .05, .5, .75]],
    0x226A: [[.55, .9, .1, .5, .55, .1], [.92, .9, .47, .5, .92, .1]],
    0x226B: [[.45, .9, .9, .5, .45, .1], [.08, .9, .53, .5, .08, .1]],
    0x2032: [[.65, 1.35, .35, .75]],
    0x2033: [[.45, 1.35, .2, .75], [.85, 1.35, .6, .75]],
    0x20D7: [[.05, .5, .95, .5], [.7, .7, .95, .5, .7, .3]],
  };

  static const GlyphPath _cup = [('M', [.12, .95]), ('L', [.12, .4]), ('C', [.12, -.05, .88, -.05, .88, .4]), ('L', [.88, .95])];
  static const GlyphPath _cap = [('M', [.12, .05]), ('L', [.12, .6]), ('C', [.12, 1.05, .88, 1.05, .88, .6]), ('L', [.88, .05])];
  static const GlyphPath _wave = [('M', [.05, .4]), ('C', [.2, .75, .35, .65, .5, .5]), ('C', [.65, .35, .8, .25, .95, .6])];

  /// Simbol bergaris lengkung, digambar sendiri di kotak yang sama.
  static const Map<int, GlyphPath> _curves = {
    0x2208: [('M', [.9, .05]), ('L', [.5, .05]), ('C', [-.05, .05, -.05, .95, .5, .95]), ('L', [.9, .95]), ('M', [.1, .5]), ('L', [.9, .5])],
    0x2209: [('M', [.9, .05]), ('L', [.5, .05]), ('C', [-.05, .05, -.05, .95, .5, .95]), ('L', [.9, .95]), ('M', [.1, .5]), ('L', [.9, .5]), ('M', [.3, -.15]), ('L', [.72, 1.15])],
    0x220B: [('M', [.1, .05]), ('L', [.5, .05]), ('C', [1.05, .05, 1.05, .95, .5, .95]), ('L', [.1, .95]), ('M', [.1, .5]), ('L', [.9, .5])],
    0x2282: [('M', [.92, .05]), ('L', [.5, .05]), ('C', [-.05, .05, -.05, .95, .5, .95]), ('L', [.92, .95])],
    0x2283: [('M', [.08, .05]), ('L', [.5, .05]), ('C', [1.05, .05, 1.05, .95, .5, .95]), ('L', [.08, .95])],
    0x2286: [('M', [.92, .25]), ('L', [.5, .25]), ('C', [-.05, .25, -.05, 1.05, .5, 1.05]), ('L', [.92, 1.05]), ('M', [.08, -.02]), ('L', [.92, -.02])],
    0x2287: [('M', [.08, .25]), ('L', [.5, .25]), ('C', [1.05, .25, 1.05, 1.05, .5, 1.05]), ('L', [.08, 1.05]), ('M', [.08, -.02]), ('L', [.92, -.02])],
    0x222A: _cup,
    0x2229: _cap,
    0x223C: _wave,
    0x2243: [('M', [.05, .62]), ('C', [.2, .97, .35, .87, .5, .72]), ('C', [.65, .57, .8, .47, .95, .82]), ('M', [.05, .25]), ('L', [.95, .25])],
    0x2245: [('M', [.05, .78]), ('C', [.2, 1.13, .35, 1.03, .5, .88]), ('C', [.65, .73, .8, .63, .95, .98]), ('M', [.05, .42]), ('L', [.95, .42]), ('M', [.05, .12]), ('L', [.95, .12])],
    0x221D: [('M', [.95, .82]), ('C', [.7, .82, .55, .2, .3, .2]), ('C', [.0, .2, .0, .8, .3, .8]), ('C', [.55, .8, .7, .18, .95, .18])],
    0x2192: [('M', [.02, .5]), ('L', [.96, .5]), ('M', [.76, .76]), ('L', [.97, .5]), ('L', [.76, .24])],
    0x2190: [('M', [.98, .5]), ('L', [.04, .5]), ('M', [.24, .76]), ('L', [.03, .5]), ('L', [.24, .24])],
  };

  void _stroke(PdfGraphics g, List<List<double>> lines, double x, double y, double em, double adv) {
    final tall = 0.62 * em, base = y + _axis * em - tall / 2, side = 0.06 * em, wide = adv * em - 2 * side;
    g
      ..saveContext()
      ..setStrokeColor(color)
      ..setFillColor(color)
      ..setLineWidth(_rule * em);
    for (final l in lines) {
      if (l.length == 3) {
        final r = l[2] * tall;
        g.drawEllipse(x + side + l[0] * wide, base + l[1] * tall, r, r);
        l[2] < 0.11 ? g.fillPath() : g.strokePath();
        continue;
      }
      g.moveTo(x + side + l[0] * wide, base + l[1] * tall);
      for (var i = 2; i < l.length; i += 2) {
        g.lineTo(x + side + l[i] * wide, base + l[i + 1] * tall);
      }
      g.strokePath();
    }
    g.restoreContext();
  }

  /// Jumlah dan integral digambar sendiri: huruf teks yang diperbesar terlalu
  /// tebal. Titik di kotak 0..1 x 0..1.
  static const Map<int, GlyphPath> _signs = {
    0x2211: [
      ('M', [0, 1]), ('L', [.93, 1]), ('L', [.96, .81]), ('L', [.9, .81]),
      ('C', [.88, .9, .84, .94, .7, .94]), ('L', [.24, .94]), ('L', [.66, .52]), ('L', [.18, .075]),
      ('L', [.76, .075]), ('C', [.88, .075, .91, .12, .94, .22]), ('L', [1, .22]), ('L', [.95, 0]),
      ('L', [0, 0]), ('L', [0, .035]), ('L', [.5, .49]), ('L', [0, .96]), ('Z', []),
    ],
    0x220F: [
      ('M', [0, 1]), ('L', [1, 1]), ('L', [1, .965]), ('L', [.87, .94]), ('L', [.87, .06]), ('L', [1, .035]),
      ('L', [1, 0]), ('L', [.62, 0]), ('L', [.62, .035]), ('L', [.76, .06]), ('L', [.76, .945]), ('L', [.24, .945]),
      ('L', [.24, .06]), ('L', [.38, .035]), ('L', [.38, 0]), ('L', [0, 0]), ('L', [0, .035]), ('L', [.13, .06]),
      ('L', [.13, .94]), ('L', [0, .965]), ('Z', []),
    ],
    0x2016: [
      ('M', [0, 0]), ('L', [.16, 0]), ('L', [.16, 1]), ('L', [0, 1]), ('Z', []),
      ('M', [.84, 0]), ('L', [1, 0]), ('L', [1, 1]), ('L', [.84, 1]), ('Z', []),
    ],
    0x222B: [
      ('M', [.02, .035]), ('C', [.06, -.01, .28, -.02, .4, .1]), ('C', [.5, .2, .52, .42, .58, .68]),
      ('C', [.62, .86, .68, .97, .82, .97]), ('C', [.88, .97, .86, .93, .93, .93]),
      ('C', [1.01, .935, 1.01, .985, .93, .995]), ('C', [.72, 1.02, .54, .95, .48, .78]),
      ('C', [.42, .6, .42, .36, .35, .16]), ('C', [.3, .04, .24, .025, .18, .028]),
      ('C', [.13, .03, .14, .07, .07, .068]), ('C', [0, .065, -.01, .05, .02, .035]), ('Z', []),
    ],
  };

  /// Huruf yang ditarik ke kotak tinta tertentu: kurung, akar, operator besar.
  void Function(pw.Context, double, double) _stretched(int rune, double left, double width, double bottom, double height) {
    final font = fonts(rune, false, false);
    return (c, x, y) {
      final g = c.canvas;
      // Integral ganda dan integral tertutup tersusun dari tanda integral.
      final many = switch (rune) { 0x222C => 2, 0x222D => 3, _ => 1 };
      if (many > 1 || rune == 0x222E) {
        final one = width * switch (many) { 2 => 0.62, 3 => 0.45, _ => 1.0 };
        g.setFillColor(color);
        for (var k = 0; k < many; k++) {
          final dx = many == 1 ? 0.0 : (width - one) * k / (many - 1);
          DocxShapeWidget.trace(g, _signs[0x222B]!, (px, py) => (x + left + dx + px * one, y + bottom + py * height));
        }
        g.fillPath();
        if (rune == 0x222E) {
          g
            ..saveContext()
            ..setStrokeColor(color)
            ..setLineWidth(_rule * size)
            ..drawEllipse(x + left + width / 2, y + bottom + height / 2, 0.21 * size, 0.21 * size)
            ..strokePath()
            ..restoreContext();
        }
        return;
      }
      if (_signs[rune] case final sign?) {
        g.setFillColor(color);
        DocxShapeWidget.trace(g, sign, (px, py) => (x + left + px * width, y + bottom + py * height));
        g.fillPath();
        return;
      }
      if (font == null) {
        final lines = _symbols[rune];
        if (lines == null) return;
        g
          ..saveContext()
          ..setStrokeColor(color)
          ..setLineWidth(_rule * size);
        for (final l in lines) {
          if (l.length == 3) continue;
          for (var i = 0; i < l.length; i += 2) {
            final px = x + left + (l[i] - .2) / .6 * width, py = y + bottom + (l[i + 1] + .2) / 1.4 * height;
            i == 0 ? g.moveTo(px, py) : g.lineTo(px, py);
          }
          g.strokePath();
        }
        g.restoreContext();
        return;
      }
      final reader = _readers[font.$2] ??= GlyphReader(font.$2);
      final path = reader.read(font.$2.charToGlyphIndexMap[rune] ?? 0);
      final box = DocxShapeWidget.boundsOf(path);
      final (x0, y0, x1, y1) = box;
      if (x1 <= x0 || y1 <= y0) return;
      final sx = width / (x1 - x0), sy = height / (y1 - y0);
      g.setFillColor(color);
      DocxShapeWidget.trace(g, path, (px, py) => (x + left + (px - x0) * sx, y + bottom + (py - y0) * sy));
      g.fillPath();
    };
  }

  // ---------- Susunan ----------

  MathLayout _fraction(MathFraction n, int level, bool cramped) {
    final em = _em(level);
    if (n.type == 'lin' || n.type == 'skw') {
      final skew = n.type == 'skw';
      final a = _node(n.top, skew ? _script(level) : level, cramped);
      final b = _node(n.bottom, skew ? _script(level) : level, true);
      final s = _glyph(0x2F, level, false, false);
      final up = skew ? 0.35 * em : 0.0, down = skew ? 0.15 * em : 0.0;
      return MathLayout._(a.width + s.width + b.width, math.max(s.ascent, a.ascent + up), math.max(s.descent, b.descent + down), [
        (0, up, a.paint),
        (a.width, 0, s.paint),
        (a.width + s.width, -down, b.paint),
      ]);
    }
    // Di rumus yang berdiri sendiri, pecahan di dalam pecahan atau pangkat
    // tidak mengecil lagi.
    final next = level == 0 ? 1 : _display && level <= 2 ? level : _script(level);
    MathLayout part(MathNode node, bool cramped) {
      final m = _filled(node, next, cramped), bare = node is MathRow && node.items.length == 1 ? node.items.first : node;
      // Pecahan bertumpuk: garis luarnya sedikit lebih panjang.
      if (bare is! MathFraction) return m;
      final side = 0.107 * em;
      return MathLayout._(m.width + 2 * side, m.ascent, m.descent, [(side, 0, m.paint)]);
    }

    final a = part(n.top, cramped), b = part(n.bottom, true);
    final bar = n.type != 'noBar';
    final gap = (level == 0 ? 0.127 : _rule) * em, half = _rule * em / 2, axis = _axis * em;
    var up = (level == 0 ? 0.7568 : 0.5859) * em, down = (level == 0 ? 0.6689 : 0.5029) * em;
    if (bar) {
      up = math.max(up, axis + half + gap + a.descent);
      down = math.max(down, b.ascent + gap + half - axis);
    } else {
      final need = (level == 0 ? 0.3223 : 0.1953) * em - (up - a.descent - (b.ascent - down));
      if (need > 0) {
        up += need / 2;
        down += need / 2;
      }
    }
    final w = math.max(a.width, b.width);
    return MathLayout._(w, up + a.ascent, down + b.descent, [
      ((w - a.width) / 2, up, a.paint),
      ((w - b.width) / 2, -down, b.paint),
      if (bar) (0, 0, _bar(0, axis - half, w, 2 * half)),
    ]);
  }

  /// Letak pangkat dan indeks terhadap [base].
  (double, double) _shifts(MathLayout base, MathLayout? sub, MathLayout? sup, double em, bool cramped, {bool drop = true}) {
    var up = 0.0, down = 0.0;
    if (sup != null) {
      up = math.max((cramped ? 0.3003 : 0.3662) * em, sup.descent + 0.1167 * em);
      if (drop && !base.simple) up = math.max(up, base.ascent - 0.2246 * em);
    }
    if (sub != null) {
      down = 0.2041 * em;
      if (sup == null) down = math.max(down, sub.ascent - 0.3711 * em);
      if (drop && !base.simple) down = math.max(down, base.descent + 0.1562 * em);
    }
    if (sup != null && sub != null) {
      final gap = up - sup.descent - (sub.ascent - down), need = 0.1465 * em - gap;
      if (need > 0) {
        down += need;
        final lift = math.min(need, math.max(0.0, 0.3735 * em - (up - sup.descent)));
        up += lift;
        down -= lift;
      }
    }
    return (up, down);
  }

  MathLayout _scripts(MathScript n, int level, bool cramped) {
    final em = _em(level), next = _script(level);
    final base = _node(n.base, level, cramped);
    final sub = n.sub == null ? null : _node(n.sub, next, true);
    final sup = n.sup == null ? null : _node(n.sup, next, cramped);
    final (up, down) = _shifts(base, sub, sup, em, cramped);
    final after = 0.0415 * em;
    final wide = math.max(sub?.width ?? 0, sup?.width ?? 0);
    final a = math.max(base.ascent, sup == null ? 0.0 : up + sup.ascent);
    final d = math.max(base.descent, sub == null ? 0.0 : down + sub.descent);
    if (n.before) {
      return MathLayout._(wide + after + base.width, a, d, [
        if (sup != null) (wide - sup.width, up, sup.paint),
        if (sub != null) (wide - sub.width, -down, sub.paint),
        (wide + after, 0, base.paint),
      ]);
    }
    // Indeks menempel di badan huruf, pangkat sesudah koreksi miringnya.
    var subX = base.width - base.italic, supX = base.width;
    if (base.letter case (final rune, final italic)?) {
      if (sub != null) {
        subX += em * MathMetrics.kern(rune, italic: italic, upper: false, height: (sub.ascent - down) / em);
      }
      if (sup != null) {
        supX += em * MathMetrics.kern(rune, italic: italic, upper: true, height: (up - sup.descent) / em);
      }
    }
    final end = math.max(sup == null ? 0.0 : supX + sup.width, sub == null ? 0.0 : subX + sub.width);
    return MathLayout._(end + after, a, d, [
      (0, 0, base.paint),
      if (sup != null) (supX, up, sup.paint),
      if (sub != null) (subX, -down, sub.paint),
    ]);
  }

  /// Ukuran pertama yang tingginya cukup, atau diperpanjang bila tidak ada.
  MathGlyph _pick(int rune, double need, double em) {
    final sizes = MathMetrics.sizes(rune);
    if (sizes.isEmpty) {
      final m = MathMetrics.of(rune, italic: false, small: false) ?? const MathGlyph(0.4, -0.2, 0.75, 0);
      return MathGlyph(m.advance, m.bottom, m.top, 0, 0.1 * m.advance, 0.9 * m.advance);
    }
    for (final s in sizes) {
      if ((s.top - s.bottom) * em >= need) return s;
    }
    final last = sizes.last, extra = need / em - (last.top - last.bottom);
    return MathGlyph(last.advance, last.bottom - extra / 2, last.top + extra / 2, last.italic, last.left, last.right);
  }

  MathLayout _radical(MathRadical n, int level) {
    final em = _em(level), rule = _rule * em;
    final body = _node(n.body, level, true);
    var gap = 0.0811 * em;
    // Isi yang rendah dianggap setinggi 0,6 em.
    final high = math.max(body.ascent, 0.6 * em), inside = high + body.descent;
    // Word memilih ukuran tanda dengan celah besar, tetapi memusatkannya
    // terhadap isi dengan celah kecil.
    final s = _pick(0x221A, inside + (level == 0 ? 0.1685 * em : gap) + rule, em);
    final tall = (s.top - s.bottom) * em;
    if (tall - rule > inside + gap) gap = (gap + tall - rule - inside) / 2;
    final top = high + gap + rule, w = s.advance * em;
    // Kait akar berukuran tetap; hanya tiangnya yang memanjang.
    void mark(pw.Context c, double px, double py) {
      final x0 = px + s.left * em, x1 = px + w, y0 = py + top - tall, y1 = py + top;
      final foot = x0 + (x1 - x0) * 0.5, hook = y0 + math.min(tall * 0.55, 0.62 * em), thin = rule * 0.75;
      c.canvas
        ..setFillColor(color)
        ..moveTo(x0, hook - 0.1 * em)
        ..lineTo(x0 + 0.19 * em, hook)
        ..lineTo(foot + 0.035 * em, y0 + 0.2 * em)
        ..lineTo(x1 - thin, y1)
        ..lineTo(x1, y1)
        ..lineTo(x1, y1 - rule)
        ..lineTo(foot + 0.06 * em, y0)
        ..lineTo(foot - 0.02 * em, y0)
        ..lineTo(x0 + 0.13 * em, hook - 0.075 * em)
        ..lineTo(x0 + 0.02 * em, hook - 0.135 * em)
        ..closePath()
        ..fillPath();
    }

    var x = 0.0;
    MathLayout? degree;
    var degreeUp = 0.0, degreeX = 0.0;
    if (n.degree != null) {
      degree = _node(n.degree, 3, true);
      if (degree.width == 0) degree = null;
    }
    if (degree != null) {
      degreeX = 0.0649 * em;
      degreeUp = top - tall + 0.65 * tall + degree.descent;
      x = math.max(0, degreeX + degree.width - 0.3125 * em);
    }
    return MathLayout._(
      x + w + body.width,
      math.max(top + rule, degree == null ? 0 : degreeUp + degree.ascent),
      math.max(body.descent, tall - top),
      [
        if (degree != null) (degreeX, degreeUp, degree.paint),
        (x, 0, mark),
        (x, 0, _bar(w - 0.02 * em, top - rule, body.width + 0.02 * em, rule)),
        (x + w, 0, body.paint),
      ],
    );
  }

  MathLayout _nary(MathNary n, int level, bool cramped) {
    final em = _em(level), next = _script(level);
    final sizes = MathMetrics.sizes(n.sign);
    final integral = n.sign >= 0x222B && n.sign <= 0x2233;
    MathLayout sign;
    if (sizes.isEmpty) {
      sign = _glyph(n.sign, level, false, false);
    } else {
      final s = level == 0 ? _pick(n.sign, 1.4 * em, em) : sizes.first;
      // Di tengah sumbu, seperti di Word.
      final lift = level == 0 ? (_axis - (s.top + s.bottom) / 2) * em : 0.0;
      final adv = s.advance * em;
      sign = MathLayout._(adv, s.top * em + lift, -s.bottom * em - lift, [
        (0, 0, _stretched(n.sign, s.left * em, (s.right - s.left) * em, s.bottom * em + lift, (s.top - s.bottom) * em)),
      ], italic: s.italic * em);
    }
    final sub = n.sub == null ? null : _filled(n.sub!, next, true);
    final sup = n.sup == null ? null : _filled(n.sup!, next, cramped);
    if (sub == null && sup == null) return sign;
    if (level == 0 && (n.stacked ?? !integral)) return _stack(sign, sub, sup, em);
    final (up, down) = _shifts(sign, sub, sup, em, cramped, drop: level == 0 || integral);
    final subX = sign.width - sign.italic;
    final w = math.max(sup == null ? 0.0 : sign.width + sup.width, sub == null ? 0.0 : subX + sub.width);
    return MathLayout._(
      w + 0.0415 * em,
      math.max(sign.ascent, sup == null ? 0 : up + sup.ascent),
      math.max(sign.descent, sub == null ? 0 : down + sub.descent),
      [
        (0, 0, sign.paint),
        if (sup != null) (sign.width, up, sup.paint),
        if (sub != null) (subX, -down, sub.paint),
      ],
    );
  }

  MathLayout _stack(MathLayout base, MathLayout? low, MathLayout? high, double em) {
    final w = [base.width, low?.width ?? 0.0, high?.width ?? 0.0].reduce(math.max);
    final up = high == null ? 0.0 : base.ascent + math.max(0.0649 * em + high.descent, 0.2441 * em);
    final down = low == null ? 0.0 : base.descent + math.max(0.0649 * em + low.ascent, 0.6055 * em);
    return MathLayout._(
      w,
      high == null ? base.ascent : up + high.ascent,
      low == null ? base.descent : down + low.descent,
      [
        ((w - base.width) / 2, 0, base.paint),
        if (high != null) ((w - high.width) / 2, up, high.paint),
        if (low != null) ((w - low.width) / 2, -down, low.paint),
      ],
    );
  }

  MathLayout _limit(MathLimit n, int level, bool cramped) {
    final l = _node(n.limit, _script(level), true);
    return _stack(_node(n.base, level, cramped), n.upper ? null : l, n.upper ? l : null, _em(level));
  }

  MathLayout _delimiter(MathDelimiter n, int level, bool cramped) {
    final em = _em(level), axis = _axis * em;
    final items = [for (final i in n.items) _node(i, level, cramped)];
    final a = items.fold(0.0, (m, i) => math.max(m, i.ascent)), d = items.fold(0.0, (m, i) => math.max(m, i.descent));
    final need = 2 * math.max(a - axis, d + axis) * 0.845;
    var x = 0.0, top = a, low = d, plain = true;
    final parts = <(double, double, void Function(pw.Context, double, double))>[];
    void sign(String c) {
      if (c.isEmpty) return;
      var rune = c.runes.first;
      if (rune == 0x2329 || rune == 0x3008) rune = 0x27E8;
      if (rune == 0x232A || rune == 0x3009) rune = 0x27E9;
      final s = _pick(rune, need, em);
      final tall = (s.top - s.bottom) * em, bottom = axis - tall / 2;
      if (MathMetrics.sizes(rune).firstOrNull != s) plain = false;
      if (plain && fonts(rune, false, false) != null) {
        final g = _glyph(rune, level, false, false);
        parts.add((x, bottom - s.bottom * em, g.paint));
      } else {
        parts.add((x, 0, _stretched(rune, s.left * em, math.max(0.06 * em, (s.right - s.left) * em), bottom, tall)));
      }
      x += s.advance * em;
      top = math.max(top, bottom + tall);
      low = math.max(low, -bottom);
    }

    sign(n.begin);
    for (final (i, b) in items.indexed) {
      if (i > 0) sign(n.separator);
      parts.add((x, 0, b.paint));
      x += b.width;
    }
    sign(n.end);
    return MathLayout._(x, top, low, parts, simple: plain && a < 0.8 * em);
  }

  MathLayout _matrix(MathMatrix n, int level) {
    final em = _em(level);
    final rows = [
      for (final r in n.rows) [for (final c in r) _node(c, n.equations ? level : math.max(1, level), false)],
    ];
    if (rows.isEmpty) return const MathLayout._(0, 0, 0, []);
    final columns = rows.fold(0, (m, r) => math.max(m, r.length));
    final widths = [
      for (var k = 0; k < columns; k++) rows.fold(0.0, (m, r) => k < r.length ? math.max(m, r[k].width) : m),
    ];
    // Jarak garis dasar antarbaris: satu baris Cambria Math, atau lebih.
    final baselines = <double>[0];
    double asc(List<MathLayout> r) => r.fold(0.0, (m, c) => math.max(m, c.ascent));
    double desc(List<MathLayout> r) => r.fold(0.0, (m, c) => math.max(m, c.descent));
    for (var i = 1; i < rows.length; i++) {
      baselines.add(baselines.last + math.max(1.1724 * em, desc(rows[i - 1]) + 0.1465 * em + asc(rows[i])));
    }
    final a0 = asc(rows.first), total = a0 + baselines.last + desc(rows.last);
    final top = total / 2 + _axis * em, gap = n.equations ? 0.0 : em;
    final parts = <(double, double, void Function(pw.Context, double, double))>[];
    for (final (i, r) in rows.indexed) {
      var x = 0.0;
      for (final (k, c) in r.indexed) {
        final room = widths[k] - c.width;
        final dx = switch (n.align.elementAtOrNull(k) ?? (n.equations && columns > 1 ? (k.isEven ? 'right' : 'left') : 'center')) {
          'left' => 0.0,
          'right' => room,
          _ => room / 2,
        };
        parts.add((x + dx, top - a0 - baselines[i], c.paint));
        x += widths[k] + gap;
      }
    }
    return MathLayout._(widths.fold(0.0, (s, w) => s + w) + gap * (columns - 1), top, total - top, parts);
  }

  MathLayout _accent(MathAccent n, int level) {
    final em = _em(level), rule = _rule * em, b = _node(n.body, level, true);
    if (n.sign == 0) {
      final y = n.below ? -b.descent - 0.1685 * em - rule : b.ascent + 0.1685 * em;
      return MathLayout._(b.width, n.below ? b.ascent : y + 2 * rule, n.below ? -y + rule : b.descent, [
        (0, 0, b.paint),
        (0, 0, _bar(0, y, b.width, rule)),
      ]);
    }
    if (n.stretch) {
      // Kurung kurawal mendatar di atas atau di bawah isinya.
      final h = 0.26 * em, y = n.below ? -b.descent - 0.2 * em - h : b.ascent + 0.2 * em;
      return MathLayout._(b.width, n.below ? b.ascent : y + h, n.below ? -y : b.descent, [
        (0, 0, b.paint),
        (0, 0, (c, px, py) {
          final w = b.width, m = w / 2, r = math.min(h, w / 6);
          double at(double k) => py + (n.below ? y + h - k * h : y + k * h);
          c.canvas
            ..saveContext()
            ..setStrokeColor(color)
            ..setLineWidth(rule)
            ..moveTo(px, at(0))
            ..curveTo(px, at(.5), px + r / 2, at(.5), px + r, at(.5))
            ..lineTo(px + m - r, at(.5))
            ..curveTo(px + m - r / 2, at(.5), px + m, at(.5), px + m, at(1))
            ..curveTo(px + m, at(.5), px + m + r / 2, at(.5), px + m + r, at(.5))
            ..lineTo(px + w - r, at(.5))
            ..curveTo(px + w - r / 2, at(.5), px + w, at(.5), px + w, at(0))
            ..strokePath()
            ..restoreContext();
        }),
      ]);
    }
    // Aksen kecil digambar sendiri supaya tidak bergantung pada font.
    final y = math.max(b.ascent, 0.4766 * em) + 0.08 * em, m = (b.width + b.italic) / 2, h = 0.14 * em;
    return MathLayout._(b.width, y + h, b.descent, [
      (0, 0, b.paint),
      (0, 0, (c, px, py) {
        final g = c.canvas, cx = px + m, cy = py + y, w = math.max(0.2 * em, math.min(b.width * 0.35, 0.5 * em));
        g
          ..saveContext()
          ..setStrokeColor(color)
          ..setFillColor(color)
          ..setLineWidth(rule * 0.9);
        switch (n.sign) {
          case 0x307 || 0x2D9:
            g.drawEllipse(cx, cy + h / 2, rule, rule);
            g.fillPath();
          case 0x308 || 0xA8:
            g.drawEllipse(cx - 0.12 * em, cy + h / 2, rule, rule);
            g.drawEllipse(cx + 0.12 * em, cy + h / 2, rule, rule);
            g.fillPath();
          case 0x303 || 0x2DC:
            g
              ..moveTo(cx - w, cy)
              ..curveTo(cx - w / 2, cy + h * 1.6, cx + w / 2, cy - h * 0.6, cx + w, cy + h)
              ..strokePath();
          case 0x305 || 0x304 || 0xAF:
            g
              ..moveTo(cx - w, cy + h / 2)
              ..lineTo(cx + w, cy + h / 2)
              ..strokePath();
          case 0x20D7 || 0x2192:
            g
              ..moveTo(cx - w, cy + h / 2)
              ..lineTo(cx + w, cy + h / 2)
              ..moveTo(cx + w - h * 0.8, cy + h * 1.1)
              ..lineTo(cx + w, cy + h / 2)
              ..lineTo(cx + w - h * 0.8, cy - h * 0.1)
              ..strokePath();
          case 0x30C || 0x2C7:
            g
              ..moveTo(cx - w * 0.8, cy + h)
              ..lineTo(cx, cy)
              ..lineTo(cx + w * 0.8, cy + h)
              ..strokePath();
          default:
            g
              ..moveTo(cx - w * 0.8, cy)
              ..lineTo(cx, cy + h)
              ..lineTo(cx + w * 0.8, cy)
              ..strokePath();
        }
        g.restoreContext();
      }),
    ]);
  }
}

/// Potongan rumus sebagai widget, dengan ruang [above] dan [below] tambahan.
class DocxMathWidget extends pw.Widget {
  final MathLayout math;
  final double above, below;
  DocxMathWidget(this.math, {this.above = 0, this.below = 0});

  double get ascent => math.ascent + above;
  double get descent => math.descent + below;

  @override
  void layout(pw.Context context, pw.BoxConstraints constraints, {bool parentUsesSize = false}) {
    box = PdfRect(0, 0, math.width, ascent + descent);
  }

  @override
  void paint(pw.Context context) {
    super.paint(context);
    math.paint(context, box!.left, box!.bottom + descent);
  }
}
