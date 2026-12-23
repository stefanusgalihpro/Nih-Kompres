import 'dart:math' as math;
import 'docx_figures.dart';

typedef ShapePath = List<(String, List<double>)>;

/// Garis bentuk bawaan Word (nama DrawingML) dalam ukuran [w] x [h], y ke
/// bawah. Null bila bentuknya tidak dikenal.
/// [filled]: garis untuk isi, tanpa garis bantu yang terbuka.
ShapePath? docxPresetPath(String name, double w, double h, Map<String, double> adjust, {bool filled = false}) {
  if (docxFigures[name] case (final fills, final edge)) {
    return filled ? [for (final (_, p) in fills) ..._figure(p, w, h)] : _figure(edge, w, h);
  }
  final ss = math.min(w, h), cx = w / 2, cy = h / 2;
  double adj(String k, double def) => adjust[k] ?? def;
  double part(String k, double def) => adj(k, def) / 100000;
  const quarter = math.pi / 2;

  ShapePath poly(List<double> v, {bool close = true}) => [
        for (var i = 0; i < v.length; i += 2) (i == 0 ? 'M' : 'L', [v[i], v[i + 1]]),
        if (close) ('Z', const []),
      ];
  ShapePath arc(double x, double y, double rx, double ry, double from, double sweep, {String? start = 'M'}) {
    final n = math.max(1, (sweep.abs() / quarter - 1e-9).ceil()), step = sweep / n, k = 4 / 3 * math.tan(step / 4);
    return [
      if (start != null) (start, [x + rx * math.cos(from), y + ry * math.sin(from)]),
      for (var i = 0; i < n; i++)
        () {
          final a = from + i * step, b = a + step;
          return (
            'C',
            [
              x + rx * (math.cos(a) - k * math.sin(a)), y + ry * (math.sin(a) + k * math.cos(a)), //
              x + rx * (math.cos(b) + k * math.sin(b)), y + ry * (math.sin(b) - k * math.cos(b)),
              x + rx * math.cos(b), y + ry * math.sin(b),
            ]
          );
        }(),
    ];
  }

  ShapePath oval(double x, double y, double rx, double ry, {bool back = false}) =>
      [...arc(x, y, rx, ry, 0, back ? -4 * quarter : 4 * quarter), ('Z', const [])];

  /// Segi banyak beraturan yang ditarik memenuhi bentuknya.
  ShapePath regular(int n, {double inner = 1, double from = -quarter}) {
    final pts = <double>[];
    final count = inner < 1 ? n * 2 : n;
    for (var i = 0; i < count; i++) {
      final a = from + i * 4 * quarter / count, r = i.isOdd && inner < 1 ? inner : 1.0;
      pts.addAll([r * math.cos(a), r * math.sin(a)]);
    }
    var x0 = 9.0, x1 = -9.0, y0 = 9.0, y1 = -9.0;
    for (var i = 0; i < pts.length; i += 2) {
      x0 = math.min(x0, pts[i]);
      x1 = math.max(x1, pts[i]);
      y0 = math.min(y0, pts[i + 1]);
      y1 = math.max(y1, pts[i + 1]);
    }
    return poly([
      for (var i = 0; i < pts.length; i += 2) ...[(pts[i] - x0) / (x1 - x0) * w, (pts[i + 1] - y0) / (y1 - y0) * h],
    ]);
  }

  ShapePath star(int n, double def) => regular(n, inner: (part('adj', def) * 2).clamp(0.02, 0.999));

  /// Sudut membulat atau terpotong: kiri atas, kanan atas, kanan bawah, kiri bawah.
  ShapePath corners(List<double> r, {bool snip = false, bool dent = false}) {
    final [a, b, c, d] = r;
    ShapePath turn(double x, double y, double radius, double from, double ex, double ey, double px, double py) =>
        radius <= 0
            ? [('L', [px, py])]
            : snip
                ? [('L', [ex, ey])]
                : dent
                    ? arc(px, py, radius, radius, from - quarter, -quarter, start: null)
                    : arc(x, y, radius, radius, from, quarter, start: null);
    return [
      ('M', [0, a]),
      ...turn(a, a, a, 2 * quarter, a, 0, 0, 0),
      ('L', [w - b, 0]),
      ...turn(w - b, b, b, 3 * quarter, w, b, w, 0),
      ('L', [w, h - c]),
      ...turn(w - c, h - c, c, 0, w - c, h, w, h),
      ('L', [d, h]),
      ...turn(d, h - d, d, quarter, 0, h - d, 0, h),
      ('Z', const []),
    ];
  }

  ShapePath mirror(ShapePath p) => [
        for (final (op, v) in p) (op, [for (var i = 0; i < v.length; i++) i.isEven ? w - v[i] : v[i]]),
      ];

  /// Badan balon dengan ekor menuju (adj1, adj2) dari tengah.
  ShapePath callout(double radius) {
    final dx = w * part('adj1', -20833), dy = h * part('adj2', 62500), tx = cx + dx, ty = cy + dy;
    final dz = dy.abs() - (dx * h / w).abs();
    final xa = w * (dx > 0 ? 7 : 2) / 12, xb = w * (dx > 0 ? 10 : 5) / 12;
    final ya = h * (dy > 0 ? 7 : 2) / 12, yb = h * (dy > 0 ? 10 : 5) / 12;
    final r = radius;
    ShapePath turn(double x, double y, double from) => r <= 0 ? const [] : arc(x, y, r, r, from, quarter, start: null);
    return [
      ('M', [0, r]),
      ...turn(r, r, 2 * quarter),
      if (dz > 0 && dy <= 0) ...[('L', [xa, 0]), ('L', [tx, ty]), ('L', [xb, 0])],
      ('L', [w - r, 0]),
      ...turn(w - r, r, 3 * quarter),
      if (dz <= 0 && dx > 0) ...[('L', [w, ya]), ('L', [tx, ty]), ('L', [w, yb])],
      ('L', [w, h - r]),
      ...turn(w - r, h - r, 0),
      if (dz > 0 && dy > 0) ...[('L', [xb, h]), ('L', [tx, ty]), ('L', [xa, h])],
      ('L', [r, h]),
      ...turn(r, h - r, quarter),
      if (dz <= 0 && dx <= 0) ...[('L', [0, yb]), ('L', [tx, ty]), ('L', [0, ya])],
      ('Z', const []),
    ];
  }

  ShapePath leftBrace(double left, double right) {
    final r = right - left, x = left + r / 2, y = math.min(ss * part('adj1', 8333), h / 4), mid = h * part('adj2', 50000);
    return [
      ('M', [right, h]),
      ...arc(right, h - y, r / 2, y, quarter, quarter, start: null),
      ('L', [x, mid + y]),
      ...arc(left, mid + y, r / 2, y, 0, -quarter, start: null),
      ...arc(left, mid - y, r / 2, y, quarter, -quarter, start: null),
      ('L', [x, y]),
      ...arc(right, y, r / 2, y, 2 * quarter, quarter, start: null),
    ];
  }

  ShapePath leftBracket(double right, double y) => [
        ('M', [right, h]),
        ...arc(right, h - y, right, y, quarter, quarter, start: null),
        ('L', [0, y]),
        ...arc(right, y, right, y, 2 * quarter, quarter, start: null),
      ];

  double angle(String k, double def) => adj(k, def) / 60000 * math.pi / 180;
  ShapePath sweep(double a, double b, int kind) {
    var s = b - a;
    while (s <= 0) {
      s += 4 * quarter;
    }
    return [
      ...arc(cx, cy, cx, cy, a, s),
      if (kind == 2) ('L', [cx, cy]),
      if (kind > 0) ('Z', const []),
    ];
  }

  switch (name) {
    case 'pentagon':
      return regular(5);
    case 'heptagon':
      return regular(7);
    case 'decagon':
      return regular(10, from: 0);
    case 'dodecagon':
      return regular(12, from: quarter / 6);
    case 'octagon':
      final d = ss * part('adj', 29289);
      return corners([d, d, d, d], snip: true);
    case 'star4':
      return star(4, 12500);
    case 'star6':
      return star(6, 28868);
    case 'star7':
      return star(7, 34601);
    case 'star8':
      return star(8, 37500);
    case 'star10':
      return star(10, 42533);
    case 'star12':
      return star(12, 37500);
    case 'star16':
      return star(16, 37500);
    case 'star24':
      return star(24, 37500);
    case 'star32':
      return star(32, 37500);
    case 'heart':
      return [
        ('M', [cx, h / 4]),
        ('C', [cx + w * 10 / 48, -h / 3, cx + w * 49 / 48, h / 4, cx, h]),
        ('C', [cx - w * 49 / 48, h / 4, cx - w * 10 / 48, -h / 3, cx, h / 4]),
        ('Z', const []),
      ];
    case 'lightningBolt':
      return poly([
        for (final (i, v) in const [
          8472, 0, 12860, 6080, 11050, 6797, 16577, 12007, 14767, 12877, 21600, 21600, //
          10012, 14915, 12222, 13987, 5022, 9705, 7602, 8382, 0, 3890,
        ].indexed)
          v / 21600 * (i.isEven ? w : h),
      ]);
    case 'moon':
      final d = w * part('adj', 50000);
      return [
        ...arc(w, cy, w, cy, quarter, 2 * quarter),
        ...arc(w, cy, w - d, cy, 3 * quarter, -2 * quarter, start: null),
        ('Z', const []),
      ];
    case 'sun':
      final d = part('adj', 25000);
      return [
        ...oval(cx, cy, w * (0.5 - d), h * (0.5 - d)),
        for (var k = 0; k < 8; k++)
          ...() {
            final a = k * quarter / 2, r = 0.5 - d * 0.75, half = 0.18;
            return poly([
              cx + w / 2 * math.cos(a), cy + h / 2 * math.sin(a), //
              cx + w * r * math.cos(a + half), cy + h * r * math.sin(a + half),
              cx + w * r * math.cos(a - half), cy + h * r * math.sin(a - half),
            ]);
          }(),
      ];
    case 'cloud' || 'cloudCallout':
      final out = <(String, List<double>)>[('M', [3900.0, 14370.0])];
      var px = 3900.0, py = 14370.0;
      for (final (rx, ry, st, sw) in const [
        (6753.0, 9190.0, -11429249, 7426832), (5333.0, 7267.0, -8646143, 5396714), //
        (4365.0, 5945.0, -8748475, 5983381), (4857.0, 6595.0, -7859164, 7034504),
        (5333.0, 7273.0, -4722533, 6541615), (6775.0, 9220.0, -2776035, 7816140),
        (5785.0, 7867.0, 37501, 6842000), (6752.0, 9215.0, 1347096, 6910353),
        (7720.0, 10543.0, 3974558, 4542661), (4360.0, 5918.0, -16496525, 8804134),
        (4345.0, 5945.0, -14809710, 9151131),
      ]) {
        // Sudutnya diukur di elips, bukan di lingkaran satuannya.
        double real(int v) {
          final r = v / 60000 * math.pi / 180, turns = (r / (4 * quarter)).roundToDouble() * 4 * quarter;
          return turns + math.atan2(rx * math.sin(r), ry * math.cos(r));
        }

        final a = real(st), s = real(st + sw) - a;
        final x = px - rx * math.cos(a), y = py - ry * math.sin(a);
        out.addAll(arc(x, y, rx, ry, a, s, start: null));
        px = x + rx * math.cos(a + s);
        py = y + ry * math.sin(a + s);
      }
      return [
        for (final (op, v) in out) (op, [for (final (i, n) in v.indexed) n / 43200 * (i.isEven ? w : h)]),
        ('Z', const []),
        if (name == 'cloudCallout')
          ...() {
            // Tiga gelembung dari ujung ekor menuju awan.
            final tx = cx + w * part('adj1', -20833), ty = cy + h * part('adj2', 62500);
            final a = math.atan2((ty - cy) * w, (tx - cx) * h);
            final gx = cx + cx * math.cos(a) - tx, gy = cy + cy * math.sin(a) - ty;
            final len = math.max(0.01, math.sqrt(gx * gx + gy * gy)), g = (len - ss * 6600 / 21600) / 3;
            final near = (g + ss * 1800 / 21600) / len, far = (ss * 4800 / 21600 + 2 * g) / len;
            return [
              ...oval(tx + gx * far, ty + gy * far, ss / 12, ss / 12),
              ...oval(tx + gx * near, ty + gy * near, ss / 18, ss / 18),
              ...oval(tx, ty, ss / 36, ss / 36),
            ];
          }(),
      ];
    case 'smileyFace':
      return [
        ...oval(cx, cy, cx, cy),
        ...oval(w * 0.345, h * 0.352, w * 0.052, h * 0.052),
        ...oval(w * 0.655, h * 0.352, w * 0.052, h * 0.052),
        ('M', [w * 0.23, h * 0.717]),
        ('C', [w * 0.39, h * 0.84, w * 0.61, h * 0.84, w * 0.77, h * 0.717]),
        ('C', [w * 0.61, h * 0.84, w * 0.39, h * 0.84, w * 0.23, h * 0.717]),
      ];
    case 'donut':
      final d = ss * part('adj', 25000);
      return [...oval(cx, cy, cx, cy), ...oval(cx, cy, math.max(0, cx - d), math.max(0, cy - d), back: true)];
    case 'noSmoking':
      final d = ss * part('adj', 18750), rx = cx - d, ry = cy - d, a = math.asin((d / 2 / math.min(rx, ry)).clamp(0, 1));
      return [
        ...oval(cx, cy, cx, cy),
        ...arc(cx, cy, rx, ry, quarter / 2 + a, 2 * quarter - 2 * a).reversedPath(),
        ...arc(cx, cy, rx, ry, 2.5 * quarter + a, 2 * quarter - 2 * a).reversedPath(),
      ];
    case 'frame':
      final d = ss * part('adj1', 12500);
      return [...poly([0, 0, w, 0, w, h, 0, h]), ...poly([d, d, d, h - d, w - d, h - d, w - d, d])];
    case 'bevel':
      final d = ss * part('adj', 12500);
      return [
        ...poly([0, 0, w, 0, w, h, 0, h]),
        ...poly([d, d, w - d, d, w - d, h - d, d, h - d]),
        for (final (x, y, a, b) in [(0.0, 0.0, d, d), (w, 0.0, w - d, d), (w, h, w - d, h - d), (0.0, h, d, h - d)])
          ...poly([x, y, a, b], close: false),
      ];
    case 'halfFrame':
      final a = ss * part('adj1', 33333), b = ss * part('adj2', 33333);
      return poly([0, 0, w, 0, w - a * w / h, a, b, a, b, h - b * h / w, 0, h]);
    case 'corner':
      final a = ss * part('adj1', 50000), b = ss * part('adj2', 50000);
      return poly([0, 0, b, 0, b, h - a, w, h - a, w, h, 0, h]);
    case 'diagStripe':
      final a = part('adj', 50000);
      return poly([0, h * a, w * a, 0, w, 0, 0, h]);
    case 'plaque':
      final d = ss * part('adj', 16667);
      return corners([d, d, d, d], dent: true);
    case 'snip1Rect':
      return corners([0, ss * part('adj', 16667), 0, 0], snip: true);
    case 'snip2SameRect':
      final a = ss * part('adj1', 16667), b = ss * part('adj2', 0);
      return corners([a, a, b, b], snip: true);
    case 'snip2DiagRect':
      final a = ss * part('adj1', 0), b = ss * part('adj2', 16667);
      return corners([a, b, a, b], snip: true);
    case 'snipRoundRect':
      final r = ss * part('adj1', 16667), d = ss * part('adj2', 16667);
      return [
        ('M', [0, r]),
        ...arc(r, r, r, r, 2 * quarter, quarter, start: null),
        ('L', [w - d, 0]),
        ('L', [w, d]),
        ('L', [w, h]),
        ('L', [0, h]),
        ('Z', const []),
      ];
    case 'nonIsoscelesTrapezoid':
      return poly([ss * part('adj1', 25000), 0, w - ss * part('adj2', 25000), 0, w, h, 0, h]);
    case 'round1Rect':
      return corners([0, ss * part('adj', 16667), 0, 0]);
    case 'round2SameRect':
      final a = ss * part('adj1', 16667), b = ss * part('adj2', 0);
      return corners([a, a, b, b]);
    case 'round2DiagRect':
      final a = ss * part('adj1', 16667), b = ss * part('adj2', 0);
      return corners([a, b, a, b]);
    case 'foldedCorner':
      final d = ss * part('adj', 16667);
      return [
        ...poly([0, 0, w, 0, w, h - d, w - d, h, 0, h]),
        ...poly([w - d, h, w - d * 0.8, h - d * 0.8, w, h - d], close: false),
      ];
    case 'can' || 'flowChartMagneticDisk':
      final y = name == 'can' ? ss * part('adj', 25000) / 2 : h / 6;
      return [
        ('M', [0, y]),
        ...arc(cx, y, cx, y, 2 * quarter, 2 * quarter, start: null),
        ('L', [w, h - y]),
        ...arc(cx, h - y, cx, y, 0, 2 * quarter, start: null),
        ('Z', const []),
        ...arc(cx, y, cx, y, 0, 2 * quarter),
      ];
    case 'flowChartMagneticDrum':
      final x = w / 6;
      return [
        ('M', [x, 0]),
        ('L', [w - x, 0]),
        ...arc(w - x, cy, x, cy, 3 * quarter, 2 * quarter, start: null),
        ('L', [x, h]),
        ...arc(x, cy, x, cy, quarter, 2 * quarter, start: null),
        ('Z', const []),
        ...arc(w - x, cy, x, cy, quarter, 2 * quarter),
      ];
    case 'cube':
      final d = ss * part('adj', 25000);
      return [
        ...poly([0, d, d, 0, w, 0, w, h - d, w - d, h, 0, h]),
        ...poly([0, d, w - d, d, w - d, h], close: false),
        ...poly([w - d, d, w, 0], close: false),
      ];
    case 'leftRightArrow' || 'upDownArrow':
      final up = name == 'upDownArrow', len = up ? h : w, wide = up ? w : h;
      final t = wide * part('adj1', 50000) / 2, d = math.min(ss * part('adj2', 50000), len / 2), m = wide / 2;
      final p = [
        0.0, m, d, 0.0, d, m - t, len - d, m - t, len - d, 0.0, len, m, //
        len - d, wide, len - d, m + t, d, m + t, d, wide,
      ];
      return poly([for (var i = 0; i < p.length; i += 2) ...(up ? [p[i + 1], p[i]] : [p[i], p[i + 1]])]);
    case 'notchedRightArrow' || 'stripedRightArrow':
      final t = h * part('adj1', 50000) / 2, d = math.min(ss * part('adj2', 50000), w);
      final tail = name == 'notchedRightArrow' ? t * d / cy : 0.0, x = name == 'notchedRightArrow' ? 0.0 : ss * 5 / 32;
      return [
        ...poly([x, cy - t, w - d, cy - t, w - d, 0, w, cy, w - d, h, w - d, cy + t, x, cy + t, if (tail > 0) ...[tail, cy]]),
        if (tail == 0) ...[
          ...poly([0, cy - t, ss / 32, cy - t, ss / 32, cy + t, 0, cy + t]),
          ...poly([ss / 16, cy - t, ss / 8, cy - t, ss / 8, cy + t, ss / 16, cy + t]),
        ],
      ];
    case 'quadArrow':
      final a = ss * part('adj1', 22500) / 2, b = ss * part('adj2', 22500), c = ss * part('adj3', 22500);
      return poly([
        0, cy, c, cy - b, c, cy - a, cx - a, cy - a, cx - a, c, cx - b, c, cx, 0, cx + b, c, cx + a, c, //
        cx + a, cy - a, w - c, cy - a, w - c, cy - b, w, cy, w - c, cy + b, w - c, cy + a, cx + a, cy + a,
        cx + a, h - c, cx + b, h - c, cx, h, cx - b, h - c, cx - a, h - c, cx - a, cy + a, c, cy + a, c, cy + b,
      ]);
    case 'mathPlus':
      final dx = w * 0.36745, dy = h * 0.36745, t = ss * part('adj1', 23520) / 2;
      return poly([
        cx - dx, cy - t, cx - t, cy - t, cx - t, cy - dy, cx + t, cy - dy, cx + t, cy - t, cx + dx, cy - t, //
        cx + dx, cy + t, cx + t, cy + t, cx + t, cy + dy, cx - t, cy + dy, cx - t, cy + t, cx - dx, cy + t,
      ]);
    case 'mathMinus':
      final dx = w * 0.36745, t = h * part('adj1', 23520) / 2;
      return poly([cx - dx, cy - t, cx + dx, cy - t, cx + dx, cy + t, cx - dx, cy + t]);
    case 'mathEqual':
      final dx = w * 0.36745, t = h * part('adj1', 23520), gap = h * part('adj2', 11760) / 2;
      return [
        ...poly([cx - dx, cy - gap - t, cx + dx, cy - gap - t, cx + dx, cy - gap, cx - dx, cy - gap]),
        ...poly([cx - dx, cy + gap, cx + dx, cy + gap, cx + dx, cy + gap + t, cx - dx, cy + gap + t]),
      ];
    case 'mathMultiply':
      final t = ss * part('adj1', 23520) / 2, a = math.atan2(h, w), len = math.sqrt(w * w + h * h) * 0.5195 / 2;
      final c = math.cos(a), s = math.sin(a), m = t / s, n = t / c;
      return poly([
        cx - len * c - t * s, cy - len * s + t * c, cx - len * c + t * s, cy - len * s - t * c, cx, cy - n, //
        cx + len * c - t * s, cy - len * s - t * c, cx + len * c + t * s, cy - len * s + t * c, cx + m, cy,
        cx + len * c + t * s, cy + len * s - t * c, cx + len * c - t * s, cy + len * s + t * c, cx, cy + n,
        cx - len * c + t * s, cy + len * s + t * c, cx - len * c - t * s, cy + len * s - t * c, cx - m, cy,
      ]);
    case 'mathDivide':
      final dx = w * 0.36745, t = h * part('adj1', 23520) / 2, gap = h * part('adj2', 5880), r = h * part('adj3', 11760);
      return [
        ...oval(cx, cy - t - gap - r, r, r),
        ...poly([cx - dx, cy - t, cx + dx, cy - t, cx + dx, cy + t, cx - dx, cy + t]),
        ...oval(cx, cy + t + gap + r, r, r),
      ];
    case 'wedgeRectCallout':
      return callout(0);
    case 'wedgeRoundRectCallout':
      return callout(ss * part('adj3', 16667));
    case 'wedgeEllipseCallout':
      final tx = cx + w * part('adj1', -20833), ty = cy + h * part('adj2', 62500);
      final a = math.atan2((ty - cy) * w, (tx - cx) * h), half = 11 * math.pi / 180;
      return [
        ('M', [tx, ty]),
        ...arc(cx, cy, cx, cy, a + half, 4 * quarter - 2 * half, start: 'L'),
        ('Z', const []),
      ];
    case 'leftBracket':
      return leftBracket(w, ss * part('adj', 8333));
    case 'rightBracket':
      return mirror(leftBracket(w, ss * part('adj', 8333)));
    case 'leftBrace':
      return leftBrace(0, w);
    case 'rightBrace':
      return mirror(leftBrace(0, w));
    case 'bracePair':
      final r = ss * part('adj', 8333), p = [
        ('M', [2 * r, h]),
        ...arc(2 * r, h - r, r, r, quarter, quarter, start: null),
        ('L', [r, cy + r]),
        ...arc(0, cy + r, r, r, 0, -quarter, start: null),
        ...arc(0, cy - r, r, r, quarter, -quarter, start: null),
        ('L', [r, r]),
        ...arc(2 * r, r, r, r, 2 * quarter, quarter, start: null),
      ];
      return [...p, ...mirror(p)];
    case 'blockArc':
      final d = ss * part('adj3', 25000), from = angle('adj1', 10800000);
      var turn = angle('adj2', 0) - from;
      while (turn <= 0) {
        turn += 4 * quarter;
      }
      return [
        ...arc(cx, cy, cx, cy, from, turn),
        ...arc(cx, cy, cx - d, cy - d, from + turn, -turn, start: 'L'),
        ('Z', const []),
      ];
    case 'rightArrowCallout' || 'leftArrowCallout' || 'upArrowCallout' || 'downArrowCallout':
      final tall = name.startsWith('up') || name.startsWith('down'), len = tall ? h : w, wide = tall ? w : h, m = wide / 2;
      final t = ss * part('adj1', 25000) / 2, a = ss * part('adj2', 25000), d = ss * part('adj3', 25000), b = len * part('adj4', 64977);
      final back = name.startsWith('left') || name.startsWith('up');
      final p = [
        0.0, 0.0, b, 0.0, b, m - t, len - d, m - t, len - d, m - a, len, m, //
        len - d, m + a, len - d, m + t, b, m + t, b, wide, 0.0, wide,
      ];
      return poly([
        for (var i = 0; i < p.length; i += 2)
          ...() {
            final u = back ? len - p[i] : p[i];
            return tall ? [p[i + 1], u] : [u, p[i + 1]];
          }(),
      ]);
    case 'bentArrow':
      final th = ss * part('adj1', 25000), aw = ss * part('adj2', 25000), ah = ss * part('adj3', 25000);
      final top = aw - th / 2, x = w - ah, r = math.max(th, math.min(ss * part('adj4', 43750), math.min(x, h - top)));
      final inner = r - th;
      return [
        ('M', [0, h]),
        ('L', [0, top + r]),
        ...arc(r, top + r, r, r, 2 * quarter, quarter, start: null),
        ('L', [x, top]),
        ('L', [x, 0]),
        ('L', [w, aw]),
        ('L', [x, 2 * aw]),
        ('L', [x, top + th]),
        ('L', [th + inner, top + th]),
        ...arc(th + inner, top + r, inner, inner, 3 * quarter, -quarter, start: null),
        ('L', [th, h]),
        ('Z', const []),
      ];
    case 'uturnArrow':
      final th = ss * part('adj1', 25000), aw = ss * part('adj2', 25000), ah = ss * part('adj3', 25000);
      final tip = h * part('adj5', 75000), y = tip - ah, right = w - aw + th / 2, mid = w - aw;
      final r = math.max(th, math.min(ss * part('adj4', 43750), right / 2)), inner = r - th;
      return [
        ('M', [0, h]),
        ('L', [0, r]),
        ...arc(r, r, r, r, 2 * quarter, quarter, start: null),
        ('L', [right - r, 0]),
        ...arc(right - r, r, r, r, 3 * quarter, quarter, start: null),
        ('L', [right, y]),
        ('L', [w, y]),
        ('L', [mid, tip]),
        ('L', [mid - aw, y]),
        ('L', [right - th, y]),
        ('L', [right - th, r]),
        ...arc(right - r, r, inner, inner, 0, -quarter, start: null),
        ('L', [r, th]),
        ...arc(r, r, inner, inner, 3 * quarter, -quarter, start: null),
        ('L', [th, h]),
        ('Z', const []),
      ];
    case 'leftUpArrow':
      final t = ss * part('adj1', 25000) / 2, a = ss * part('adj2', 25000), d = ss * part('adj3', 25000);
      final x = w - a, y = h - a;
      return poly([
        0, y, d, y - a, d, y - t, x - t, y - t, x - t, d, x - a, d, x, 0, w, d, x + t, d, x + t, y + t, d, y + t, d, h, //
      ]);
    case 'bentUpArrow':
      final t = ss * part('adj1', 25000), a = ss * part('adj2', 25000), d = ss * part('adj3', 25000), x = w - a;
      return poly([
        0, h - t, x - t / 2, h - t, x - t / 2, d, x - a, d, x, 0, w, d, x + t / 2, d, x + t / 2, h, 0, h, //
      ]);
    case 'leftRightUpArrow':
      final t = ss * part('adj1', 25000) / 2, a = ss * part('adj2', 25000), d = ss * part('adj3', 25000), y = h - a;
      return poly([
        0, y, d, y - a, d, y - t, cx - t, y - t, cx - t, d, cx - a, d, cx, 0, cx + a, d, cx + t, d, cx + t, y - t, //
        w - d, y - t, w - d, y - a, w, y, w - d, h, w - d, y + t, d, y + t, d, h,
      ]);
    case 'irregularSeal1' || 'irregularSeal2':
      return poly([
        for (final (i, v) in (name == 'irregularSeal1' ? _seal1 : _seal2).indexed) v / 21600 * (i.isEven ? w : h),
      ]);
    case 'flowChartMultidocument':
      ShapePath sheet(List<(String, List<double>)> p) =>
          [for (final (op, v) in p) (op, [for (final (i, n) in v.indexed) n / 21600 * (i.isEven ? w : h)])];
      return sheet(const [
        ('M', [2972, 1815]), ('L', [2972, 0]), ('L', [21600, 0]), ('L', [21600, 14392]), //
        ('C', [20800, 14392, 20000, 14467, 20000, 14467]), ('L', [20000, 1815]), ('Z', []),
        ('M', [1532, 3675]), ('L', [1532, 1815]), ('L', [20000, 1815]), ('L', [20000, 16252]),
        ('C', [19298, 16252, 18595, 16352, 18595, 16352]), ('L', [18595, 3675]), ('Z', []),
        ('M', [0, 20782]), ('C', [9298, 23542, 9298, 18022, 18595, 18022]), ('L', [18595, 3675]), ('L', [0, 3675]),
        ('Z', []),
      ]);
    case 'flowChartPunchedTape':
      final rx = w / 4, ry = h / 10;
      return [
        ...arc(rx, ry, rx, ry, 2 * quarter, -2 * quarter),
        ...arc(3 * rx, ry, rx, ry, 2 * quarter, 2 * quarter, start: null),
        ('L', [w, h - ry]),
        ...arc(3 * rx, h - ry, rx, ry, 0, -2 * quarter, start: null),
        ...arc(rx, h - ry, rx, ry, 0, 2 * quarter, start: null),
        ('Z', const []),
      ];
    case 'flowChartMagneticTape':
      return [
        ...arc(cx, cy, cx, cy, quarter, 3.5 * quarter),
        ('L', [w, cy + cy * math.sqrt1_2]),
        ('L', [w, h]),
        ('Z', const []),
      ];
    case 'borderCallout1' || 'borderCallout2' || 'borderCallout3' || 'callout1' || 'callout2' || 'callout3' ||
          'accentCallout1' || 'accentCallout2' || 'accentCallout3' || 'accentBorderCallout1' || 'accentBorderCallout2' ||
          'accentBorderCallout3':
      final n = int.parse(name.substring(name.length - 1));
      final def = const [
        [18750.0, -8333.0, 112500.0, -38333.0],
        [18750.0, -8333.0, 18750.0, -16667.0, 112500.0, -46667.0],
        [18750.0, -8333.0, 18750.0, -16667.0, 100000.0, -16667.0, 112963.0, -8333.0],
      ][n - 1];
      final v = [for (final (i, d) in def.indexed) part('adj${i + 1}', d)];
      final boxed = filled || name.toLowerCase().contains('border');
      return [
        if (boxed) ...poly([0, 0, w, 0, w, h, 0, h]),
        if (!filled) ...poly([for (var i = 0; i < v.length; i += 2) ...[w * v[i + 1], h * v[i]]], close: false),
        if (!filled && name.startsWith('accent')) ...poly([w * v[1], 0, w * v[1], h], close: false),
      ];
    case 'bracketPair':
      final p = leftBracket(ss * part('adj', 16667), ss * part('adj', 16667));
      return [...p, ...mirror(p)];
    case 'arc':
      return sweep(angle('adj1', 16200000), angle('adj2', 0), 0);
    case 'pie':
      return sweep(angle('adj1', 0), angle('adj2', 16200000), 2);
    case 'chord':
      return sweep(angle('adj1', 2700000), angle('adj2', 16200000), 1);
    case 'teardrop':
      final d = part('adj', 100000);
      return [
        ...arc(cx, cy, cx, cy, 0, 3 * quarter),
        ('C', [cx + cx * d / 3 * 2, 0, cx + cx * d, cy - cy * d, cx + cx * d, cy - cy * d]),
        ('C', [cx + cx * d, cy - cy * d, w, cy - cy * d / 3 * 2, w, cy]),
        ('Z', const []),
      ];
    case 'wave':
      final y = h * part('adj1', 12500), d = y * 10 / 3;
      return [
        ('M', [0, y]),
        ('C', [w / 3, y - d, w * 2 / 3, y + d, w, y]),
        ('L', [w, h - y]),
        ('C', [w * 2 / 3, h - y + d, w / 3, h - y - d, 0, h - y]),
        ('Z', const []),
      ];
    case 'bentConnector2':
      return poly([0, 0, w, 0, w, h], close: false);
    case 'curvedConnector2':
      return [('M', [0, 0]), ('C', [cx, 0, w, cy, w, h])];
    case 'curvedConnector3':
      final x = w * part('adj1', 50000);
      return [
        ('M', [0, 0]),
        ('C', [x / 2, 0, x, h / 4, x, cy]),
        ('C', [x, h * 3 / 4, (x + w) / 2, h, w, h]),
      ];
    case 'flowChartPredefinedProcess':
      return [
        ...poly([0, 0, w, 0, w, h, 0, h]),
        ...poly([w / 8, 0, w / 8, h], close: false),
        ...poly([w * 7 / 8, 0, w * 7 / 8, h], close: false),
      ];
    case 'flowChartInternalStorage':
      return [
        ...poly([0, 0, w, 0, w, h, 0, h]),
        ...poly([w / 8, 0, w / 8, h], close: false),
        ...poly([0, h / 8, w, h / 8], close: false),
      ];
    case 'flowChartDocument':
      return [
        ('M', [0, 0]),
        ('L', [w, 0]),
        ('L', [w, h * 0.80194]),
        ('C', [cx, h * 0.80194, cx, h * 1.1075, 0, h * 0.93389]),
        ('Z', const []),
      ];
    case 'flowChartManualInput':
      return poly([0, h / 5, w, 0, w, h, 0, h]);
    case 'flowChartManualOperation':
      return poly([0, 0, w, 0, w * 0.8, h, w * 0.2, h]);
    case 'flowChartOffpageConnector':
      return poly([0, 0, w, 0, w, h * 0.8, cx, h, 0, h * 0.8]);
    case 'flowChartPunchedCard':
      return poly([0, h / 5, w / 5, 0, w, 0, w, h, 0, h]);
    case 'flowChartMerge':
      return poly([0, 0, w, 0, cx, h]);
    case 'flowChartCollate':
      return poly([0, 0, w, 0, cx, cy, w, h, 0, h, cx, cy]);
    case 'flowChartSort':
      return [...poly([0, cy, cx, 0, w, cy, cx, h]), ...poly([0, cy, w, cy], close: false)];
    case 'flowChartDelay':
      return [('M', [0, 0]), ('L', [cx, 0]), ...arc(cx, cy, cx, cy, 3 * quarter, 2 * quarter, start: null), ('L', [0, h]), ('Z', const [])];
    case 'flowChartDisplay':
      return [
        ('M', [0, cy]),
        ('L', [w / 6, 0]),
        ('L', [w * 5 / 6, 0]),
        ...arc(w * 5 / 6, cy, w / 6, cy, 3 * quarter, 2 * quarter, start: null),
        ('L', [w / 6, h]),
        ('Z', const []),
      ];
    case 'flowChartOnlineStorage':
      return [
        ('M', [w / 6, 0]),
        ('L', [w, 0]),
        ...arc(w, cy, w / 6, cy, 3 * quarter, -2 * quarter, start: null),
        ('L', [w / 6, h]),
        ...arc(w / 6, cy, w / 6, cy, quarter, 2 * quarter, start: null),
        ('Z', const []),
      ];
    case 'flowChartSummingJunction':
      final x = cx * math.sqrt1_2, y = cy * math.sqrt1_2;
      return [
        ...oval(cx, cy, cx, cy),
        ...poly([cx - x, cy - y, cx + x, cy + y], close: false),
        ...poly([cx + x, cy - y, cx - x, cy + y], close: false),
      ];
    case 'flowChartOr':
      return [...oval(cx, cy, cx, cy), ...poly([cx, 0, cx, h], close: false), ...poly([0, cy, w, cy], close: false)];
  }
  return null;
}

