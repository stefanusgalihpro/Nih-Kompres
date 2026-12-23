import 'dart:math' as math;
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:vector_math/vector_math_64.dart' show Matrix4;
import 'docx_fill.dart';
import 'docx_model.dart';
import 'docx_presets.dart';

/// Garis lengkung satu huruf (perintah M, L, Q, Z) dalam satuan huruf.
typedef GlyphPath = List<(String, List<double>)>;

/// Membaca garis huruf dari berkas TrueType, untuk WordArt dan tanda air yang
/// ditarik memenuhi bentuknya.
class GlyphReader {
  final TtfParser font;
  late final ByteData _d = font.bytes;
  late final int? _glyf = font.tableOffsets['glyf'];
  late final int? _loca = font.tableOffsets['loca'];
  GlyphReader(this.font);

  GlyphPath read(int glyph, [int depth = 0]) {
    final glyf = _glyf, loca = _loca;
    if (glyf == null || loca == null || depth > 5) return const [];
    try {
      int at(int k) => font.indexToLocFormat == 0 ? _d.getUint16(loca + k * 2) * 2 : _d.getUint32(loca + k * 4);
      final start = glyf + at(glyph), end = glyf + at(glyph + 1);
      if (end <= start) return const [];
      final contours = _d.getInt16(start);
      return contours >= 0 ? _simple(start, contours) : _compound(start + 10, depth);
    } catch (_) {
      return const [];
    }
  }

  GlyphPath _simple(int start, int contours) {
    if (contours == 0) return const [];
    var p = start + 10;
    final ends = [for (var i = 0; i < contours; i++) _d.getUint16(p + i * 2)];
    p += contours * 2;
    p += 2 + _d.getUint16(p);
    final count = ends.last + 1;
    final flags = <int>[];
    while (flags.length < count) {
      final f = _d.getUint8(p++);
      flags.add(f);
      if (f & 8 != 0) {
        for (var n = _d.getUint8(p++); n > 0; n--) {
          flags.add(f);
        }
      }
    }
    List<double> coords(int short, int same) {
      final out = <double>[];
      var v = 0;
      for (var i = 0; i < count; i++) {
        final f = flags[i];
        if (f & short != 0) {
          final d = _d.getUint8(p++);
          v += f & same != 0 ? d : -d;
        } else if (f & same == 0) {
          v += _d.getInt16(p);
          p += 2;
        }
        out.add(v.toDouble());
      }
      return out;
    }

    final xs = coords(2, 16), ys = coords(4, 32);
    final path = <(String, List<double>)>[];
    var first = 0;
    for (final last in ends) {
      final n = last - first + 1;
      if (n >= 2) {
        (double, double, bool) pt(int i) {
          final k = first + i % n;
          return (xs[k], ys[k], flags[k] & 1 != 0);
        }

        var from = 0;
        while (from < n && !pt(from).$3) {
          from++;
        }
        double sx, sy;
        if (from == n) {
          // Semua titik kendali: mulai dari titik tengahnya.
          from = 0;
          final a = pt(0), b = pt(n - 1);
          sx = (a.$1 + b.$1) / 2;
          sy = (a.$2 + b.$2) / 2;
          from = -1;
        } else {
          sx = pt(from).$1;
          sy = pt(from).$2;
        }
        path.add(('M', [sx, sy]));
        (double, double)? control;
        for (var i = 1; i <= n; i++) {
          final k = from + i;
          final (x, y, on) = pt(k);
          if (on) {
            path.add(control == null ? ('L', [x, y]) : ('Q', [control.$1, control.$2, x, y]));
            control = null;
          } else {
            if (control != null) {
              path.add(('Q', [control.$1, control.$2, (control.$1 + x) / 2, (control.$2 + y) / 2]));
            }
            control = (x, y);
          }
        }
        if (control != null) path.add(('Q', [control.$1, control.$2, sx, sy]));
        path.add(('Z', const []));
      }
      first = last + 1;
    }
    return path;
  }

