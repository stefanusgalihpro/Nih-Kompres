import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:vector_math/vector_math_64.dart' show Matrix4;
import 'docx_model.dart';

/// Berkas huruf TTF, kunci '<keluarga>-r|b|i|bi'. Keluarga yang dikenal:
/// carlito (Calibri), caladea (Cambria), libsans (Arial), libserif (Times
/// New Roman), libmono (Courier New), serta sans/serif/mono (huruf HP).
/// Huruf ini punya lebar yang sama dengan huruf Microsoft, jadi baris dan
/// halaman terpotong di tempat yang sama dengan Word.
typedef DocxFontFiles = Map<String, Uint8List>;

/// Menyusun [DocxDocument] menjadi PDF dengan paket `pdf`.
class DocxPdfRenderer {
  final DocxDocument doc;
  final Map<String, pw.Font> _fonts = {};
  final Map<String, TtfParser> _metrics = {};
  /// Tinggi baris Word (usWinAscent + usWinDescent) dan tinggi baris paket
  /// pdf (hhea), keduanya per 1 pt ukuran huruf.
  final Map<String, (double, double)> _heights = {};
  /// Ascent Word (usWinAscent) per 1 pt.
  final Map<String, double> _ascents = {};

  static const _aliases = {
    'calibri': 'carlito',
    'calibri light': 'carlito',
    'carlito': 'carlito',
    'cambria': 'caladea',
    'cambria math': 'caladea',
    'caladea': 'caladea',
    'arial': 'libsans',
    'arial narrow': 'libsans',
    'helvetica': 'libsans',
    'liberation sans': 'libsans',
    'arimo': 'libsans',
    'times new roman': 'libserif',
    'times': 'libserif',
    'liberation serif': 'libserif',
    'tinos': 'libserif',
    'courier new': 'libmono',
    'courier': 'libmono',
    'liberation mono': 'libmono',
    'cousine': 'libmono',
  };

  DocxPdfRenderer(this.doc, DocxFontFiles files) {
    void load(String key, Uint8List bytes) {
      try {
        // TtfParser membaca dari awal buffer, jadi salin ke buffer sendiri.
        final data = ByteData.sublistView(Uint8List.fromList(bytes));
        final ttf = TtfParser(data);
        _fonts[key] = pw.Font.ttf(data);
        _metrics[key] = ttf;
        final upm = ttf.unitsPerEm.toDouble();
        final os2 = ttf.tableOffsets['OS/2'];
        final pdfH = (ttf.ascent - ttf.descent) / upm;
        final winH = os2 == null ? pdfH + ttf.lineGap / upm : (data.getUint16(os2 + 74) + data.getUint16(os2 + 76)) / upm;
        _heights[key] = (winH, pdfH);
        _ascents[key] = os2 == null ? ttf.ascent / upm : data.getUint16(os2 + 74) / upm;
      } catch (_) {
        // Huruf rusak: pakai yang lain.
      }
    }

    files.forEach(load);
    doc.embeddedFonts.forEach((k, v) => load('emb:$k', v));
  }

