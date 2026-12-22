// Potongan paragraf memakai konteks bersambung milik pw.RichText.
// ignore_for_file: invalid_use_of_protected_member
part of 'docx_pdf_renderer.dart';

/// Teks nomor catatan kaki di jalur yang menyusun baris sendiri (tab, samping
/// gambar), supaya letaknya tetap tercatat.
class _MathText extends DocxText {
  final MathLayout math;
  const _MathText(this.math, DocxRunStyle style) : super('\uFFFC', style);
}

class _NoteText extends DocxText {
  final int note;
  const _NoteText(this.note, super.text, super.style);
}

/// Area yang tidak boleh diisi teks: x dari tepi kiri area teks, y dari
/// atas paragraf.
class _Obstacle {
  final double left, right, top, bottom;
  /// Garis luar (bungkus ketat) dengan jarak kiri dan kanannya.
  final List<(double, double)> outline;
  final double padLeft, padRight;
  final String side;
  const _Obstacle(this.left, this.right, this.top, this.bottom,
      {this.outline = const [], this.padLeft = 0, this.padRight = 0, this.side = 'bothSides'});

  _Obstacle up(double dy) => _Obstacle(left, right, top - dy, bottom - dy,
      outline: [for (final (x, y) in outline) (x, y - dy)], padLeft: padLeft, padRight: padRight, side: side);

  /// Batas kiri dan kanan yang tertutup di antara [y0] dan [y1].
  (double, double)? at(double y0, double y1) {
    if (bottom <= y0 || top >= y1) return null;
    if (outline.length < 3) return (left, right);
    var a = double.infinity, b = -double.infinity;
    void see(double x) {
      a = math.min(a, x);
      b = math.max(b, x);
    }

    for (var i = 0; i < outline.length; i++) {
      final (xa, ya) = outline[i];
      final (xb, yb) = outline[(i + 1) % outline.length];
      if (ya >= y0 && ya <= y1) see(xa);
      for (final y in [y0, y1]) {
        if ((ya < y && yb > y) || (yb < y && ya > y)) see(xa + (xb - xa) * (y - ya) / (yb - ya));
      }
    }
    return a > b ? null : (a - padLeft, b + padRight);
  }
}

/// Menggambar [child] dengan geseran [dy] dari bawah kotak induk.
void _paintAt(pw.Context context, PdfRect box, pw.Widget child, double dx, double dy) {
  final mat = Matrix4.identity()..translateByDouble(box.left + dx, box.bottom + dy, 0, 1);
  context.canvas
    ..saveContext()
    ..setTransform(mat);
  child.paint(context);
  context.canvas.restoreContext();
}

/// Jarak antarparagraf. Di awal kolom baru hilang, seperti di Word.
class _Gap extends pw.Widget implements FlowGlue {
  final FlowState state;
  final double height;
  _Gap(this.state, this.height);

  @override
  void layout(pw.Context context, pw.BoxConstraints constraints, {bool parentUsesSize = false}) {
    box = PdfRect(0, 0, 0, state.atTop ? 0 : height);
  }
}

/// Paragraf yang harus satu halaman dengan paragraf berikutnya (judul) atau
/// yang semua barisnya harus bersama. Tingginya dilaporkan termasuk [need]
/// (ruang untuk awal paragraf berikutnya), jadi bila tidak cukup, seluruhnya
/// pindah ke halaman baru. [_Reclaim] sesudahnya mengembalikan ruang itu.
class _Keep extends pw.Widget {
  final FlowState state;
  final pw.Widget child;
  final double gap, need;
  _Keep(this.state, List<pw.Widget> children, this.gap, this.need)
      : child = pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: children);

  @override
  void layout(pw.Context context, pw.BoxConstraints constraints, {bool parentUsesSize = false}) {
    final lead = state.atTop ? 0.0 : gap;
    state.atTop = false;
    child.layout(context, pw.BoxConstraints(maxWidth: constraints.maxWidth), parentUsesSize: true);
    final b = child.box!;
    child.box = PdfRect(0, 0, b.width, b.height);
    box = PdfRect(0, 0, constraints.maxWidth, lead + b.height + need);
  }

  @override
  void paint(pw.Context context) {
    super.paint(context);
    _paintAt(context, box!, child, 0, need);
  }
}

/// Tinggi negatif: mengembalikan ruang cadangan [_Keep].
class _Reclaim extends pw.Widget {
  final double need;
  _Reclaim(this.need);

