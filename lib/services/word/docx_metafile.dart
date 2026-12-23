import 'dart:math' as math;
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:vector_math/vector_math_64.dart' show Matrix4;
import 'docx_model.dart';
import 'docx_symbols.dart';

/// Pengukur dan font teks untuk menggambar metafile.
typedef MetafileFont = ({
  pw.Font Function(DocxRunStyle) font,
  double Function(String, DocxRunStyle) width,
  double Function(DocxRunStyle) ascent,
  double Function(DocxRunStyle) height,
  bool Function(DocxRunStyle, int) has,
});

/// Gambar vektor Windows (EMF dan WMF): pratinjau rumus lama, grafik tempelan,
/// dan diagram. Perintah gambarnya digambar ulang sebagai vektor PDF.
class DocxMetafileWidget extends pw.Widget {
  final Uint8List bytes;
  final double width, height;
  final DocxCrop crop;
  final MetafileFont text;
  DocxMetafileWidget(this.bytes, this.width, this.height, this.text, {this.crop = const DocxCrop()});

  static bool isEmf(Uint8List b) =>
      b.length > 88 && b[0] == 1 && b[1] == 0 && b[40] == 0x20 && b[41] == 0x45 && b[42] == 0x4D && b[43] == 0x46;
  static bool isWmf(Uint8List b) =>
      b.length > 18 &&
      (b[0] == 0xD7 && b[1] == 0xCD && b[2] == 0xC6 && b[3] == 0x9A ||
          (b[0] == 1 || b[0] == 2) && b[1] == 0 && b[2] == 9 && b[3] == 0);
  static bool supports(Uint8List b) => isEmf(b) || isWmf(b);

  @override
  void layout(pw.Context context, pw.BoxConstraints constraints, {bool parentUsesSize = false}) {
    box = PdfRect(0, 0, width, height);
  }

  @override
  void paint(pw.Context context) {
    super.paint(context);
    // Bagian yang dipotong tetap dihitung, lalu disembunyikan.
    final w = width / (1 - crop.left - crop.right), h = height / (1 - crop.top - crop.bottom);
    context.canvas
      ..saveContext()
      ..drawRect(box!.left, box!.bottom, width, height)
      ..clipPath();
    final gdi = _Gdi(context, text, box!.left - crop.left * w, box!.top + crop.top * h, w, h);
    try {
      final emf = isEmf(bytes) ? bytes : _embeddedEmf(bytes);
      emf != null ? _playEmf(gdi, emf) : _playWmf(gdi, bytes);
    } catch (_) {
      // Berkas rusak: pertahankan yang sudah tergambar.
    }
    context.canvas.restoreContext();
  }
}

/// Matriks 2D: x' = a x + c y + e, y' = b x + d y + f.
class _Affine {
  final double a, b, c, d, e, f;
  const _Affine(this.a, this.b, this.c, this.d, this.e, this.f);
  static const identity = _Affine(1, 0, 0, 1, 0, 0);
  (double, double) at(double x, double y) => (a * x + c * y + e, b * x + d * y + f);
  /// Titik dikenai matriks ini dulu, baru [n].
  _Affine then(_Affine n) => _Affine(a * n.a + b * n.c, a * n.b + b * n.d, c * n.a + d * n.c, c * n.b + d * n.d,
      e * n.a + f * n.c + n.e, e * n.b + f * n.d + n.f);
  double get scale => math.sqrt((a * d - b * c).abs());
}

class _Pen {
  final double width;
  final int? color;
  final int dash;
  const _Pen(this.width, this.color, [this.dash = 0]);
}

class _Brush {
  final int? color;
  const _Brush(this.color);
}

class _Face {
  final double height, escapement;
  final bool bold, italic, underline;
  final String family;
  const _Face(this.height, this.escapement, this.bold, this.italic, this.underline, this.family);
}

typedef _Path = List<(String, List<double>)>;

class _DcState {
  _Affine world = _Affine.identity;
  double wox = 0, woy = 0, wex = 1, wey = 1, vox = 0, voy = 0, vex = 1, vey = 1;
  int mode = 1;
  _Pen pen = const _Pen(0, 0xFF000000);
  _Brush brush = const _Brush(0xFFFFFFFF);
  _Face face = const _Face(-12, 0, false, false, false, 'Arial');
  int textColor = 0xFF000000, backColor = 0xFFFFFFFF, align = 0;
  bool opaque = true, evenOdd = true;
  double x = 0, y = 0;
  /// Batas gambar dalam koordinat PDF.
  List<_Path> clips = [];