  /// Mengembalikan isi PDF dan jumlah halamannya.
  Future<(Uint8List, int)> render() async {
    final page = doc.page;
    final pdf = pw.Document(creator: 'Nih Kompress', producer: 'Nih Kompress');
    final content = doc.blocks.isEmpty ? <pw.Widget>[pw.SizedBox()] : _blocks(doc.blocks, page.contentWidth);
    const footerStyle = DocxRunStyle(size: 11);
    pdf.addPage(pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat(
          page.width,
          page.height,
          marginTop: page.marginTop,
          marginBottom: page.marginBottom,
          marginLeft: page.marginLeft,
          marginRight: page.marginRight,
        ),
        theme: pw.ThemeData.withFont(base: _font(footerStyle)),
        // Nomor halaman di area footer (di luar margin), seperti di Word,
        // supaya ruang isi halaman tidak berkurang.
        buildForeground: doc.pageNumbers
            ? (ctx) => pw.FullPage(
                  ignoreMargins: true,
                  child: pw.Padding(
                    padding: pw.EdgeInsets.only(bottom: page.footer),
                    child: pw.Align(
                      alignment: pw.Alignment.bottomCenter,
                      child: pw.Text('${ctx.pageNumber}', style: _style(footerStyle, 0)),
                    ),
                  ),
                )
            : null,
      ),
      maxPages: 2000,
      build: (_) => content,
    ));
    final bytes = await pdf.save();
    return (bytes, pdf.document.pdfPageList.pages.length);
  }

  // ---------- Huruf ----------

  static String _suffix(DocxRunStyle s) => s.bold && s.italic ? 'bi' : s.bold ? 'b' : s.italic ? 'i' : 'r';

  /// Kunci huruf terbaik untuk gaya ini, atau null bila tidak ada sama sekali.
  String? _fontKey(DocxRunStyle s) {
    final fam = s.family.toLowerCase();
    final prefixes = [
      'emb:$fam',
      if (_aliases[fam] case final a?) a,
      switch (s.font) {
        DocxFontKind.sans => 'libsans',
        DocxFontKind.serif => 'libserif',
        DocxFontKind.mono => 'libmono',
      },
      s.font.name,
    ];
    final suffix = _suffix(s);
    for (final p in prefixes) {
      if (_fonts.containsKey('$p-$suffix')) return '$p-$suffix';
    }
    for (final p in prefixes) {
      if (_fonts.containsKey('$p-r')) return '$p-r';
    }
    return null;
  }

  pw.Font _font(DocxRunStyle s) {
    final f = _fonts[_fontKey(s)];
    if (f != null) return f;
    final bold = s.bold, italic = s.italic;
    return switch (s.font) {
      DocxFontKind.serif => bold && italic
          ? pw.Font.timesBoldItalic()
          : bold
              ? pw.Font.timesBold()
              : italic
                  ? pw.Font.timesItalic()
                  : pw.Font.times(),
      DocxFontKind.mono => bold ? pw.Font.courierBold() : pw.Font.courier(),
      DocxFontKind.sans => bold && italic
          ? pw.Font.helveticaBoldOblique()
          : bold
              ? pw.Font.helveticaBold()
              : italic
                  ? pw.Font.helveticaOblique()
                  : pw.Font.helvetica(),
    };
  }

  TtfParser? _metric(DocxRunStyle s) => _metrics[_fontKey(s)];

  bool _hasGlyph(DocxRunStyle s, int rune) {
    final m = _metric(s);
    // Font bawaan PDF hanya memuat huruf Latin dasar.
    if (m == null) return rune < 0x100;
    return (m.charToGlyphIndexMap[rune] ?? 0) != 0;
  }

  double _width(String text, DocxRunStyle s) {
    final size = _size(s);
    final m = _metric(s);
    if (m == null) return text.length * size * 0.5;
    var w = 0.0;
    for (final r in text.runes) {
      final g = m.charToGlyphIndexMap[r] ?? 0;
      w += (m.glyphInfoMap[g]?.advanceWidth ?? 0.5) * size;
    }
    return w;
  }

  static double _size(DocxRunStyle s) => s.vertical != 0 ? s.size * 0.65 : s.size;

  static PdfColor _color(int argb) => PdfColor.fromInt(argb);

  pw.TextStyle _style(DocxRunStyle s, double lineSpacing) {
    final decorations = [
      if (s.underline) pw.TextDecoration.underline,
      if (s.strike) pw.TextDecoration.lineThrough,
    ];
    final fallback = [
      for (final k in ['sans-r', 'serif-r', 'mono-r'])
        if (_fonts[k] != null) _fonts[k]!,
    ];
    return pw.TextStyle(
      font: _font(s),
      fontFallback: fallback,
      fontSize: _size(s),
      color: _color(s.color ?? 0xFF000000),
      decoration: decorations.isEmpty ? null : pw.TextDecoration.combine(decorations),
      background: s.highlight == null ? null : pw.BoxDecoration(color: _color(s.highlight!)),
      lineSpacing: lineSpacing,
    );
  }

  /// (tinggi baris tunggal Word, tinggi baris paket pdf) untuk gaya ini.
  (double, double) _lineMetrics(DocxRunStyle s) {
    final (win, pdf) = _heights[_fontKey(s)] ?? (1.15, 1.15);
    return (win * s.size, pdf * s.size);
  }

  /// Tinggi satu baris menurut aturan jarak baris paragraf, seperti di Word.
  double _lineTarget(DocxParagraph p, DocxRunStyle s) {
    final (natural, _) = _lineMetrics(s);
    final exact = p.lineExact;
    if (exact != null) return p.lineAtLeast && natural > exact ? natural : exact;
    return natural * p.lineFactor;
  }

  /// Jarak tambahan per baris di atas tinggi baris paket pdf.
  double _extraLine(DocxParagraph p, DocxRunStyle s) {
    final (_, pdfH) = _lineMetrics(s);
    return (_lineTarget(p, s) - pdfH).clamp(-pdfH * 0.5, 400).toDouble();
  }

  // ---------- Blok ----------

  /// Menyusun blok berurutan dengan aturan spasi paragraf Word:
  /// - jarak antar dua paragraf = yang terbesar dari "sesudah" dan "sebelum"
  ///   (tidak dijumlah);
  /// - "sebelum" dihapus untuk paragraf pertama setelah pindah halaman;
  /// - "sesudah" paragraf terakhir tetap dihitung (misalnya di dalam sel).
  List<pw.Widget> _blocks(List<DocxBlock> blocks, double width, {bool inCell = false}) {
    final out = <pw.Widget>[];
    var pendingAfter = 0.0;
    var afterBreak = false;
    void gap(double h) {
      if (h > 0) out.add(pw.SizedBox(height: h));
    }

    for (final b in blocks) {
      switch (b) {
        case DocxPageBreak():
          if (!inCell) out.add(pw.NewPage());
          pendingAfter = 0;
          afterBreak = true;
        case DocxParagraph():
          gap(afterBreak ? 0 : (b.spaceBefore > pendingAfter ? b.spaceBefore : pendingAfter));
          out.addAll(_paragraph(b, width));
          pendingAfter = b.spaceAfter;
          afterBreak = false;
        case DocxTable():
          gap(pendingAfter);
          out.addAll(_table(b, width));
          pendingAfter = 0;
          afterBreak = false;
      }
    }
    gap(pendingAfter);
    return out;
  }

  List<pw.Widget> _paragraph(DocxParagraph p, double width) {
    // Spasi sebelum/sesudah diatur oleh [_blocks].
    final out = <pw.Widget>[];
    final inner = (width - p.indentLeft - p.indentRight).clamp(20.0, width).toDouble();
    pw.Widget body;
    // Paket pdf tidak menambah jarak baris setelah baris terakhir; Word ya.
    var trailing = 0.0;
    final images = p.inlines.whereType<DocxImage>().toList();
    final onlyImages = images.isNotEmpty &&
        p.inlines.every((i) => i is DocxImage || (i is DocxText && i.text.trim().isEmpty));
    if (p.inlines.isEmpty || (p.isEmpty && images.isEmpty)) {
      body = pw.SizedBox(height: _lineTarget(p, p.baseStyle));
    } else if (onlyImages) {
      body = pw.Wrap(
        alignment: switch (p.align) {
          DocxAlign.center => pw.WrapAlignment.center,
          DocxAlign.right => pw.WrapAlignment.end,
          _ => pw.WrapAlignment.start,
        },
        spacing: 4,
        children: [for (final i in images) _imageWidget(i, inner)],
      );
      // Word menambah jarak baris (di atas tinggi tunggal) di bawah gambar.
      final (natural, _) = _lineMetrics(p.baseStyle);
      trailing = _lineTarget(p, p.baseStyle) - natural;
    } else {
      (body, trailing) = _text(p, inner);
    }

    String? label = p.listLabel;
    if (label != null && label.isNotEmpty) {
      label = String.fromCharCodes(label.runes.map((r) {
        if (_hasGlyph(p.baseStyle, r)) return r;
        if (_metric(p.baseStyle) == null) return 0x2D;
        return r == 0x25E6 && _hasGlyph(p.baseStyle, 0x2013) ? 0x2013 : 0x2022;
      }));
    }
    final labelWidget = label == null || label.isEmpty
        ? null
        : pw.Text(label, style: _style(p.baseStyle, 0), softWrap: false);
    final firstIndent = p.listLabel == null && p.firstLine > 0 ? p.firstLine : 0.0;
    // Butir Symbol lebih tinggi dari huruf teks: Word menurunkan baris pertama.
    if (p.labelSymbol) {
      const symbolAscent = 2059 / 2048;
      final asc = _ascents[_fontKey(p.baseStyle)] ?? 0.9;
      final lift = (symbolAscent - asc) * p.baseStyle.size * (p.lineExact == null ? p.lineFactor : 1);
      if (lift > 0) out.add(pw.SizedBox(height: lift));
    }
    body = _Indent(
      left: p.indentLeft.clamp(0, width * 0.8).toDouble(),
      right: p.indentRight.clamp(0, width * 0.5).toDouble(),
      label: labelWidget,
      labelOffset: p.hanging,
      firstLine: firstIndent,
      child: body is pw.SpanningWidget ? body : _Wrap(body),
    );
    if (p.shadingColor != null) {
      body = pw.Container(color: _color(p.shadingColor!), child: body);
    }
    out.add(body);
    if (trailing > 0) out.add(pw.SizedBox(height: trailing));
    return out;
  }

  pw.Widget _imageWidget(DocxImage i, double maxWidth) {
    final maxHeight = doc.page.height - doc.page.marginTop - doc.page.marginBottom - 40;
    var w = i.width, h = i.height;
    if (w > maxWidth) {
      h = h * maxWidth / w;
      w = maxWidth;
    }
    if (h > maxHeight) {
      w = w * maxHeight / h;
      h = maxHeight;
    }
    try {
      return pw.Image(pw.MemoryImage(i.bytes), width: w, height: h, fit: pw.BoxFit.contain);
    } catch (_) {
      return pw.SizedBox(width: w, height: h);
    }
  }

  pw.TextAlign _align(DocxAlign a) => switch (a) {
        DocxAlign.center => pw.TextAlign.center,
        DocxAlign.right => pw.TextAlign.right,
        DocxAlign.justify => pw.TextAlign.justify,
        DocxAlign.left => pw.TextAlign.left,
      };

  /// Isi teks paragraf. Baris yang memakai tab disusun per posisi tab supaya
  /// kolom seperti "Nama : ..." tetap lurus.
  /// Mengembalikan widget dan jarak yang masih harus ditambahkan di bawahnya.
  (pw.Widget, double) _text(DocxParagraph p, double width) {
    final hasTab = p.inlines.any((i) => i is DocxText && i.text.contains('\t'));
    final first = p.listLabel == null && p.firstLine > 0 ? p.firstLine : 0.0;
    final extra = _extraLine(p, p.baseStyle);
    if (!hasTab) return (_rich(p, p.inlines, width, first), extra);
    // Pecah per baris ('\n'), tiap baris disusun dengan tab.
    final lines = <List<DocxInline>>[[]];
    for (final i in p.inlines) {
      if (i is DocxText && i.text.contains('\n')) {
        final parts = i.text.split('\n');
        for (var k = 0; k < parts.length; k++) {
          if (k > 0) lines.add([]);
          if (parts[k].isNotEmpty) lines.last.add(DocxText(parts[k], i.style));
        }
      } else {
        lines.last.add(i);
      }
    }
    final rows = <pw.Widget>[];
    for (final (n, line) in lines.indexed) {
      final tabbed = line.any((i) => i is DocxText && i.text.contains('\t'));
      if (tabbed) {
        rows.add(_tabLine(p, line, width, n == 0 ? first : 0));
      } else {
        rows.add(_rich(p, line, width, n == 0 ? first : 0));
        if (extra > 0) rows.add(pw.SizedBox(height: extra));
      }
    }
    return (
      rows.length == 1 ? rows.first : pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: rows),
      0.0,
    );
  }

  pw.RichText _rich(DocxParagraph p, List<DocxInline> inlines, double width, [double firstLine = 0]) {
    final spans = <pw.InlineSpan>[
      if (firstLine > 0) pw.WidgetSpan(child: pw.SizedBox(width: firstLine, height: 1)),
    ];
    for (final i in inlines) {
      switch (i) {
        case DocxText():
          final text = (i.style.caps ? i.text.toUpperCase() : i.text).replaceAll('\t', '    ');
          spans.add(pw.TextSpan(
            text: text,
            style: _style(i.style, _extraLine(p, i.style)),
            baseline: i.style.vertical == 1 ? i.style.size * 0.33 : (i.style.vertical == -1 ? -i.style.size * 0.12 : 0),
          ));
        case DocxImage():
          spans.add(pw.WidgetSpan(child: _imageWidget(i, width)));
        case DocxInlineBreak():
          break;
      }
    }
    if (spans.every((s) => s is pw.WidgetSpan && firstLine > 0) || spans.isEmpty) spans.add(pw.TextSpan(text: ' ', style: _style(p.baseStyle, 0)));
    return pw.RichText(
      text: pw.TextSpan(children: spans, style: _style(p.baseStyle, _extraLine(p, p.baseStyle))),
      textAlign: _align(p.align),
    );
  }

  pw.Widget _tabLine(DocxParagraph p, List<DocxInline> line, double width, double firstLine) {
    // Kumpulkan segmen di antara tab.
    final segments = <List<DocxText>>[[]];
    for (final i in line) {
      if (i is! DocxText) continue;
      final parts = i.text.split('\t');
      for (var k = 0; k < parts.length; k++) {
        if (k > 0) segments.add([]);
        if (parts[k].isNotEmpty) segments.last.add(DocxText(parts[k], i.style));
      }
    }
    double segWidth(List<DocxText> s) => s.fold(0.0, (w, t) => w + _width(t.style.caps ? t.text.toUpperCase() : t.text, t.style));

    final placed = <(double, List<DocxText>, String?)>[];
    var x = firstLine;
    placed.add((x, segments.first, null));
    x += segWidth(segments.first);
    var lastAlign = DocxTabAlign.left;
    for (var k = 1; k < segments.length; k++) {
      // Posisi tab dihitung dari margin kiri; ubah ke koordinat paragraf.
      final abs = x + p.indentLeft;
      DocxTabStop? stop;
      for (final t in p.tabs) {
        if (t.pos > abs + 0.5) {
          stop = t;
          break;
        }
      }
      // Indentasi gantung daftar juga berlaku sebagai titik tab.
      if (stop == null && p.listLabel != null && x < 0) stop = DocxTabStop(p.indentLeft, DocxTabAlign.left);
      stop ??= DocxTabStop(((abs / doc.defaultTab).floor() + 1) * doc.defaultTab, DocxTabAlign.left);
      final w = segWidth(segments[k]);
      final stopX = stop.pos - p.indentLeft;
      var start = switch (stop.align) {
        DocxTabAlign.left => stopX,
        DocxTabAlign.right => stopX - w,
        DocxTabAlign.center => stopX - w / 2,
      };
      if (start < x) start = x;
      if (start > width) start = x + 4;
      String? leader;
      if (stop.leader != null && segments[k - 1].isNotEmpty) {
        final style = segments[k - 1].last.style;
        final lw = _width(stop.leader!, style);
        final n = lw <= 0 ? 0 : ((start - x - 2) / lw).floor();
        if (n > 0) leader = stop.leader! * n;
      }
      placed.add((start, segments[k], leader));
      x = start + w;
      lastAlign = stop.align;
    }

    pw.Widget seg(List<DocxText> s, {bool wrap = false}) => pw.RichText(
          softWrap: wrap,
          textAlign: wrap ? _align(p.align == DocxAlign.justify ? DocxAlign.left : p.align) : pw.TextAlign.left,
          text: pw.TextSpan(children: [
            for (final t in s)
              pw.TextSpan(text: t.style.caps ? t.text.toUpperCase() : t.text, style: _style(t.style, _extraLine(p, t.style))),
            if (s.isEmpty) pw.TextSpan(text: ' ', style: _style(p.baseStyle, 0)),
          ]),
        );

    final lineH = _lineTarget(p, p.baseStyle);
    final last = placed.last;
    final lastWraps = lastAlign == DocxTabAlign.left && last.$1 < width - 20;
    final fixed = lastWraps ? placed.sublist(0, placed.length - 1) : placed;
    final stackWidth = lastWraps ? last.$1 : width;
    final children = <pw.Widget>[];
    for (var k = 0; k < fixed.length; k++) {
      final (start, s, leader) = fixed[k];
      if (leader != null && k > 0) {
        final prevEnd = fixed[k - 1].$1 + segWidth(fixed[k - 1].$2);
        children.add(pw.Positioned(
          left: prevEnd + 1,
          top: 0,
          child: pw.Text(leader, softWrap: false, style: _style(fixed[k - 1].$2.last.style, 0)),
        ));
      }
      if (start >= stackWidth) continue;
      children.add(pw.Positioned(left: start, top: 0, child: seg(s)));
    }
    // Pengisi (titik-titik) menuju segmen terakhir yang bisa turun baris.
    if (lastWraps && last.$3 != null && fixed.isNotEmpty) {
      final prev = fixed.last;
      children.add(pw.Positioned(
        left: prev.$1 + segWidth(prev.$2) + 1,
        top: 0,
        child: pw.Text(last.$3!, softWrap: false, style: _style(prev.$2.isEmpty ? p.baseStyle : prev.$2.last.style, 0)),
      ));
    }
    final stack = pw.SizedBox(
      width: stackWidth.clamp(1, width).toDouble(),
      height: lineH,
      child: pw.Stack(overflow: pw.Overflow.clip, children: children),
    );
    if (!lastWraps) return stack;
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [stack, pw.Expanded(child: seg(last.$2, wrap: true))],
    );
  }

  // ---------- Tabel ----------

  List<pw.Widget> _table(DocxTable t, double width) {
    final avail = (width - t.indent).clamp(40.0, width).toDouble();
    var grid = t.grid;
    final total = grid.fold(0.0, (a, b) => a + b);
    if (total <= 0) grid = List.filled(grid.length, avail / grid.length);
    final sum = grid.fold(0.0, (a, b) => a + b);
    final scale = sum > avail ? avail / sum : 1.0;
    final border = t.borders ? pw.TableBorder.all(width: 0.5, color: PdfColors.grey800) : null;
    final out = <pw.Widget>[];
    for (final row in t.rows) {
      final widths = <int, pw.TableColumnWidth>{};
      final cells = <pw.Widget>[];
      var col = 0;
      for (final (n, c) in row.cells.indexed) {
        var w = 0.0;
        for (var k = 0; k < c.span && col + k < grid.length; k++) {
          w += grid[col + k];
        }
        col += c.span;
        w = (w * scale).clamp(12.0, avail).toDouble();
        widths[n] = pw.FixedColumnWidth(w);
        final inner = w - 10.8;
        cells.add(pw.Container(
          color: c.fill == null ? null : _color(c.fill!),
          padding: const pw.EdgeInsets.symmetric(horizontal: 5.4, vertical: 0.5),
          child: c.mergedContinue
              ? pw.SizedBox()
              : pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: _blocks(c.blocks, inner < 10 ? 10 : inner, inCell: true),
                ),
        ));
      }
      if (cells.isEmpty) continue;
      pw.Widget table = pw.Table(
        columnWidths: widths,
        border: border,
        children: [pw.TableRow(verticalAlignment: pw.TableCellVerticalAlignment.full, children: cells)],
      );
      if (t.indent > 0) table = pw.Padding(padding: pw.EdgeInsets.only(left: t.indent), child: table);
      out.add(table);
    }
    return out;
  }
}