  @override
  void layout(pw.Context context, pw.BoxConstraints constraints, {bool parentUsesSize = false}) {
    box = PdfRect(0, 0, 0, -need);
  }
}

/// Paragraf dengan indentasi, label daftar ("1.", "•") yang menggantung di
/// kiri baris pertama, latar, garis samping, dan gambar mengambang miliknya.
/// Teksnya bisa bersambung ke kolom berikutnya.
class _Indent extends FlowSpan implements FlowAfter {
  final DocxPdfRenderer r;
  final double left, right, labelOffset;
  final pw.Widget? label;
  final pw.Widget child;
  /// Kontrol baris yatim, dengan tinggi tiap baris [step] dan jarak antar
  /// baris [extra] (tidak ada setelah baris terakhir).
  final bool widow;
  final double step, extra;
  /// Geseran baris pertama tiap halaman lanjutan; di awal paragraf geseran ini
  /// sudah ditaruh di atasnya.
  final double lead;
  /// Gambar mengambang milik paragraf ini dan ukuran kertasnya.
  final List<(DocxAnchor, pw.Widget)> anchors;
  final DocxPage page;
  /// Untuk baris paragraf yang disusun satu per satu: jarak baris ini dari
  /// atas paragraf, dan lapisan yang digambar (true belakang, false depan).
  final double anchorShift;
  final bool? anchorLayer;
  final int? shading;
  final DocxBorder? borderLeft, borderRight;
  @override
  final double after;
  Object? _start;
  double _all = 0;
  bool _empty = false, _done = true;

  _Indent(
    this.r, {
    required this.page,
    this.anchors = const [],
    this.anchorShift = 0,
    this.anchorLayer,
    this.after = 0,
    required this.left,
    required this.right,
    required this.child,
    this.label,
    this.labelOffset = 0,
    this.widow = false,
    this.step = 0,
    this.extra = 0,
    this.lead = 0,
    this.shading,
    this.borderLeft,
    this.borderRight,
  });

  @override
  bool get canSplit => child is pw.RichText;

  @override
  void begin(Object? position) => _start = position;

  @override
  Object? get end => _done ? null : (child as pw.RichText).saveContext().clone();

  @override
  bool get empty => _empty;

  @override
  double get hang => math.max(0, extra);

  /// Jarak di atas baris pertama potongan ini: potongan lanjutan memulai
  /// barisnya setelah jarak baris.
  double get _lead => _start == null ? 0 : extra;

  @override
  (double, double) lineAt(double y) {
    if (step <= 0) return (0, box!.height);
    final shift = _start == null ? 0.0 : lead;
    final k = math.max(0, ((y - shift - _lead) / step).floor());
    // Batas atas dikurangi jarak baris: baris sebelumnya masih muat utuh.
    return (
      math.max(0, shift + _lead + k * step - extra) + (k == 0 ? 0 : 0.05),
      shift + _lead + (k + 1) * step + 0.05,
    );
  }