/// Membaca garis dari [docxFigures] dan menariknya ke ukuran bentuk.
ShapePath _figure(String text, double w, double h) {
  final out = <(String, List<double>)>[];
  for (final word in text.split(' ')) {
    final v = double.tryParse(word);
    if (v == null) {
      out.add((word, []));
    } else {
      out.last.$2.add(v * (out.last.$2.length.isEven ? w : h));
    }
  }
  return out;
}

const _seal1 = [
  10800, 5800, 14522, 0, 14155, 5325, 18380, 4457, 16702, 7315, 21097, 8137, 17607, 10475, 21600, 13290, 16837, 12942, //
  18145, 18095, 14020, 14457, 13247, 19737, 10532, 14935, 8485, 21600, 7715, 15627, 4762, 17617, 5667, 13937, 135, 14587,
  3722, 11775, 0, 8615, 4627, 7617, 370, 2295, 7312, 6320, 8352, 2295,
];
const _seal2 = [
  11462, 4342, 14790, 0, 14525, 5777, 18007, 3172, 16380, 6532, 21600, 6645, 16985, 9402, 18270, 11290, 16380, 12310, //
  18877, 15632, 14640, 14350, 14942, 17370, 12180, 15935, 11612, 18842, 9872, 17370, 8700, 19712, 7527, 18125, 4917, 21600,
  4805, 18240, 1285, 17825, 3330, 15370, 0, 12877, 3935, 11592, 1172, 8270, 5372, 7817, 4502, 3625, 8550, 6382, 9722, 1887,
];