  _DcState copy() => _DcState()
    ..world = world
    ..wox = wox
    ..woy = woy
    ..wex = wex
    ..wey = wey
    ..vox = vox
    ..voy = voy
    ..vex = vex
    ..vey = vey
    ..mode = mode
    ..pen = pen
    ..brush = brush
    ..face = face
    ..textColor = textColor
    ..backColor = backColor
    ..align = align
    ..opaque = opaque
    ..evenOdd = evenOdd
    ..x = x
    ..y = y
    ..clips = [...clips];
}

/// Kanvas GDI sederhana di atas kanvas PDF.
class _Gdi {
  final pw.Context context;
  final MetafileFont text;
  final double left, top, width, height;
  _Gdi(this.context, this.text, this.left, this.top, this.width, this.height);

  _DcState s = _DcState();
  final List<_DcState> _saved = [];
  final Map<int, Object> objects = {};
  /// Satuan alat ke titik PDF; diatur oleh pembaca berkasnya.
  _Affine device = _Affine.identity;
  /// WMF tidak menulis ukuran layarnya: jendelanya langsung memenuhi gambar.
  bool windowFills = false;
  _Path? _path;
  (Uint8List, double, double, double, double)? _mask;

  PdfGraphics get g => context.canvas;

  void save() => _saved.add(s.copy());
  void restore(int n) {
    if (_saved.isEmpty) return;
    final k = n < 0 ? math.max(0, _saved.length + n) : math.min(n - 1, _saved.length - 1);
    s = _saved[k];
    _saved.removeRange(k, _saved.length);
  }

  _Affine get matrix {
    final double sx, sy;
    if (windowFills) {
      sx = s.wex == 0 ? 1 : width / s.wex;
      sy = s.wey == 0 ? 1 : height / s.wey;
      return _Affine(sx, 0, 0, -sy, left - s.wox * sx, top + s.woy * sy);
    }
    switch (s.mode) {
      case 7 || 8:
        sx = s.wex == 0 ? 1 : s.vex / s.wex;
        sy = s.wey == 0 ? 1 : s.vey / s.wey;
      case 2 || 3 || 4 || 5 || 6:
        // Satuan nyata, y ke atas; alatnya dianggap 96 titik per inci.
        sx = 96 * const [1 / 254, 1 / 2540, 1 / 100, 1 / 1000, 1 / 1440][s.mode - 2];
        sy = -sx;
      default:
        sx = sy = 1;
    }
    return s.world.then(_Affine(sx, 0, 0, sy, s.vox - s.wox * sx, s.voy - s.woy * sy)).then(device);
  }

  // ---------- Garis dan bidang ----------

  _Path _map(_Path p) {
    final m = matrix;
    return [
      for (final (op, v) in p)
        (
          op,
          [
            for (var i = 0; i < v.length; i += 2) ...switch (m.at(v[i], v[i + 1])) { (final x, final y) => [x, y] },
          ]
        ),
    ];
  }

  void _trace(_Path p) {
    for (final (op, v) in p) {
      switch (op) {
        case 'M':
          g.moveTo(v[0], v[1]);
        case 'L':
          g.lineTo(v[0], v[1]);
        case 'C':
          g.curveTo(v[0], v[1], v[2], v[3], v[4], v[5]);
        case 'Z':
          g.closePath();
      }
    }
  }

  void _clipped(void Function() draw) {
    g.saveContext();
    for (final c in s.clips) {
      _trace(c);
      g.clipPath();
    }
    try {
      draw();
    } finally {
      g.restoreContext();
    }
  }

  void draw(_Path logical, {bool fill = true, bool stroke = true}) {
    if (logical.isEmpty) return;
    if (_path != null) {
      _path!.addAll(_map(logical));
      return;
    }
    _render(_map(logical), fill: fill, stroke: stroke);
  }

  void _render(_Path p, {required bool fill, required bool stroke}) {
    final brush = s.brush.color, pen = s.pen;
    _clipped(() {
      if (fill && brush != null) {
        g.setFillColor(PdfColor.fromInt(brush));
        _trace(p);
        g.fillPath(evenOdd: s.evenOdd);
      }
      if (stroke && pen.color != null) {
        final w = math.max(0.4, pen.width * matrix.scale);
        g
          ..setStrokeColor(PdfColor.fromInt(pen.color!))
          ..setLineWidth(w)
          ..setLineJoin(PdfLineJoin.round);
        final u = math.max(w, 0.75);
        switch (pen.dash) {
          case 1:
            g.setLineDashPattern([u * 3, u]);
          case 2:
            g.setLineDashPattern([u, u]);
          case 3 || 4:
            g.setLineDashPattern([u * 3, u, u, u]);
        }
        _trace(p);
        g.strokePath();
      }
    });
  }

  void beginPath() => _path = [];
  _Path? _ended;
  void endPath() {
    _ended = _path;
    _path = null;
  }