  @override
  void layout(pw.Context context, pw.BoxConstraints constraints, {bool parentUsesSize = false}) {
    r._state.atTop = false;
    double? shown;
    final maxW = constraints.maxWidth.isFinite ? constraints.maxWidth : 500.0;
    final innerW = (maxW - left - right).clamp(10.0, math.max(10.0, maxW)).toDouble();
    final rt = child;
    _empty = false;
    _done = true;
    if (rt is pw.RichText) {
      pw.RichTextContext lay(double h) {
        // Selalu mulai dari posisi awal potongan ini.
        final at = _start;
        final ctx = rt.saveContext() as pw.RichTextContext;
        if (at == null) {
          ctx.apply(pw.RichTextContext());
        } else {
          rt.restoreContext(at as pw.RichTextContext);
        }
        rt.layout(context, pw.BoxConstraints(minWidth: innerW, maxWidth: innerW, maxHeight: h));
        return ctx;
      }

      final maxH = constraints.maxHeight - (_start == null ? 0 : lead);
      if (!maxH.isFinite) {
        _all = lay(maxH).endOffset;
      } else {
        final ctx = lay(maxH);
        final fit = ctx.endOffset, consumed = -ctx.startOffset;
        _done = fit >= _all - 0.01;
        _empty = !_done && fit <= consumed + 0.01;
        if (!_done && !_empty && widow && step > 0) {
          // Semua ukuran dihitung dari awal paragraf.
          final total = ((_all + extra) / step).round();
          final before = (consumed / step).round();
          final upTo = (fit / step).round();
          var keep = upTo;
          if (before == 0 && upTo == 1) {
            keep = 0; // satu baris pertama sendirian: pindah semua
          } else if (total - upTo == 1) {
            keep = upTo - 1; // satu baris terakhir sendirian: bawa satu baris
            if (before == 0 && keep < 2) keep = 0;
          }
          if (keep <= before) {
            _empty = true;
          } else if (keep != upTo) {
            shown = lay(keep * step - extra - consumed + 0.5).endOffset - consumed;
          }
        }
        // Kotak teks yang terpotong mengisi seluruh ruang; pakai tinggi barisnya.
        if (!_done && !_empty) shown ??= fit - consumed;
      }
    } else {
      child.layout(context, pw.BoxConstraints(minWidth: innerW, maxWidth: innerW));
    }
    final cb = child.box!;
    final textH = shown ?? cb.height;
    child.box = PdfRect(left, 0, cb.width, textH);
    label?.layout(context, pw.BoxConstraints(maxWidth: labelOffset > 0 ? labelOffset + left : maxW));
    for (final (a, img) in anchors) {
      img.layout(context, pw.BoxConstraints.tightFor(width: a.width, height: a.height));
    }
    box = PdfRect(0, 0, constraints.hasBoundedWidth ? maxW : cb.width + left + right, _empty ? 0 : textH + (_start == null ? 0 : lead));
  }

  @override
  void paint(pw.Context context) {
    super.paint(context);
    if (_empty) return;
    final h = box!.height, first = _start == null;
    context.canvas
      ..saveContext()
      ..setTransform(Matrix4.identity()..translateByDouble(box!.left, box!.bottom, 0, 1));
    // Latar dan garis samping mengisi sampai jarak baris di bawahnya.
    final low = _done ? -extra : 0.0;
    if (shading != null) {
      context.canvas
        ..setFillColor(DocxPdfRenderer._color(shading!))
        ..drawRect(left, low, box!.width - left - right, h - low)
        ..fillPath();
    }
    for (final (b, x) in [
      if (borderLeft case final b?) (b, left - b.space - b.width / 2),
      if (borderRight case final b?) (b, box!.width - right + b.space + b.width / 2),
    ]) {
      context.canvas
        ..setStrokeColor(DocxPdfRenderer._color(b.color))
        ..setLineWidth(b.width)
        ..drawLine(x, low, x, h)
        ..strokePath();
    }
    final drawAnchors = anchors.isNotEmpty && first && !r._state.probing;
    if (drawAnchors && anchorLayer != false) _paintAnchors(context, behind: true);
    child.paint(context);
    if (drawAnchors && anchorLayer != true) _paintAnchors(context, behind: false);
    final l = label;
    if (l != null && first) {
      final lx = (left - labelOffset).clamp(0, left).toDouble();
      final lb = l.box!;
      l.box = PdfRect(lx, h - lb.height, lb.width, lb.height);
      l.paint(context);
    }
    context.canvas.restoreContext();
  }

  /// Menggambar tanda tangan/stempel di posisinya. Koordinat setempat
  /// diubah dari posisi mutlak kertas memakai transformasi kanvas.
  void _paintAnchors(pw.Context context, {required bool behind}) {
    final m = context.canvas.getTransform();
    final ox = m.storage[12], oy = m.storage[13];
    final w = box!.width, h = box!.height;
    // Tepi atas paragraf diukur dari atas kertas.
    final paraTop = page.height - (oy + h) - anchorShift;
    for (final (a, img) in anchors) {
      r._anchorTops[a] = paraTop;
      if (a.behind != behind) continue;
      final iw = a.width, ih = a.height;
      final (hs, hz) = switch (a.hFrom) {
        'page' => (0.0, page.width),
        'margin' => (page.marginLeft, page.contentWidth),
        'leftMargin' || 'insideMargin' => (0.0, page.marginLeft),
        'rightMargin' || 'outsideMargin' => (page.width - page.marginRight, page.marginRight),
        _ => (ox, w), // kolom/karakter: area paragraf ini
      };
      final x = hs +
          (a.x ??
              switch (a.hAlign) {
                'center' => (hz - iw) / 2,
                'right' || 'outside' => hz - iw,
                _ => 0.0,
              });
      final (vs, vz) = page.verticalArea(a.vFrom) ?? (paraTop, 0.0); // paragraf/baris
      final top = vs +
          (a.y ??
              switch (a.vAlign) {
                'center' => (vz - ih) / 2,
                'bottom' || 'outside' => vz - ih,
                _ => 0.0,
              });
      final (dx, dy) = r._artShift(a.box, a.x == null ? a.hAlign : null, a.y == null ? a.vAlign : null);
      img.box = PdfRect(x + dx - ox, page.height - top - dy - ih - oy, iw, ih);
      img.paint(context);
    }
  }
}

