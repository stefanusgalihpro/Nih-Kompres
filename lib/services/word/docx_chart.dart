import 'dart:math' as math;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:vector_math/vector_math_64.dart' show Matrix4;
import 'docx_model.dart';

/// Huruf untuk teks grafik.
typedef ChartFont = ({pw.Font Function(DocxRunStyle) font, double Function(String, DocxRunStyle) width});

/// Menggambar grafik Word (batang, garis, area, lingkaran, sebar). Letak
/// judul, sumbu, dan legenda memakai ukuran yang dibaca dari keluaran Word.
class DocxChartWidget extends pw.Widget {
  final DocxChart chart;
  final double width, height;
  final ChartFont text;
  DocxChartWidget(this.chart, this.width, this.height, this.text);

  late pw.Context _ctx;
  PdfGraphics get _g => _ctx.canvas;
  double _left = 0, _top = 0;

  @override
  void layout(pw.Context context, pw.BoxConstraints constraints, {bool parentUsesSize = false}) {
    box = PdfRect(0, 0, width, height);
  }

  // Koordinat dari pojok kiri atas grafik, y ke bawah.
  double _x(double x) => _left + x;
  double _y(double y) => _top - y;

  static double _line(DocxRunStyle s) => s.size * 1.2207;
  static double _ascent(DocxRunStyle s) => s.size * 0.952;
  double _w(String t, DocxRunStyle s) => text.width(t, s);

  static PdfColor _c(int v) => PdfColor.fromInt(v);

  void _text(String t, DocxRunStyle s, double x, double top) {
    if (t.isEmpty) return;
    _g
      ..setFillColor(_c(s.color ?? 0xFF000000))
      ..drawString(text.font(s).getFont(_ctx), s.size, t, _x(x), _y(top + _ascent(s)));
  }

  void _textUp(String t, DocxRunStyle s, double x, double middle) {
    // Judul sumbu tegak, dibaca dari bawah ke atas.
    _g
      ..saveContext()
      ..setTransform(Matrix4.identity()
        ..translateByDouble(_x(x + _ascent(s)), _y(middle + _w(t, s) / 2), 0, 1)
        ..rotateZ(math.pi / 2))
      ..setFillColor(_c(s.color ?? 0xFF000000))
      ..drawString(text.font(s).getFont(_ctx), s.size, t, 0, 0)
      ..restoreContext();
  }

  void _segment(double x0, double y0, double x1, double y1, int color, double w) {
    _g
      ..setStrokeColor(_c(color))
      ..setLineWidth(w)
      ..drawLine(_x(x0), _y(y0), _x(x1), _y(y1))
      ..strokePath();
  }

  void _rect(double x, double y, double w, double h, int color) {
    _g
      ..setFillColor(_c(color))
      ..drawRect(_x(x), _y(y + h), w, h)
      ..fillPath();
  }

  @override
  void paint(pw.Context context) {
    super.paint(context);
    _ctx = context;
    _left = box!.left;
    _top = box!.top;
    final c = chart;
    _g.saveContext();
    if (c.background case final b?) _rect(0, 0, width, height, b);

    // Judul.
    var top = 7.5;
    if (c.title case final t? when t.isNotEmpty) {
      for (final line in t.split('\n')) {
        _text(line, c.titleStyle, (width - _w(line, c.titleStyle)) / 2, top);
        top += _line(c.titleStyle);
      }
    } else {
      top = 0;
    }
    top += 12.5;

    final round = c.series.first.kind == DocxChartKind.pie || c.series.first.kind == DocxChartKind.doughnut;
    final (bottom, left, right) = _legend(round);
    if (round) {
      _pie(left, top, right, height - bottom - (bottom > 0 ? 13.45 : 12.5));
    } else {
      _axes(left, top, right, height - bottom - (bottom > 0 ? 8.93 : 9.45));
    }
    if (c.border case final b?) {
      _g
        ..setStrokeColor(_c(b))
        ..setLineWidth(0.75)
        ..setLineDashPattern()
        ..drawRect(_x(0), _y(height), width, height)
        ..strokePath();
    }
    _g.restoreContext();
  }