  void closeFigure() => _path?.add(('Z', const []));
  void paintPath({bool fill = false, bool stroke = false}) {
    if (_ended case final p? when p.isNotEmpty) _render(p, fill: fill, stroke: stroke);
    _ended = null;
  }

  void clipToPath() {
    if (_ended case final p? when p.isNotEmpty) s.clips.add(p);
    _ended = null;
  }

  static _Path poly(List<double> v, {bool close = false}) => [
        for (var i = 0; i + 1 < v.length; i += 2) (i == 0 ? 'M' : 'L', [v[i], v[i + 1]]),
        if (close && v.isNotEmpty) ('Z', const []),
      ];

  static _Path bezier(List<double> v) => [
        if (v.length >= 2) ('M', [v[0], v[1]]),
        for (var i = 2; i + 5 < v.length; i += 6) ('C', v.sublist(i, i + 6)),
      ];

  static _Path rect(double l, double t, double r, double b) => poly([l, t, r, t, r, b, l, b], close: true);

  /// Busur elips dari sudut [from] sejauh [sweep] (radian, y ke bawah).
  static _Path arc(double cx, double cy, double rx, double ry, double from, double sweep, {bool move = true}) {
    final n = math.max(1, (sweep.abs() / (math.pi / 2)).ceil()), step = sweep / n, k = 4 / 3 * math.tan(step / 4);
    return [
      if (move) ('M', [cx + rx * math.cos(from), cy + ry * math.sin(from)]),
      for (var i = 0; i < n; i++)
        () {
          final a = from + i * step, b = a + step;
          return (
            'C',
            [
              cx + rx * (math.cos(a) - k * math.sin(a)), cy + ry * (math.sin(a) + k * math.cos(a)), //
              cx + rx * (math.cos(b) + k * math.sin(b)), cy + ry * (math.sin(b) - k * math.cos(b)),
              cx + rx * math.cos(b), cy + ry * math.sin(b),
            ]
          );
        }(),
    ];
  }

  static _Path ellipse(double l, double t, double r, double b) =>
      [...arc((l + r) / 2, (t + b) / 2, (r - l) / 2, (b - t) / 2, 0, 2 * math.pi), ('Z', const [])];

  static _Path roundRect(double l, double t, double r, double b, double w, double h) {
    final x = w / 2, y = h / 2, q = math.pi / 2;
    return [
      ...arc(l + x, t + y, x, y, 2 * q, q),
      ('L', [r - x, t]),
      ...arc(r - x, t + y, x, y, 3 * q, q, move: false),
      ('L', [r, b - y]),
      ...arc(r - x, b - y, x, y, 0, q, move: false),
      ('L', [l + x, b]),
      ...arc(l + x, b - y, x, y, q, q, move: false),
      ('Z', const []),
    ];
  }

  /// Busur berlawanan jarum jam di layar, dari arah titik awal ke titik akhir.
  /// [kind]: 0 busur, 1 tali busur, 2 juring.
  void arcBetween(double l, double t, double r, double b, double xs, double ys, double xe, double ye, int kind) {
    final cx = (l + r) / 2, cy = (t + b) / 2, rx = (r - l) / 2, ry = (b - t) / 2;
    if (rx == 0 || ry == 0) return;
    final from = math.atan2((ys - cy) / ry, (xs - cx) / rx), to = math.atan2((ye - cy) / ry, (xe - cx) / rx);
    var sweep = to - from;
    while (sweep >= -1e-6) {
      sweep -= 2 * math.pi;
    }
    draw([
      ...arc(cx, cy, rx, ry, from, sweep),
      if (kind == 2) ('L', [cx, cy]),
      if (kind > 0) ('Z', const []),
    ], fill: kind > 0);
  }

  void moveTo(double x, double y) {
    s
      ..x = x
      ..y = y;
    _path?.addAll(_map([('M', [x, y])]));
  }

  /// Melanjutkan garis dari posisi terakhir.
  void extend(_Path tail) {
    if (tail.isEmpty) return;
    if (_path != null) {
      if (_path!.isEmpty) _path!.addAll(_map([('M', [s.x, s.y])]));
      _path!.addAll(_map(tail));
    } else {
      draw([('M', [s.x, s.y]), ...tail], fill: false);
    }
    final v = tail.last.$2;
    s
      ..x = v[v.length - 2]
      ..y = v.last;
  }

  void clipRect(double l, double t, double r, double b) => s.clips.add(_map(rect(l, t, r, b)));

  // ---------- Teks ----------