  GlyphPath _compound(int start, int depth) {
    final out = <(String, List<double>)>[];
    var p = start;
    while (true) {
      final flags = _d.getUint16(p), index = _d.getUint16(p + 2);
      p += 4;
      double dx, dy;
      if (flags & 1 != 0) {
        dx = _d.getInt16(p).toDouble();
        dy = _d.getInt16(p + 2).toDouble();
        p += 4;
      } else {
        dx = _d.getInt8(p).toDouble();
        dy = _d.getInt8(p + 1).toDouble();
        p += 2;
      }
      var a = 1.0, b = 0.0, c = 0.0, d = 1.0;
      double f2() => _d.getInt16((p += 2) - 2) / 16384;
      if (flags & 8 != 0) {
        a = d = f2();
      } else if (flags & 0x40 != 0) {
        a = f2();
        d = f2();
      } else if (flags & 0x80 != 0) {
        a = f2();
        b = f2();
        c = f2();
        d = f2();
      }
      for (final (op, v) in read(index, depth + 1)) {
        out.add((
          op,
          [
            for (var i = 0; i < v.length; i += 2) ...[
              a * v[i] + c * v[i + 1] + dx,
              b * v[i] + d * v[i + 1] + dy,
            ],
          ]
        ));
      }
      if (flags & 0x20 == 0) break;
    }
    return out;
  }
}

/// Bentuk berukuran tetap: isi warna, garis tepi, WordArt, anggota grup, dan
/// teks di dalamnya.
class DocxShapeWidget extends pw.Widget {
  final DocxTextBox shape;
  /// Teks di dalam bentuk.
  final pw.Widget? content;
  /// Anggota grup beserta letaknya dari pojok kiri atas.
  final List<(double, double, double, double, pw.Widget)> children;
  /// Garis WordArt per baris, dalam satuan huruf.
  final List<GlyphPath> art;
  /// Gambar pengisi, dipotong mengikuti bentuknya.
  final pw.Widget? picture;
  DocxShapeWidget(this.shape, {this.content, this.children = const [], this.art = const [], this.picture});

  @override
  void layout(pw.Context context, pw.BoxConstraints constraints, {bool parentUsesSize = false}) {
    final s = shape;
    box = PdfRect(0, 0, s.width, s.height);
    final w = math.max(10.0, s.width - s.insetLeft - s.insetRight);
    picture?.layout(context, pw.BoxConstraints.tightFor(width: s.width, height: s.height));
    content?.layout(context, pw.BoxConstraints(maxWidth: w), parentUsesSize: true);
    for (final (_, _, cw, ch, child) in children) {
      child.layout(context, pw.BoxConstraints.tightFor(width: cw, height: ch));
    }
  }

  @override
  void paint(pw.Context context) {
    super.paint(context);
    final s = shape, g = context.canvas;
    final w = s.width, h = s.height;
    g.saveContext();
    final m = Matrix4.identity()..translateByDouble(box!.left + w / 2, box!.bottom + h / 2, 0, 1);
    if (s.rotation != 0) m.rotateZ(-s.rotation * math.pi / 180);
    m.translateByDouble(-w / 2, -h / 2, 0, 1);
    g.setTransform(m);

    final solid = s.fill != null || s.paint != null || picture != null;
    if (s.shadow case final shadow? when solid && s.art == null) {
      // Arah bayangan tidak ikut berputar bersama bentuknya.
      final a = s.rotation * math.pi / 180;
      final dx = shadow.dx * math.cos(a) + shadow.dy * math.sin(a), dy = shadow.dy * math.cos(a) - shadow.dx * math.sin(a);
      final edge = s.line > 0 && s.lineOutside ? s.line : s.line / 2;
      DocxFillPainter.shadow(g, shadow, (grow) {
        _drawn(g, math.max(grow + edge, -math.min(w, h) / 2), dx, -dy, filled: true, paint: g.fillPath);
      });
    }
    g.saveContext();
    if (s.flipH || s.flipV) {
      g.setTransform(Matrix4.identity()
        ..translateByDouble(s.flipH ? w : 0, s.flipV ? h : 0, 0, 1)
        ..scaleByDouble(s.flipH ? -1 : 1, s.flipV ? -1 : 1, 1, 1));
    }
    if (s.opacity < 1) g.setGraphicState(PdfGraphicState(opacity: s.opacity));
    if (s.fill != null) g.setFillColor(PdfColor.fromInt(s.fill! | 0xFF000000));
    if (s.line > 0) {
      g
        ..setStrokeColor(PdfColor.fromInt(s.lineColor | 0xFF000000))
        ..setLineWidth(s.line);
      if (s.dashed) g.setLineDashPattern([s.line * 4, s.line * 3]);
    }
    if (s.art != null) {
      _paintArt(g);
    } else {
      final open = _isLine(s.shape);
      if (s.paint case final paint? when !open) {
        DocxFillPainter.paint(context, paint, PdfRect(0, 0, w, h), () => _outline(g));
      } else if (s.fill != null && !open) {
        _outline(g);
        g.fillPath();
      }
      if (s.fill != null || s.paint != null) _shade(g);
      if (picture case final p?) {
        g.saveContext();
        _outline(g);
        g.clipPath();
        p.box = PdfRect(0, 0, w, h);
        p.paint(context);
        g.restoreContext();
      }
      if (s.line > 0) {
        final grow = s.lineOutside ? s.line / 2 : 0.0;
        if (grow > 0) {
          g.setLineJoin(PdfLineJoin.round);
          _drawn(g, grow, 0, 0, paint: g.strokePath);
        } else {
          _outline(g, filled: false);
          g.strokePath();
        }
        if (open) _arrows(g);
      }
    }
    g.restoreContext();

    for (final (x, y, cw, ch, child) in children) {
      child.box = PdfRect(x, h - y - ch, cw, ch);
      child.paint(context);
    }
    final c = content;
    if (c != null) {
      final ch = c.box!.height;
      final room = h - s.insetTop - s.insetBottom;
      final dy = switch (s.vAlign) {
        DocxVAlign.top => 0.0,
        DocxVAlign.center => (room - ch) / 2,
        DocxVAlign.bottom => room - ch,
      };
      c.box = PdfRect(s.insetLeft, h - s.insetTop - math.max(0, dy) - ch, c.box!.width, ch);
      c.paint(context);
    }
    g.restoreContext();
  }