/// Membungkus widget biasa supaya bisa dipakai sebagai anak [_Indent].
class _Wrap extends pw.StatelessWidget with pw.SpanningWidget {
  final pw.Widget child;
  _Wrap(this.child);

  @override
  pw.Widget build(pw.Context context) => child;

  @override
  bool get canSpan => false;

  @override
  bool get hasMoreWidgets => false;

  @override
  pw.WidgetContext saveContext() => _NoContext();

  @override
  void restoreContext(pw.WidgetContext context) {}
}

class _NoContext extends pw.WidgetContext {
  @override
  void apply(pw.WidgetContext other) {}

  @override
  pw.WidgetContext clone() => _NoContext();
}

/// Indentasi kiri/kanan yang tetap bisa bersambung ke halaman berikutnya,
/// dengan label daftar ("1.", "•") yang menggantung di kiri baris pertama.
class _Indent extends pw.Widget with pw.SpanningWidget {
  final double left, right, labelOffset, firstLine;
  final pw.Widget? label;
  final pw.SpanningWidget child;
  bool _labelPainted = false;

  _Indent({
    required this.left,
    required this.right,
    required this.child,
    this.label,
    this.labelOffset = 0,
    this.firstLine = 0,
  });

  @override
  void layout(pw.Context context, pw.BoxConstraints constraints, {bool parentUsesSize = false}) {
    final maxW = constraints.maxWidth.isFinite ? constraints.maxWidth : 500.0;
    final innerW = (maxW - left - right).clamp(10.0, maxW).toDouble();
    child.layout(context, pw.BoxConstraints(minWidth: innerW, maxWidth: innerW, maxHeight: constraints.maxHeight),
        parentUsesSize: parentUsesSize);
    final cb = child.box!;
    child.box = PdfRect(left, 0, cb.width, cb.height);
    label?.layout(context, pw.BoxConstraints(maxWidth: labelOffset > 0 ? labelOffset + left : maxW));
    box = PdfRect(0, 0, constraints.hasBoundedWidth ? maxW : cb.width + left + right, cb.height);
  }

  @override
  void paint(pw.Context context) {
    super.paint(context);
    final mat = Matrix4.identity()..translateByDouble(box!.left, box!.bottom, 0, 1);
    context.canvas
      ..saveContext()
      ..setTransform(mat);
    child.paint(context);
    final l = label;
    if (l != null && !_labelPainted) {
      _labelPainted = true;
      final lx = (left - labelOffset).clamp(0, left).toDouble();
      final lb = l.box!;
      l.box = PdfRect(lx, box!.height - lb.height, lb.width, lb.height);
      l.paint(context);
    }
    context.canvas.restoreContext();
  }

  @override
  bool get canSpan => child.canSpan;

  @override
  bool get hasMoreWidgets => child.hasMoreWidgets;

  @override
  pw.WidgetContext saveContext() => child.saveContext();

  @override
  void restoreContext(pw.WidgetContext context) => child.restoreContext(context);
}