extension on DocxPage {
  /// Awal dan panjang area acuan tegak, atau null untuk paragraf/baris.
  (double, double)? verticalArea(String from) => switch (from) {
        'page' => (0.0, height),
        'margin' => (marginTop, height - marginTop - marginBottom),
        'topMargin' => (0.0, marginTop),
        'bottomMargin' => (height - marginBottom, marginBottom),
        _ => null,
      };
}

// ---------- Tabel ----------

/// Sel yang digabung ke bawah: isinya digambar di seluruh tinggi gabungan.
class _Merge {
  final int first;
  late int last = first;
  final _RowCell cell;
  final Map<int, double> heights = {};
  final Map<int, int> columns = {};
  _Merge(this.first, this.cell);

  double heightTo(int row) {
    var h = 0.0;
    for (var r = first; r < row; r++) {
      h += heights[r] ?? 0;
    }
    return h;
  }
}

class _RowCell {
  final DocxCell cell;
  final double x, width;
  final List<pw.Widget> children;
  _Merge? merge;
  FlowFill fill = const FlowFill([], 0, null);
  _RowCell(this.cell, this.x, this.width, this.children);

  double get inner => math.max(10.0, width - cell.padLeft - cell.padRight);
}

/// Satu baris tabel. Baris yang tidak muat boleh dipotong: tiap selnya
/// bersambung sendiri-sendiri di kolom berikutnya.
class _TableRow extends FlowSpan implements FlowTableRow {
  final DocxPdfRenderer r;
  final int index;
  final DocxRow row;
  final List<_RowCell> cells;
  final bool last;
  @override
  final List<pw.Widget> repeated;
  _TableRow(this.r, this.index, this.row, this.cells, this.repeated, {required this.last});

  List<FlowPosition?>? _start;
  bool _empty = false, _done = true;
  double _content = 0;

  @override
  bool get canSplit => !row.cantSplit && !row.exact && !row.header;

  @override
  void begin(Object? position) => _start = position as List<FlowPosition?>?;

  @override
  Object? get end => _done ? null : [for (final c in cells) c.fill.next];

  @override
  bool get empty => _empty;

  @override
  (double, double) lineAt(double y) => (0, box!.height);

  @override
  void placed(int column) {
    for (final c in cells) {
      c.merge?.columns[index] = column;
    }
  }

  static double _w(DocxBorder? b) => b?.width ?? 0;
  double get _borderTop => cells.fold(0.0, (m, c) => math.max(m, _w(c.cell.borderTop)));
  double get _borderBottom => cells.fold(0.0, (m, c) => math.max(m, _w(c.cell.borderBottom)));

  @override
  void layout(pw.Context context, pw.BoxConstraints constraints, {bool parentUsesSize = false}) {
    final continued = _start != null;
    r._state.atTop = false;
    // Garis atas menambah tinggi baris; garis bawah hanya di akhir tabel.
    final top = _borderTop;
    final limit = constraints.maxHeight;
    _done = true;
    _empty = false;
    var h = 0.0;
    for (final (k, c) in cells.indexed) {
      final start = continued ? _start![k] : const FlowPosition(0);
      if (start == null || c.cell.mergedContinue) {
        c.fill = const FlowFill([], 0, null);
        continue;
      }
      final pads = c.cell.padTop + c.cell.padBottom;
      c.fill = r._filler.fill(context, c.children, start, c.inner, limit - pads - top - (limit.isFinite ? _borderBottom : 0),
          top: continued);
      if (c.fill.next != null) {
        _done = false;
        // Setiap sel harus menampung setidaknya satu baris isinya.
        if (!c.fill.placed.any((p) => p.height > 0.001)) _empty = true;
      }
      if (c.merge == null || c.merge!.last == index) h = math.max(h, c.fill.height + pads);
    }
    for (final c in cells) {
      final m = c.merge;
      // Sisa isi sel gabungan jatuh ke baris terakhirnya.
      if (m == null || m.last != index || m.first == index) continue;
      final need = m.cell.fill.height + m.cell.cell.padTop + m.cell.cell.padBottom - m.heightTo(index);
      h = math.max(h, need - top);
    }
    final min = row.height;
    if (min != null && !continued && _done) {
      if (row.exact) {
        h = min;
      } else {
        // Isi muat tetapi tinggi minimalnya tidak: pindah utuh.
        if (min > h && top + min > limit + 0.01) _empty = true;
        h = math.max(h, min);
      }
    }
    _content = h;
    for (final c in cells) {
      c.merge?.heights[index] = top + h;
    }
    box = PdfRect(0, 0, constraints.hasBoundedWidth ? constraints.maxWidth : 0,
        _empty ? 0 : top + h + (last || !_done ? _borderBottom : 0));
  }