  static (double, double, double, double) boundsOf(GlyphPath path) => _bounds(path);
  static void trace(PdfGraphics g, GlyphPath path, (double, double) Function(double, double) at) => _trace(g, path, at);

  static bool _isLine(String shape) => shape == 'line' || shape == 'arc' || shape.contains('Connector') && !shape.startsWith('flowChart');

  /// Kotak tinta satu baris huruf (x0, y0, x1, y1).
  static (double, double, double, double) _bounds(GlyphPath path) {
    var x0 = double.infinity, y0 = double.infinity, x1 = -double.infinity, y1 = -double.infinity;
    for (final (x, y) in _points(path)) {
      x0 = math.min(x0, x);
      x1 = math.max(x1, x);
      y0 = math.min(y0, y);
      y1 = math.max(y1, y);
    }
    return (x0, y0, x1, y1);
  }

  /// Titik di sepanjang garis huruf; lengkungnya dicuplik, bukan titik
  /// kendalinya.
  static Iterable<(double, double)> _points(GlyphPath path) sync* {
    var px = 0.0, py = 0.0;
    for (final (op, v) in path) {
      if (v.isEmpty) continue;
      if (op == 'Q') {
        for (var i = 1; i < 16; i++) {
          final t = i / 16, u = 1 - t;
          yield (u * u * px + 2 * u * t * v[0] + t * t * v[2], u * u * py + 2 * u * t * v[1] + t * t * v[3]);
        }
      }
      px = v[v.length - 2];
      py = v[v.length - 1];
      yield (px, py);
    }
  }

  /// Baris WordArt beserta pengubah titik huruf ke titik bentuk: tintanya
  /// ditarik tepat memenuhi bentuk, seperti di Word.
  List<(GlyphPath, (double, double) Function(double, double))> _placedArt() {
    final lines = art.where((l) => l.isNotEmpty).toList();
    if (lines.isEmpty) return const [];
    final w = shape.width, h = shape.height / lines.length;
    final sizes = [for (final l in lines) _bounds(l)];
    final widest = sizes.map((b) => b.$3 - b.$1).reduce(math.max);
    return [
      for (final (k, line) in lines.indexed)
        () {
          final (x0, y0, x1, y1) = sizes[k];
          final sx = widest > 0 ? w / widest : 1.0, sy = y1 > y0 ? h / (y1 - y0) : 1.0;
          final left = (w - (x1 - x0) * sx) / 2, bottom = shape.height - (k + 1) * h;
          return (line, (double x, double y) => (left + (x - x0) * sx, bottom + (y - y0) * sy));
        }(),
    ];
  }

  /// Kotak tinta WordArt setelah diputar, dari pojok kiri atas bentuk
  /// (kiri, atas, kanan, bawah).
  (double, double, double, double)? get inkBounds {
    final w = shape.width, h = shape.height;
    final a = shape.rotation * math.pi / 180, c = math.cos(a), s = math.sin(a);
    var l = double.infinity, t = double.infinity, r = -double.infinity, b = -double.infinity;
    for (final (line, at) in _placedArt()) {
      for (final (x, y) in _points(line)) {
        final (px, py) = at(x, y);
        // y ke bawah, putaran searah jarum jam di sekitar titik tengah.
        final dx = px - w / 2, dy = h / 2 - py;
        final qx = w / 2 + dx * c - dy * s, qy = h / 2 + dx * s + dy * c;
        l = math.min(l, qx);
        r = math.max(r, qx);
        t = math.min(t, qy);
        b = math.max(b, qy);
      }
    }
    return l > r ? null : (l, t, r, b);
  }