  void write(String raw, double x, double y, List<double>? dx, {(double, double, double, double)? background}) {
    if (background case (final l, final t, final r, final b)) {
      final path = _map(rect(l, t, r, b));
      _clipped(() {
        g.setFillColor(PdfColor.fromInt(s.backColor));
        _trace(path);
        g.fillPath();
      });
    }
    if (raw.isEmpty || _path != null) return;
    final f = s.face;
    final symbol = f.family.toLowerCase() == 'symbol';
    final chars = [
      for (final r in raw.runes) symbol ? DocxSymbol.fromSymbolFont(r) : String.fromCharCode(r),
    ];
    DocxRunStyle style(double size) => DocxRunStyle(
        size: size, bold: f.bold, italic: f.italic, font: DocxFontKind.sans, family: symbol ? 'Times New Roman' : f.family);
    // Tinggi positif berarti tinggi baris, negatif tinggi huruf.
    final size = f.height < 0 ? -f.height : (f.height == 0 ? 12.0 : f.height / math.max(0.8, text.height(style(1))));
    final st = style(size);
    final widths = [for (final c in chars) text.width(c, st)];
    final advances = [for (final (i, w) in widths.indexed) dx != null && i < dx.length ? dx[i] : w];
    final total = advances.fold(0.0, (a, b) => a + b);
    if (s.align & 1 != 0) (x, y) = (s.x, s.y);
    final asc = text.ascent(st) * size, line = text.height(st) * size;
    final along = switch (s.align & 6) { 6 => -total / 2, 2 => -total, _ => 0.0 };
    final down = switch (s.align & 24) { 24 => 0.0, 8 => asc - line, _ => asc };
    final angle = f.escapement * math.pi / 1800;
    final m = matrix;
    // Sumbu setempat: u sepanjang teks, v ke atas huruf.
    final ux = math.cos(angle), uy = -math.sin(angle);
    final flip = m.a * m.d - m.b * m.c > 0 ? -1.0 : 1.0;
    final vx = -math.sin(angle) * flip, vy = -math.cos(angle) * flip;
    final ox = x + along * ux - down * vx, oy = y + along * uy - down * vy;
    final (px, py) = m.at(ox, oy);
    final font = text.font(st).getFont(context);
    _clipped(() {
      g
        ..setTransform(Matrix4(
          m.a * ux + m.c * uy, m.b * ux + m.d * uy, 0, 0, //
          m.a * vx + m.c * vy, m.b * vx + m.d * vy, 0, 0,
          0, 0, 1, 0,
          px, py, 0, 1,
        ))
        ..setFillColor(PdfColor.fromInt(s.textColor));
      var at = 0.0;
      for (final (i, c) in chars.indexed) {
        if (c.trim().isNotEmpty && text.has(st, c.runes.first)) g.drawString(font, size, c, at, 0);
        at += advances[i];
      }
      if (f.underline) {
        g
          ..drawRect(0, -size * 0.13, total, size * 0.06)
          ..fillPath();
      }
    });
    if (s.align & 1 != 0) {
      s
        ..x += total * ux
        ..y += total * uy;
    }
  }

  // ---------- Gambar titik ----------

  /// [dib]: kepala dan isi bitmap Windows, atau null untuk mengisi dengan kuas.
  void blit(Uint8List? dib, int rop, double x, double y, double w, double h) {
    final area = rect(x, y, x + w, y + h);
    if (dib == null) {
      final color = switch (rop) { 0x42 => 0xFF000000, 0xFF0062 => 0xFFFFFFFF, 0xF00021 => s.brush.color, _ => null };
      if (color == null) return;
      _clipped(() {
        g.setFillColor(PdfColor.fromInt(color));
        _trace(_map(area));
        g.fillPath();
      });
      return;
    }
    // Pasangan topeng dan gambar: putih pada topeng berarti tembus.
    final mask = _mask;
    _mask = null;
    if (rop == 0x8800C6) {
      _mask = (dib, x, y, w, h);
      return;
    }
    final picture = _decode(dib);
    if (picture == null) return;
    var out = picture;
    if ((rop == 0xEE0086 || rop == 0x660046) && mask != null && mask.$2 == x && mask.$3 == y) {
      final m = _decode(mask.$1);
      if (m != null) {
        out = picture.convert(numChannels: 4);
        for (final p in out) {
          final q = m.getPixel(p.x * m.width ~/ out.width, p.y * m.height ~/ out.height);
          p.a = 255 - q.luminance.round();
        }
      }
    }
    final (x0, y0) = matrix.at(x, y + h);
    final (x1, y1) = matrix.at(x + w, y);
    final image = pw.MemoryImage(img.encodePng(out)).resolve(context, PdfPoint((x1 - x0).abs(), (y1 - y0).abs()));
    _clipped(() => g.drawImage(image, math.min(x0, x1), math.min(y0, y1), (x1 - x0).abs(), (y1 - y0).abs()));
  }