  @override
  void paint(pw.Context context) {
    super.paint(context);
    if (_empty) return;
    final g = context.canvas;
    final x0 = box!.left, y1 = box!.top, top = _borderTop;
    final full = top + _content;
    // Latar semua sel dulu, supaya tidak menutupi isi sel gabungan.
    for (final c in cells) {
      final fill = c.merge?.cell.cell.fill ?? c.cell.fill;
      if (fill == null) continue;
      g
        ..setFillColor(DocxPdfRenderer._color(fill))
        ..drawRect(x0 + c.x, y1 - full, c.width, full)
        ..fillPath();
    }
    for (final c in cells) {
      final m = c.merge;
      if (m == null) {
        _paintContent(context, c, x0, y1 - top, _content);
        continue;
      }
      // Isi sel gabungan digambar oleh baris terakhirnya di kolom ini.
      final next = m.last > index && m.columns[index + 1] == m.columns[index];
      if (next || m.columns[m.first] != m.columns[index]) continue;
      final before = m.heightTo(index);
      _paintContent(context, m.cell, x0, y1 + before - top, before + _content);
    }
    for (final c in cells) {
      final b = c.cell;
      final l = x0 + c.x, r = l + c.width;
      final m = c.merge;
      // Garis tegak menembus garis mendatar supaya sudutnya menyatu.
      if (b.borderTop != null && !b.mergedContinue) _lineH(g, b.borderTop!, l, r, y1 - top + b.borderTop!.width / 2);
      if (b.borderBottom != null && (last || !_done)) {
        _lineH(g, b.borderBottom!, l, r, y1 - full - _borderBottom + b.borderBottom!.width / 2);
      }
      final bottom = y1 - full - (last || !_done ? _borderBottom : 0);
      final source = m?.cell.cell ?? b;
      if (source.borderLeft case final e?) _lineV(g, e, l, bottom, y1);
      if (source.borderRight case final e?) _lineV(g, e, r, bottom, y1);
    }
  }

  void _paintContent(pw.Context context, _RowCell c, double x0, double y1, double height) {
    final pads = c.cell.padTop + c.cell.padBottom;
    final spare = math.max(0.0, height - pads - c.fill.height);
    final shift = switch (c.cell.vAlign) {
      DocxVAlign.top => 0.0,
      DocxVAlign.center => spare / 2,
      DocxVAlign.bottom => spare,
    };
    final clip = row.exact && c.merge == null && c.fill.height + pads > height;
    if (clip) {
      context.canvas
        ..saveContext()
        ..drawRect(x0 + c.x, y1 - height, c.width, height)
        ..clipPath();
    }
    for (final p in c.fill.placed) {
      p.paint(r._state, context, x0 + c.x + c.cell.padLeft, y1 - c.cell.padTop - shift, replay: false);
    }
    if (clip) context.canvas.restoreContext();
  }

  static void _lineH(PdfGraphics g, DocxBorder b, double x0, double x1, double y) {
    g
      ..setFillColor(DocxPdfRenderer._color(b.color))
      ..drawRect(x0 - 0.25, y - b.width / 2, x1 - x0 + 0.5, b.width)
      ..fillPath();
  }

  static void _lineV(PdfGraphics g, DocxBorder b, double x, double y0, double y1) {
    g
      ..setFillColor(DocxPdfRenderer._color(b.color))
      ..drawRect(x - b.width / 2, y0, b.width, y1 - y0)
      ..fillPath();
  }
}