  // ---------- Legenda ----------

  /// Menggambar legenda; mengembalikan ruang yang dipakainya di bawah, serta
  /// batas kiri dan kanan yang tersisa.
  (double, double, double) _legend(bool round) {
    final c = chart, s = c.legendStyle;
    if (c.legend == null) return (0, 0, width);
    final entries = <(String, int, bool)>[
      if (round)
        for (final (k, n) in c.categories.indexed) (n, c.series.first.pointColors[k] ?? c.series.first.color, false)
      else
        for (final e in c.series) (e.name, e.color, e.line > 0),
    ];
    if (entries.isEmpty) return (0, 0, width);
    final sym = s.size * 0.549;
    double lead(bool line) => line ? 21.27 : 7.08 * s.size / 9;
    double item((String, int, bool) e) => lead(e.$3) + _w(e.$1, s);
    // Kotak legenda lingkaran bergaris tepi putih seperti potongannya.
    void draw((String, int, bool) e, double x, double y) {
      final base = y + _ascent(s);
      if (e.$3) {
        _segment(x, base - 2.6 * s.size / 9, x + 19.2, base - 2.6 * s.size / 9, e.$2, 2.25);
      } else {
        _rect(x, base - sym - 0.1, sym, sym, e.$2);
        if (round) {
          _g
            ..setStrokeColor(PdfColors.white)
            ..setLineWidth(1.5)
            ..drawRect(_x(x), _y(base - 0.1), sym, sym)
            ..strokePath();
        }
      }
      _text(e.$1, s, x + lead(e.$3), y);
    }

    final side = c.legend == 'r' || c.legend == 'l' || c.legend == 'tr';
    if (side) {
      final w = entries.map(item).reduce(math.max);
      final pitch = _line(s) * 1.6;
      final x = c.legend == 'l' ? 9.0 : width - w - 9;
      var y = (height - pitch * entries.length) / 2;
      for (final e in entries) {
        draw(e, x, y + (pitch - _line(s)) / 2);
        y += pitch;
      }
      return c.legend == 'l' ? (0.0, x + w + 6, width) : (0.0, 0.0, x - 4);
    }
    // Berjajar; turun baris bila tidak muat.
    final rows = <List<(String, int, bool)>>[[]];
    var used = 0.0;
    double gap(bool line) => line ? 10.6 : 8.55 * s.size / 9;
    for (final e in entries) {
      if (rows.last.isNotEmpty && used + item(e) > width - 24) {
        rows.add([]);
        used = 0;
      }
      rows.last.add(e);
      used += item(e) + gap(e.$3);
    }
    final h = rows.length * _line(s);
    var y = c.legend == 't' ? 30.0 : height - 9.45 - h;
    for (final row in rows) {
      final total = row.fold(0.0, (a, e) => a + item(e)) + row.take(row.length - 1).fold(0.0, (a, e) => a + gap(e.$3));
      var x = (width - total) / 2 + 1.8;
      for (final e in row) {
        draw(e, x, y);
        x += item(e) + gap(e.$3);
      }
      y += _line(s);
    }
    return (c.legend == 't' ? 0 : 9.45 + h, 0, width);
  }

  // ---------- Lingkaran ----------