  static img.Image? _decode(Uint8List dib) {
    try {
      final d = ByteData.sublistView(dib);
      final head = d.getUint32(0, Endian.little);
      final core = head == 12;
      final bits = core ? d.getUint16(10, Endian.little) : d.getUint16(14, Endian.little);
      final used = core ? 0 : d.getUint32(32, Endian.little);
      final masks = !core && d.getUint32(16, Endian.little) == 3 && head == 40 ? 12 : 0;
      final palette = bits > 8 ? 0 : (used == 0 ? 1 << bits : used) * (core ? 3 : 4);
      final file = Uint8List(14 + dib.length);
      ByteData.sublistView(file)
        ..setUint16(0, 0x4D42, Endian.little)
        ..setUint32(2, file.length, Endian.little)
        ..setUint32(10, 14 + head + masks + palette, Endian.little);
      file.setRange(14, file.length, dib);
      return img.decodeBmp(file);
    } catch (_) {
      return null;
    }
  }
}

int _rgb(int v) => 0xFF000000 | (v & 0xFF) << 16 | (v & 0xFF00) | (v >> 16) & 0xFF;

String _latin(Uint8List b) => String.fromCharCodes([for (final c in b) c >= 0x80 && c < 0xA0 ? _cp1252[c - 0x80] : c]);
const _cp1252 = [
  0x20AC, 0x81, 0x201A, 0x192, 0x201E, 0x2026, 0x2020, 0x2021, 0x2C6, 0x2030, 0x160, 0x2039, 0x152, 0x8D, 0x17D, 0x8F, //
  0x90, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, 0x2DC, 0x2122, 0x161, 0x203A, 0x153, 0x9D, 0x17E, 0x178,
];