  void _paintArt(PdfGraphics g) {
    final lines = _placedArt();
    if (lines.isEmpty) return;
    void trace() {
      for (final (line, at) in lines) {
        _trace(g, line, at);
      }
    }

    if (shape.fill != null) {
      trace();
      g.fillPath();
    }
    if (shape.line > 0) {
      trace();
      g.strokePath();
    }
  }

  static void _trace(PdfGraphics g, List<(String, List<double>)> path, (double, double) Function(double, double) at) {
    var px = 0.0, py = 0.0;
    for (final (op, v) in path) {
      switch (op) {
        case 'M':
          (px, py) = at(v[0], v[1]);
          g.moveTo(px, py);
        case 'L':
          (px, py) = at(v[0], v[1]);
          g.lineTo(px, py);
        case 'Q':
          final (cx, cy) = at(v[0], v[1]);
          final (x, y) = at(v[2], v[3]);
          g.curveTo(px + (cx - px) * 2 / 3, py + (cy - py) * 2 / 3, x + (cx - x) * 2 / 3, y + (cy - y) * 2 / 3, x, y);
          (px, py) = (x, y);
        case 'C':
          final (ax, ay) = at(v[0], v[1]);
          final (bx, by) = at(v[2], v[3]);
          (px, py) = at(v[4], v[5]);
          g.curveTo(ax, ay, bx, by, px, py);
        case 'Z':
          g.closePath();
      }
    }
  }

  void _arrows(PdfGraphics g) {
    final s = shape;
    if (!s.arrowStart && !s.arrowEnd) return;
    final angle = math.atan2(-s.height, s.width);
    final size = math.max(4.0, s.line * 3);
    void head(double x, double y, double a) {
      g
        ..setLineDashPattern()
        ..setFillColor(PdfColor.fromInt(s.lineColor | 0xFF000000))
        ..moveTo(x, y)
        ..lineTo(x - size * math.cos(a) + size / 2 * math.sin(a), y - size * math.sin(a) - size / 2 * math.cos(a))
        ..lineTo(x - size * math.cos(a) - size / 2 * math.sin(a), y - size * math.sin(a) + size / 2 * math.cos(a))
        ..closePath()
        ..fillPath();
    }

    if (s.arrowEnd) head(s.width, 0, angle);
    if (s.arrowStart) head(0, s.height, angle + math.pi);
  }

  /// Garis tepi bentuk; koordinat dari pojok kiri atas, y ke bawah.
  /// Sisi bentuk yang di Word lebih terang atau lebih gelap (tabung, kubus).
  void _shade(PdfGraphics g) {
    final w = shape.width, h = shape.height;
    for (final (path, tint) in docxPresetShades(shape.shape, w, h, shape.adjust)) {
      g
        ..saveContext()
        ..setGraphicState(PdfGraphicState(opacity: tint.abs()))
        ..setFillColor(tint > 0 ? PdfColors.white : PdfColors.black);
      _trace(g, path, (x, y) => (x, h - y));
      g
        ..fillPath()
        ..restoreContext();
    }
  }

  /// Menggambar bentuk yang dilebarkan [grow] ke semua sisi dan digeser.
  void _drawn(PdfGraphics g, double grow, double dx, double dy, {bool filled = false, required void Function() paint}) {
    g
      ..saveContext()
      ..setTransform(Matrix4.identity()..translateByDouble(dx - grow, dy - grow, 0, 1));
    _contour(g, shape.width + 2 * grow, shape.height + 2 * grow, filled: filled);
    paint();
    g.restoreContext();
  }

  void _outline(PdfGraphics g, {bool filled = true}) => _contour(g, shape.width, shape.height, filled: filled);