  void _pie(double left, double top, double right, double bottom) {
    final c = chart, ring = c.series.first.kind == DocxChartKind.doughnut;
    final cx = (left + right) / 2, cy = (top + bottom) / 2;
    final outer = math.max(4.0, math.min(right - left - 22, bottom - top) / 2);
    final hole = ring ? outer * (c.hole / 100).clamp(0.1, 0.9) : 0.0;
    final count = ring ? c.series.length : 1;
    final band = (outer - hole) / count;
    final labels = <(String, double, double)>[];
    for (var n = 0; n < count; n++) {
      final e = c.series[n];
      final r0 = hole + band * n, r1 = r0 + band;
      final total = e.values.fold(0.0, (a, v) => a + (v ?? 0).abs());
      if (total <= 0) continue;
      var a = c.firstAngle * math.pi / 180;
      for (final (k, v) in e.values.indexed) {
        final part = (v ?? 0).abs() / total;
        if (part <= 0) continue;
        final b = a + part * 2 * math.pi;
        void path() {
          _arc(cx, cy, r1, a, b, start: true);
          if (r0 > 0) {
            _arc(cx, cy, r0, b, a, start: false);
          } else if (part < 0.9999) {
            _g.lineTo(_x(cx), _y(cy));
          }
          _g.closePath();
        }

        path();
        _g
          ..setFillColor(_c(e.pointColors[k] ?? e.color))
          ..fillPath();
        path();
        _g
          ..setStrokeColor(PdfColors.white)
          ..setLineWidth(1.5)
          ..setLineJoin(PdfLineJoin.round)
          ..strokePath();
        final label = _label(e, k, v ?? 0, part);
        if (label != null) {
          final mid = (a + b) / 2, r = ring ? (r0 + r1) / 2 : outer * 0.65;
          labels.add((label, cx + r * math.sin(mid), cy - r * math.cos(mid)));
        }
        a = b;
      }
    }
    for (final (t, x, y) in labels) {
      _text(t, c.axisStyle, x - _w(t, c.axisStyle) / 2, y - _line(c.axisStyle) / 2);
    }
  }

  /// Busur dari sudut [a] ke [b] (0 di atas, searah jarum jam).
  void _arc(double cx, double cy, double r, double a, double b, {required bool start}) {
    final steps = math.max(1, ((b - a).abs() / (math.pi / 4)).ceil());
    final d = (b - a) / steps, k = 4 / 3 * math.tan(d / 4);
    (double, double) p(double t) => (_x(cx + r * math.sin(t)), _y(cy - r * math.cos(t)));
    final (x0, y0) = p(a);
    start ? _g.moveTo(x0, y0) : _g.lineTo(x0, y0);
    for (var i = 0; i < steps; i++) {
      final t0 = a + d * i, t1 = t0 + d;
      final (ax, ay) = p(t0);
      final (bx, by) = p(t1);
      _g.curveTo(ax + k * r * math.cos(t0), ay - k * r * math.sin(t0), bx - k * r * math.cos(t1), by + k * r * math.sin(t1),
          bx, by);
    }
  }

  // ---------- Sumbu, batang, garis ----------

  String? _label(DocxChartSeries e, int k, double v, double part) {
    final out = [
      if (e.showCategory && k < chart.categories.length) chart.categories[k],
      if (e.showValue) format(v, chart.numberFormat),
      if (e.showPercent) '${(part * 100).round()}%',
    ];
    return out.isEmpty ? null : out.join('; ');
  }

  /// Batas dan jarak sumbu nilai seperti pilihan otomatis Office.
  static (double, double, double) scale(List<double> values, double length, double lineHeight,
      {double? min, double? max, double? major}) {
    var lo = values.isEmpty ? 0.0 : values.reduce(math.min), hi = values.isEmpty ? 1.0 : values.reduce(math.max);
    if (hi == lo) {
      if (hi == 0) {
        hi = 1;
      } else if (hi > 0) {
        lo = 0;
      } else {
        hi = 0;
      }
    }
    final range = hi - lo;
    // Rentang yang sempit dibanding nilainya tidak dimulai dari nol.
    if (lo > 0 && range / hi > 1 / 6) lo = 0;
    if (hi < 0 && range / -lo > 1 / 6) hi = 0;
    final top = max ?? (hi <= 0 ? 0 : hi + 0.05 * (hi - lo)), low = min ?? (lo >= 0 && lo == 0 ? 0 : lo - 0.05 * (hi - lo));
    var step = major ?? 0;
    if (step <= 0) {
      final slots = math.max(1.0, length / (lineHeight * 1.5));
      final raw = (top - low) / slots;
      final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
      step = [1, 2, 5, 10].map((k) => k * mag).firstWhere((s) => s >= raw * 0.9999, orElse: () => 10 * mag);
    }
    return (min ?? (low / step + 1e-9).floor() * step, max ?? (top / step - 1e-9).ceil() * step, step);
  }