/// Bagian bentuk yang di Word diterangkan (positif) atau digelapkan (negatif).
List<(ShapePath, double)> docxPresetShades(String name, double w, double h, Map<String, double> adjust) {
  final ss = math.min(w, h);
  double part(String k, double def) => (adjust[k] ?? def) / 100000;
  ShapePath poly(List<double> v) => [
        for (var i = 0; i < v.length; i += 2) (i == 0 ? 'M' : 'L', [v[i], v[i + 1]]),
        ('Z', const []),
      ];
  ShapePath oval(double x, double y, double rx, double ry) {
    const k = 0.5522847498;
    return [
      ('M', [x + rx, y]),
      ('C', [x + rx, y + ry * k, x + rx * k, y + ry, x, y + ry]),
      ('C', [x - rx * k, y + ry, x - rx, y + ry * k, x - rx, y]),
      ('C', [x - rx, y - ry * k, x - rx * k, y - ry, x, y - ry]),
      ('C', [x + rx * k, y - ry, x + rx, y - ry * k, x + rx, y]),
      ('Z', const []),
    ];
  }

  if (docxFigures[name] case (final fills, _)) {
    return [
      for (final (tint, p) in fills)
        if (tint != 0) (_figure(p, w, h), tint),
    ];
  }
  switch (name) {
    case 'can':
      final y = ss * part('adj', 25000) / 2;
      return [(oval(w / 2, y, w / 2, y), 0.4)];
    case 'cube':
      final d = ss * part('adj', 25000);
      return [(poly([0, d, d, 0, w, 0, w - d, d]), 0.2), (poly([w - d, d, w, 0, w, h - d, w - d, h]), -0.2)];
    case 'bevel':
      final d = ss * part('adj', 12500);
      return [
        (poly([0, 0, w, 0, w - d, d, d, d]), 0.2),
        (poly([0, h, d, h - d, w - d, h - d, w, h]), -0.2),
        (poly([0, 0, d, d, d, h - d, 0, h]), 0.4),
        (poly([w, 0, w, h, w - d, h - d, w - d, d]), -0.4),
      ];
    case 'foldedCorner':
      final d = ss * part('adj', 16667);
      return [(poly([w - d, h, w - d * 0.8, h - d * 0.8, w, h - d]), -0.2)];
    case 'smileyFace':
      return [
        (oval(w * 0.345, h * 0.352, w * 0.052, h * 0.052), -0.2),
        (oval(w * 0.655, h * 0.352, w * 0.052, h * 0.052), -0.2),
      ];
  }
  return const [];
}

extension on ShapePath {
  /// Potongan busur tertutup yang arahnya dibalik, supaya menjadi lubang.
  ShapePath reversedPath() {
    final pts = <(double, double)>[
      for (final (_, v) in this)
        for (var i = 0; i < v.length; i += 2) (v[i], v[i + 1]),
    ].reversed.toList();
    return [
      ('M', [pts.first.$1, pts.first.$2]),
      for (var i = 1; i + 2 < pts.length; i += 3)
        ('C', [pts[i].$1, pts[i].$2, pts[i + 1].$1, pts[i + 1].$2, pts[i + 2].$1, pts[i + 2].$2]),
      ('Z', const []),
    ];
  }
}