void _playEmf(_Gdi gdi, Uint8List bytes) {
  final d = ByteData.sublistView(bytes);
  int u(int p) => d.getUint32(p, Endian.little);
  int i(int p) => d.getInt32(p, Endian.little);
  int h(int p) => d.getInt16(p, Endian.little);
  double f(int p) => d.getFloat32(p, Endian.little);
  final pxW = i(72), pxH = i(76), mmW = i(80), mmH = i(84);
  final kx = mmW == 0 ? 96 / 2540 : pxW / (mmW * 100), ky = mmH == 0 ? 96 / 2540 : pxH / (mmH * 100);
  final fl = i(24) * kx, ft = i(28) * ky, fw = (i(32) - i(24)) * kx, fh = (i(36) - i(28)) * ky;
  if (fw == 0 || fh == 0) return;
  final sx = gdi.width / fw, sy = gdi.height / fh;
  gdi.device = _Affine(sx, 0, 0, -sy, gdi.left - fl * sx, gdi.top + ft * sy);

  void select(int id) {
    final s = gdi.s;
    if (id & 0x80000000 != 0) {
      switch (id & 0x7FFFFFFF) {
        case final k when k <= 4:
          s.brush = _Brush(const [0xFFFFFFFF, 0xFFC0C0C0, 0xFF808080, 0xFF404040, 0xFF000000][k]);
        case 5:
          s.brush = const _Brush(null);
        case 6:
          s.pen = const _Pen(0, 0xFFFFFFFF);
        case 7:
          s.pen = const _Pen(0, 0xFF000000);
        case 8:
          s.pen = const _Pen(0, null);
        case 18:
          s.brush = const _Brush(0xFFFFFFFF);
        case 19:
          s.pen = const _Pen(0, 0xFF000000);
        case >= 10 && <= 17:
          s.face = const _Face(-13, 0, false, false, false, 'Arial');
      }
      return;
    }
    switch (gdi.objects[id]) {
      case final _Pen v:
        s.pen = v;
      case final _Brush v:
        s.brush = v;
      case final _Face v:
        s.face = v;
    }
  }

  /// Titik mulai [p] sebanyak [n], 16 atau 32 bit.
  List<double> points(int p, int n, bool small) => [
        for (var k = 0; k < n * 2; k++) (small ? h(p + k * 2) : i(p + k * 4)).toDouble(),
      ];
  List<double> box(int p) => [for (var k = 0; k < 4; k++) i(p + k * 4).toDouble()];
  Uint8List? dib(int start, int offInfo, int cbInfo, int offBits, int cbBits) => cbInfo == 0 || cbBits == 0
      ? null
      : Uint8List.fromList([
          ...bytes.sublist(start + offInfo, start + offInfo + cbInfo),
          ...bytes.sublist(start + offBits, start + offBits + cbBits),
        ]);

  var p = 0;
  while (p + 8 <= bytes.length) {
    final type = u(p), size = u(p + 4), at = p + 8;
    if (size < 8 || type == 14) break;
    final s = gdi.s;
    switch (type) {
      case 9:
        s
          ..wex = i(at).toDouble()
          ..wey = i(at + 4).toDouble();
      case 10:
        s
          ..wox = i(at).toDouble()
          ..woy = i(at + 4).toDouble();
      case 11:
        s
          ..vex = i(at).toDouble()
          ..vey = i(at + 4).toDouble();
      case 12:
        s
          ..vox = i(at).toDouble()
          ..voy = i(at + 4).toDouble();
      case 17:
        s.mode = u(at);
      case 18:
        s.opaque = u(at) == 2;
      case 19:
        s.evenOdd = u(at) == 1;
      case 22:
        s.align = u(at);
      case 24:
        s.textColor = _rgb(u(at));
      case 25:
        s.backColor = _rgb(u(at));
      case 27:
        gdi.moveTo(i(at).toDouble(), i(at + 4).toDouble());
      case 30:
        final [l, t, r, b] = box(at);
        gdi.clipRect(l, t, r, b);
      case 33:
        gdi.save();
      case 34:
        gdi.restore(i(at));
      case 35:
        s.world = _Affine(f(at), f(at + 4), f(at + 8), f(at + 12), f(at + 16), f(at + 20));
      case 36:
        final m = _Affine(f(at), f(at + 4), f(at + 8), f(at + 12), f(at + 16), f(at + 20));
        s.world = switch (u(at + 24)) { 1 => _Affine.identity, 2 => m.then(s.world), 3 => s.world.then(m), _ => m };
      case 37:
        select(u(at));
      case 38:
        final style = u(at + 4);
        gdi.objects[u(at)] = _Pen(i(at + 8).toDouble(), style & 15 == 5 ? null : _rgb(u(at + 16)), style & 15);
      case 95:
        final style = u(at + 20);
        // Pena kosmetik selalu setipis satu titik layar.
        gdi.objects[u(at)] =
            _Pen(style & 0x10000 == 0 ? 0 : u(at + 24).toDouble(), style & 15 == 5 ? null : _rgb(u(at + 32)), style & 15);
      case 39:
        gdi.objects[u(at)] = _Brush(u(at + 4) == 1 ? null : _rgb(u(at + 8)));
      case 93 || 94:
        gdi.objects[u(at)] = const _Brush(0xFFC0C0C0);
      case 82:
        final name = [for (var k = 0; k < 32; k++) d.getUint16(at + 32 + k * 2, Endian.little)];
        final end = name.indexOf(0);
        gdi.objects[u(at)] = _Face(i(at + 4).toDouble(), i(at + 12).toDouble(), i(at + 20) >= 600, bytes[at + 24] != 0,
            bytes[at + 25] != 0, String.fromCharCodes(name.take(end < 0 ? 32 : end)));
      case 40:
        gdi.objects.remove(u(at));
      case 42:
        final [l, t, r, b] = box(at);
        gdi.draw(_Gdi.ellipse(l, t, r, b));
      case 43:
        final [l, t, r, b] = box(at);
        gdi.draw(_Gdi.rect(l, t, r, b));
      case 44:
        final [l, t, r, b] = box(at);
        gdi.draw(_Gdi.roundRect(l, t, r, b, i(at + 16).toDouble(), i(at + 20).toDouble()));
      case 45 || 46 || 47 || 55:
        final [l, t, r, b] = box(at);
        final [xs, ys, xe, ye] = box(at + 16);
        gdi.arcBetween(l, t, r, b, xs, ys, xe, ye, switch (type) { 46 => 1, 47 => 2, _ => 0 });
      case 54:
        gdi.extend([('L', [i(at).toDouble(), i(at + 4).toDouble()])]);
      case 2 || 85:
        gdi.draw(_Gdi.bezier(points(at + 20, u(at + 16), type == 85)), fill: false);
      case 3 || 86:
        gdi.draw(_Gdi.poly(points(at + 20, u(at + 16), type == 86), close: true));
      case 4 || 87:
        gdi.draw(_Gdi.poly(points(at + 20, u(at + 16), type == 87)), fill: false);
      case 5 || 88:
        final v = points(at + 20, u(at + 16), type == 88);
        gdi.extend([for (var k = 0; k + 5 < v.length; k += 6) ('C', v.sublist(k, k + 6))]);
      case 6 || 89:
        final v = points(at + 20, u(at + 16), type == 89);
        gdi.extend([for (var k = 0; k + 1 < v.length; k += 2) ('L', [v[k], v[k + 1]])]);
      case 7 || 8 || 90 || 91:
        final small = type >= 90, closed = type == 8 || type == 91, n = u(at + 16);
        var q = at + 24 + n * 4;
        final path = <(String, List<double>)>[];
        for (var k = 0; k < n; k++) {
          final count = u(at + 24 + k * 4);
          path.addAll(_Gdi.poly(points(q, count, small), close: closed));
          q += count * (small ? 4 : 8);
        }
        gdi.draw(path, fill: closed);
      case 59:
        gdi.beginPath();
      case 60:
        gdi.endPath();
      case 61:
        gdi.closeFigure();
      case 62:
        gdi.paintPath(fill: true);
      case 63:
        gdi.paintPath(fill: true, stroke: true);
      case 64:
        gdi.paintPath(stroke: true);
      case 67:
        gdi.clipToPath();
      case 75:
        // Batas baru menggantikan yang lama; wilayahnya dalam satuan alat.
        final bytesOf = u(at), mode = u(at + 4);
        if (mode == 5) s.clips = [];
        if (bytesOf >= 32 && (mode == 5 || mode == 1)) {
          final n = u(at + 16), path = <(String, List<double>)>[];
          for (var k = 0; k < n && k < 2000; k++) {
            final [l, t, r, b] = box(at + 40 + k * 16);
            for (final (op, v) in _Gdi.rect(l, t, r, b)) {
              path.add((op, v.isEmpty ? v : switch (gdi.device.at(v[0], v[1])) { (final x, final y) => [x, y] }));
            }
          }
          if (path.isNotEmpty) s.clips.add(path);
        }
      case 83 || 84:
        final wide = type == 84, t = at + 28;
        final count = u(t + 8), off = u(t + 12), options = u(t + 16), offDx = u(t + 36);
        // Nomor bentuk huruf tidak bisa diterjemahkan tanpa font aslinya.
        if (options & 0x10 != 0) break;
        final raw = wide
            ? String.fromCharCodes([for (var k = 0; k < count; k++) d.getUint16(p + off + k * 2, Endian.little)])
            : _latin(bytes.sublist(p + off, p + off + count));
        final pair = options & 0x2000 != 0 ? 2 : 1;
        final dx = offDx == 0 || p + offDx + count * 4 * pair > p + size
            ? null
            : [for (var k = 0; k < count; k++) i(p + offDx + k * 4 * pair).toDouble()];
        final [l, top, r, b] = box(t + 20);
        gdi.write(raw, i(t).toDouble(), i(t + 4).toDouble(), dx, background: options & 2 != 0 ? (l, top, r, b) : null);
      case 76 || 77:
        final a = at + 16;
        gdi.blit(dib(p, u(a + 60), u(a + 64), u(a + 68), u(a + 72)), u(a + 16), i(a).toDouble(), i(a + 4).toDouble(),
            i(a + 8).toDouble(), i(a + 12).toDouble());
      case 81:
        final a = at + 16;
        gdi.blit(dib(p, u(a + 24), u(a + 28), u(a + 32), u(a + 36)), u(a + 44), i(a).toDouble(), i(a + 4).toDouble(),
            i(a + 48).toDouble(), i(a + 52).toDouble());
    }
    p += size;
  }
}