  /// [filled]: garis untuk isi; garis bantu yang terbuka tidak ikut.
  void _contour(PdfGraphics g, double w, double h, {bool filled = false}) {
    final s = shape;
    if (s.path.isNotEmpty) {
      _trace(g, s.path, (x, y) => (x * w, h - y * h));
      return;
    }
    if (docxPresetPath(s.shape, w, h, s.adjust, filled: filled) case final path?) {
      _trace(g, path, (x, y) => (x, h - y));
      return;
    }
    final short = math.min(w, h);
    double adj(String k, double def) => (s.adjust[k] ?? def) / 100000;
    void poly(List<(double, double)> pts) {
      for (final (i, (x, y)) in pts.indexed) {
        i == 0 ? g.moveTo(x, h - y) : g.lineTo(x, h - y);
      }
      g.closePath();
    }

    /// Panah: batang setebal [thick] dan kepala sepanjang [head].
    List<(double, double)> arrow(double len, double wide, double thick, double head) => [
          (0, (wide - thick) / 2),
          (len - head, (wide - thick) / 2),
          (len - head, 0),
          (len, wide / 2),
          (len - head, wide),
          (len - head, (wide + thick) / 2),
          (0, (wide + thick) / 2),
        ];

    switch (s.shape) {
      case 'line' || 'straightConnector1':
        g
          ..moveTo(0, h)
          ..lineTo(w, 0);
      case 'bentConnector3':
        final x = w * adj('adj1', 50000);
        g
          ..moveTo(0, h)
          ..lineTo(x, h)
          ..lineTo(x, 0)
          ..lineTo(w, 0);
      case 'ellipse' || 'flowChartConnector':
        g.drawEllipse(w / 2, h / 2, w / 2, h / 2);
      case 'roundRect' || 'flowChartAlternateProcess':
        final r = short * adj('adj', 16667).clamp(0.0, 0.5);
        g.drawRRect(0, 0, w, h, r, r);
      case 'flowChartTerminator':
        g.drawRRect(0, 0, w, h, short / 2, short / 2);
      case 'triangle' || 'flowChartExtract':
        poly([(w * adj('adj', 50000), 0), (w, h), (0, h)]);
      case 'rtTriangle':
        poly([(0, 0), (w, h), (0, h)]);
      case 'diamond' || 'flowChartDecision':
        poly([(w / 2, 0), (w, h / 2), (w / 2, h), (0, h / 2)]);
      case 'parallelogram' || 'flowChartInputOutput':
        final d = s.shape == 'parallelogram' ? short * adj('adj', 25000) : w / 5;
        poly([(d, 0), (w, 0), (w - d, h), (0, h)]);
      case 'trapezoid':
        final d = short * adj('adj', 25000);
        poly([(d, 0), (w - d, 0), (w, h), (0, h)]);
      case 'hexagon' || 'flowChartPreparation':
        final d = s.shape == 'hexagon' ? short * adj('adj', 25000) : w / 5;
        poly([(d, 0), (w - d, 0), (w, h / 2), (w - d, h), (d, h), (0, h / 2)]);
      case 'homePlate':
        final d = short * adj('adj', 50000);
        poly([(0, 0), (w - d, 0), (w, h / 2), (w - d, h), (0, h)]);
      case 'chevron':
        final d = short * adj('adj', 50000);
        poly([(0, 0), (w - d, 0), (w, h / 2), (w - d, h), (0, h), (d, h / 2)]);
      case 'rightArrow':
        poly(arrow(w, h, h * adj('adj1', 50000), short * adj('adj2', 50000)));
      case 'leftArrow':
        poly([for (final (x, y) in arrow(w, h, h * adj('adj1', 50000), short * adj('adj2', 50000))) (w - x, y)]);
      case 'downArrow':
        poly([for (final (x, y) in arrow(h, w, w * adj('adj1', 50000), short * adj('adj2', 50000))) (y, x)]);
      case 'upArrow':
        poly([for (final (x, y) in arrow(h, w, w * adj('adj1', 50000), short * adj('adj2', 50000))) (y, h - x)]);
      case 'plus':
        final d = short * adj('adj', 25000);
        poly([
          (d, 0), (w - d, 0), (w - d, d), (w, d), (w, h - d), (w - d, h - d), //
          (w - d, h), (d, h), (d, h - d), (0, h - d), (0, d), (d, d),
        ]);
      case 'star5':
        poly([
          for (var k = 0; k < 10; k++)
            (
              w / 2 + w / 2 * 1.05146 * (k.isEven ? 1 : 0.381966) * math.sin(k * math.pi / 5),
              h * 0.55279 - h * 0.55279 * (k.isEven ? 1 : 0.381966) * math.cos(k * math.pi / 5)
            ),
        ]);
      default:
        g.drawRect(0, 0, w, h);
    }
  }
}