  static String format(double v, String code) {
    final f = code.split(';').first.replaceAll(RegExp(r'\[[^\]]*\]|"|\\'), '');
    final percent = f.contains('%');
    final n = percent ? v * 100 : v;
    String digits(String s) {
      final neg = s.startsWith('-'), parts = (neg ? s.substring(1) : s).split('.');
      final whole = parts[0].replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
      return '${neg ? '-' : ''}$whole${parts.length > 1 ? '.${parts[1]}' : ''}';
    }

    if (f == 'General' || !f.contains(RegExp(r'[0#]'))) {
      final s = n.toStringAsFixed(6);
      return s.contains('.') ? s.replaceFirst(RegExp(r'\.?0+$'), '') : s;
    }
    final decimals = RegExp(r'\.([0#]+)').firstMatch(f)?.group(1)?.length ?? 0;
    final body = f.contains(',') ? digits(n.toStringAsFixed(decimals)) : n.toStringAsFixed(decimals);
    final pre = RegExp(r'^[^0#,.]*').stringMatch(f) ?? '';
    final post = RegExp(r'[^0#,.]*$').stringMatch(f) ?? '';
    return '$pre$body$post';
  }

  void _axes(double left, double top, double right, double bottom) {
    final c = chart, s = c.axisStyle;
    final horizontal = c.series.every((e) => e.kind == DocxChartKind.bar);
    final scatter = c.series.every((e) => e.kind == DocxChartKind.scatter);
    final stacked = c.grouping == 'stacked' || c.grouping == 'percentStacked';
    final percent = c.grouping == 'percentStacked';
    bool piles(DocxChartSeries e) => stacked && e.kind != DocxChartKind.scatter;
    final n = math.max(c.categories.length, c.series.fold(0, (m, e) => math.max(m, e.values.length)));
    if (n == 0) return;
    final names = [for (var k = 0; k < n; k++) k < c.categories.length ? c.categories[k] : '${k + 1}'];

    // Nilai yang menentukan rentang sumbu.
    final totals = [
      for (var k = 0; k < n; k++)
        c.series.where(piles).fold(0.0, (a, e) => a + (k < e.values.length ? (e.values[k] ?? 0).abs() : 0)),
    ];
    final seen = <double>[];
    for (var k = 0; k < n; k++) {
      var up = 0.0, down = 0.0;
      for (final e in c.series) {
        final v = k < e.values.length ? e.values[k] : null;
        if (v == null) continue;
        if (!piles(e)) {
          seen.add(v);
          continue;
        }
        final part = percent ? (totals[k] == 0 ? 0.0 : v / totals[k]) : v;
        part >= 0 ? up += part : down += part;
        seen
          ..add(up)
          ..add(down);
      }
    }
    if (c.series.any((e) => e.kind != DocxChartKind.line && e.kind != DocxChartKind.scatter)) seen.add(0);
    final code = percent ? '0%' : c.numberFormat;

    // Judul sumbu mengambil tempat di tepi.
    final under = horizontal ? c.valueTitle : c.categoryTitle, beside = horizontal ? c.categoryTitle : c.valueTitle;
    if (under != null) bottom -= _line(s) + 4;
    var x0 = left + 6.5;
    if (beside != null) x0 += _line(s) + 6;
    var y1 = bottom;
    final labelBand = 5.71 + _line(s);
    if (horizontal ? c.showValues : c.showCategories) y1 -= labelBand;
    final x1 = right - 11;

    (double, double, double) range(double length) => percent && c.max == null
        ? (seen.any((v) => v < 0) ? -1.0 : 0.0, 1.0, 0.1 * math.max(1, (_line(s) * 15 / length).ceil()))
        : scale(seen, length, _line(s), min: c.min, max: c.max, major: c.major);
    var (lo, hi, step) = range(horizontal ? x1 - x0 : y1 - top);
    final ticks = [for (var v = lo, i = 0; v <= hi + step * 0.001 && i < 200; v = lo + step * ++i) v];
    final marks = [for (final v in ticks) format(v.abs() < step * 1e-6 ? 0 : v, code)];
    if (horizontal ? c.showCategories : c.showValues) {
      final widest = (horizontal ? names : marks).map((t) => _w(t, s)).fold(0.0, math.max);
      x0 += math.min(widest, (x1 - x0) * 0.5) + 8.34;
    }
    if (x1 - x0 < 10 || y1 - top < 10) return;

    double at(double v) {
      final f = hi == lo ? 0.0 : (v - lo) / (hi - lo);
      return horizontal ? x0 + f * (x1 - x0) : y1 - f * (y1 - top);
    }

    final zero = at(0.0.clamp(math.min(lo, hi), math.max(lo, hi)).toDouble());
    for (final (k, v) in ticks.indexed) {
      final p = at(v);
      if (c.gridColor != null) {
        horizontal ? _segment(p, top, p, y1, c.gridColor!, 0.75) : _segment(x0, p, x1, p, c.gridColor!, 0.75);
      }
      if (!c.showValues) continue;
      horizontal
          ? _text(marks[k], s, p - _w(marks[k], s) / 2, y1 + 5.71)
          : _text(marks[k], s, x0 - 8.34 - _w(marks[k], s), p - _line(s) / 2 - 0.5);
    }

    // Sumbu kategori.
    final span = horizontal ? y1 - top : x1 - x0;
    final slot = span / n;
    double center(int k) => horizontal ? y1 - slot * (k + 0.5) : x0 + slot * (k + 0.5);
    var (sx0, sx1, sxStep) = (0.0, 1.0, 1.0);
    if (scatter) {
      final xs = [for (final e in c.series) for (final v in e.xs) if (v != null) v];
      (sx0, sx1, sxStep) = scale(xs, x1 - x0, _line(s) * 2);
      for (var v = sx0; v <= sx1 + sxStep * 0.001; v += sxStep) {
        final x = x0 + (v - sx0) / (sx1 - sx0) * (x1 - x0), t = format(v, 'General');
        if (c.showCategories) _text(t, s, x - _w(t, s) / 2, y1 + 5.71);
      }
    } else if (c.showCategories) {
      final widest = names.map((t) => _w(t, s)).fold(0.0, math.max);
      // Nama yang tidak muat berdampingan dilewati berselang.
      final every = horizontal ? math.max(1, (_line(s) / slot).ceil()) : math.max(1, ((widest + 4) / slot).ceil());
      for (var k = 0; k < n; k += every) {
        final t = names[k];
        horizontal
            ? _text(t, s, x0 - 8.34 - _w(t, s), center(k) - _line(s) / 2)
            : _text(t, s, center(k) - _w(t, s) / 2, y1 + 5.71);
      }
    }

    // Area dulu, lalu batang, lalu garis.
    final bars = c.series.where((e) => e.kind == DocxChartKind.column || e.kind == DocxChartKind.bar).toList();
    final labels = <(String, double, double)>[];
    final base = List.filled(n, 0.0), baseDown = List.filled(n, 0.0);
    double share(int k, double v) => percent ? (totals[k] == 0 ? 0 : v / totals[k]) : v;

    for (final e in c.series.where((e) => e.kind == DocxChartKind.area)) {
      final upper = <(double, double)>[], lower = <(double, double)>[];
      for (var k = 0; k < n; k++) {
        final v = share(k, k < e.values.length ? e.values[k] ?? 0 : 0);
        final from = piles(e) ? base[k] : 0.0;
        // Area memenuhi sumbu dari tepi ke tepi.
        final x = n == 1 ? x0 : x0 + (x1 - x0) * k / (n - 1);
        upper.add((x, at(from + v)));
        lower.add((x, at(from)));
        if (piles(e)) base[k] += v;
      }
      final all = [...upper, ...lower.reversed];
      for (final (i, (x, y)) in all.indexed) {
        i == 0 ? _g.moveTo(_x(x), _y(y)) : _g.lineTo(_x(x), _y(y));
      }
      _g
        ..closePath()
        ..setFillColor(_c(e.color))
        ..fillPath();
    }

    if (bars.isNotEmpty) {
      final count = stacked ? 1 : bars.length;
      final overlap = stacked ? 0.0 : c.overlap / 100;
      final w = slot / (count - (count - 1) * overlap + c.gapWidth / 100);
      for (final (i, e) in bars.indexed) {
        for (var k = 0; k < n; k++) {
          final raw = k < e.values.length ? e.values[k] : null;
          if (raw == null) continue;
          final v = share(k, raw);
          final store = v >= 0 ? base : baseDown;
          final a = stacked ? at(store[k]) : zero, b = at(stacked ? store[k] + v : v.clamp(lo, hi).toDouble());
          if (stacked) store[k] += v;
          final offset = w * c.gapWidth / 200 + (stacked ? 0 : i * w * (1 - overlap));
          final color = e.pointColors[k] ?? e.color;
          final label = _label(e, k, raw, 0);
          if (horizontal) {
            final y = y1 - slot * k - offset - w;
            _rect(math.min(a, b), y, (a - b).abs(), w, color);
            if (label != null) {
              labels.add((label, stacked ? (a + b) / 2 - _w(label, s) / 2 : b + 3, y + w / 2 - _line(s) / 2));
            }
          } else {
            final x = x0 + slot * k + offset;
            _rect(x, math.min(a, b), w, (a - b).abs(), color);
            if (label != null) {
              labels.add((label, x + w / 2 - _w(label, s) / 2,
                  stacked ? (a + b) / 2 - _line(s) / 2 : (v >= 0 ? b - _line(s) - 2 : b + 2)));
            }
          }
        }
      }
    }
    if (c.axisColor != null) {
      horizontal ? _segment(zero, top, zero, y1, c.axisColor!, 0.75) : _segment(x0, zero, x1, zero, c.axisColor!, 0.75);
    }

    final pile = List.filled(n, 0.0);
    for (final e in c.series.where((e) => e.kind == DocxChartKind.line || e.kind == DocxChartKind.scatter)) {
      final runs = <List<(double, double)>>[[]];
      for (var k = 0; k < e.values.length; k++) {
        final raw = e.values[k];
        if (raw == null) {
          runs.add([]);
          continue;
        }
        var v = raw;
        if (piles(e)) v = pile[k] += share(k, raw);
        final double x;
        if (e.kind == DocxChartKind.scatter) {
          final xv = k < e.xs.length ? e.xs[k] ?? k + 1.0 : k + 1.0;
          x = x0 + (xv - sx0) / (sx1 - sx0) * (x1 - x0);
        } else {
          x = center(k);
        }
        runs.last.add((x, at(v)));
        final label = _label(e, k, raw, 0);
        if (label != null) labels.add((label, x + 4, at(v) - _line(s) / 2));
      }
      for (final run in runs) {
        if (run.isEmpty) continue;
        if (e.line > 0 && run.length > 1) {
          _g
            ..setStrokeColor(_c(e.color))
            ..setLineWidth(e.line)
            ..setLineCap(PdfLineCap.round)
            ..setLineJoin(PdfLineJoin.round)
            ..moveTo(_x(run[0].$1), _y(run[0].$2));
          for (var i = 1; i < run.length; i++) {
            final (x, y) = run[i];
            if (e.smooth) {
              final p0 = run[math.max(0, i - 2)], p1 = run[i - 1], p3 = run[math.min(run.length - 1, i + 1)];
              _g.curveTo(_x(p1.$1 + (x - p0.$1) / 6), _y(p1.$2 + (y - p0.$2) / 6), _x(x - (p3.$1 - p1.$1) / 6),
                  _y(y - (p3.$2 - p1.$2) / 6), _x(x), _y(y));
            } else {
              _g.lineTo(_x(x), _y(y));
            }
          }
          _g
            ..strokePath()
            ..setLineCap(PdfLineCap.butt);
        }
        if (e.marker) {
          for (final (x, y) in run) {
            _g
              ..setFillColor(_c(e.color))
              ..drawEllipse(_x(x), _y(y), 2.5, 2.5)
              ..fillPath();
          }
        }
      }
    }
    for (final (t, x, y) in labels) {
      _text(t, s, x, y);
    }
    if (under != null) _text(under, s, (x0 + x1 - _w(under, s)) / 2, bottom + 2);
    if (beside != null) _textUp(beside, s, left + 6.5, (top + y1) / 2);
  }
}