/// EMF utuh yang diselipkan Windows di dalam WMF; lebih halus dari WMF-nya.
Uint8List? _embeddedEmf(Uint8List bytes) {
  final d = ByteData.sublistView(bytes);
  final out = BytesBuilder();
  var p = (d.getUint32(0, Endian.little) == 0x9AC6CDD7 ? 22 : 0) + 18, total = -1;
  while (p + 6 <= bytes.length) {
    final size = d.getUint32(p, Endian.little) * 2;
    if (size < 6 || d.getUint16(p + 4, Endian.little) == 0) break;
    if (d.getUint16(p + 4, Endian.little) == 0x626 &&
        size > 44 &&
        d.getUint16(p + 6, Endian.little) == 15 &&
        d.getUint32(p + 10, Endian.little) == 0x43464D57) {
      final part = d.getUint32(p + 32, Endian.little);
      total = d.getUint32(p + 40, Endian.little);
      if (p + 44 + part > bytes.length) return null;
      out.add(bytes.sublist(p + 44, p + 44 + part));
    }
    p += size;
  }
  final emf = out.toBytes();
  return emf.length == total && DocxMetafileWidget.isEmf(emf) ? emf : null;
}

void _playWmf(_Gdi gdi, Uint8List bytes) {
  final d = ByteData.sublistView(bytes);
  int w(int p) => d.getInt16(p, Endian.little);
  int uw(int p) => d.getUint16(p, Endian.little);
  int u(int p) => d.getUint32(p, Endian.little);
  final placeable = u(0) == 0x9AC6CDD7;
  gdi.windowFills = true;
  if (placeable) {
    gdi.s
      ..wox = w(6).toDouble()
      ..woy = w(8).toDouble()
      ..wex = (w(10) - w(6)).toDouble()
      ..wey = (w(12) - w(8)).toDouble();
  }
  void add(Object o) {
    var k = 0;
    while (gdi.objects.containsKey(k)) {
      k++;
    }
    gdi.objects[k] = o;
  }

  List<double> points(int p, int n) => [for (var k = 0; k < n * 2; k++) w(p + k * 2).toDouble()];
  var p = (placeable ? 22 : 0) + 18;
  while (p + 6 <= bytes.length) {
    final size = u(p) * 2, fn = uw(p + 4), a = p + 6;
    if (size < 6 || fn == 0) break;
    final s = gdi.s;
    double v(int k) => w(a + k * 2).toDouble();
    switch (fn) {
      case 0x20B:
        s
          ..woy = v(0)
          ..wox = v(1);
      case 0x20C:
        s
          ..wey = v(0)
          ..wex = v(1);
      case 0x102:
        s.opaque = uw(a) == 2;
      case 0x106:
        s.evenOdd = uw(a) == 1;
      case 0x12E:
        s.align = uw(a);
      case 0x209:
        s.textColor = _rgb(u(a));
      case 0x201:
        s.backColor = _rgb(u(a));
      case 0x1E:
        gdi.save();
      case 0x127:
        gdi.restore(w(a));
      case 0x214:
        gdi.moveTo(v(1), v(0));
      case 0x213:
        gdi.extend([('L', [v(1), v(0)])]);
      case 0x416:
        gdi.clipRect(v(3), v(2), v(1), v(0));
      case 0x2FA:
        final style = uw(a) & 15;
        add(_Pen(v(1), style == 5 ? null : _rgb(u(a + 6)), style));
      case 0x2FC:
        add(_Brush(uw(a) == 1 ? null : _rgb(u(a + 2))));
      case 0x1F9 || 0x142:
        add(const _Brush(0xFFC0C0C0));
      case 0xF7 || 0x6FF:
        add('lain');
      case 0x2FB:
        final name = bytes.sublist(a + 18, math.min(p + size, a + 50));
        final end = name.indexOf(0);
        add(_Face(v(0), v(2), w(a + 8) >= 600, bytes[a + 10] != 0, bytes[a + 11] != 0,
            _latin(name.sublist(0, end < 0 ? name.length : end))));
      case 0x12D:
        switch (gdi.objects[uw(a)]) {
          case final _Pen o:
            s.pen = o;
          case final _Brush o:
            s.brush = o;
          case final _Face o:
            s.face = o;
        }
      case 0x1F0:
        gdi.objects.remove(uw(a));
      case 0x41B:
        gdi.draw(_Gdi.rect(v(3), v(2), v(1), v(0)));
      case 0x418:
        gdi.draw(_Gdi.ellipse(v(3), v(2), v(1), v(0)));
      case 0x61C:
        gdi.draw(_Gdi.roundRect(v(5), v(4), v(3), v(2), v(1), v(0)));
      case 0x817 || 0x830 || 0x81A:
        gdi.arcBetween(v(7), v(6), v(5), v(4), v(3), v(2), v(1), v(0), switch (fn) { 0x830 => 1, 0x81A => 2, _ => 0 });
      case 0x324:
        gdi.draw(_Gdi.poly(points(a + 2, uw(a)), close: true));
      case 0x325:
        gdi.draw(_Gdi.poly(points(a + 2, uw(a))), fill: false);
      case 0x538:
        final n = uw(a);
        var q = a + 2 + n * 2;
        final path = <(String, List<double>)>[];
        for (var k = 0; k < n; k++) {
          final count = uw(a + 2 + k * 2);
          path.addAll(_Gdi.poly(points(q, count), close: true));
          q += count * 4;
        }
        gdi.draw(path);
      case 0x521:
        final n = uw(a), t = a + 2 + n + (n & 1);
        gdi.write(_latin(bytes.sublist(a + 2, a + 2 + n)), w(t + 2).toDouble(), w(t).toDouble(), null);
      case 0xA32:
        final n = uw(a + 4), options = uw(a + 6);
        final t = a + 8 + (options & 6 != 0 ? 8 : 0), dx = t + n + (n & 1);
        gdi.write(
          _latin(bytes.sublist(t, t + n)),
          v(1),
          v(0),
          dx + n * 2 <= p + size ? [for (var k = 0; k < n; k++) w(dx + k * 2).toDouble()] : null,
          background: options & 2 != 0 ? (v(4), v(5), v(6), v(7)) : null,
        );
      case 0xF43:
        gdi.blit(bytes.sublist(a + 22, p + size), u(a), v(10), v(9), v(8), v(7));
      case 0xB41:
        if (size > 40) gdi.blit(bytes.sublist(a + 20, p + size), u(a), v(9), v(8), v(7), v(6));
      case 0x940:
        if (size > 40) gdi.blit(bytes.sublist(a + 16, p + size), u(a), v(7), v(6), v(5), v(4));
      case 0x61D:
        gdi.blit(null, u(a), v(5), v(4), v(3), v(2));
    }
    p += size;
  }
}
