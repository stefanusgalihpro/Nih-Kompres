import 'dart:math' as math;
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:vector_math/vector_math_64.dart' show Matrix4;
import 'docx_chart.dart';
import 'docx_flow.dart';
import 'docx_font_fit.dart';
import 'docx_font_shape.dart';
import 'docx_kerning.dart';
import 'docx_math.dart';
import 'docx_model.dart';
import 'docx_shapes.dart';
import 'docx_metafile.dart';
import 'docx_symbols.dart';

part 'docx_pdf_widgets.dart';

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
  /// Jarak bawaan font di atas huruf (Times New Roman, Arial), kali ukuran.
  final Map<String, double> _leads = {};
  /// Ascent Word (usWinAscent) per 1 pt.
  final Map<String, double> _ascents = {};
  /// Nomor halaman dan jumlah halaman saat menyusun header/footer.
  int? _pageNo, _pageCount;
  final FlowState _state = FlowState();
  late final FlowFiller _filler = FlowFiller(_state, noteBuilder: _note, separator: (w) => _separator(doc.footnoteSeparator, w));
  /// Banyaknya nomor catatan kaki yang sudah disusun, untuk menandai widget
  /// yang memuatnya.
  int _marks = 0;
  /// Letak paragraf (dari atas kertas) pemilik gambar mengambang, dari
  /// susunan sebelumnya. Dipakai gambar yang posisinya diukur dari kertas.
  Map<DocxAnchor, double> _anchorTops = {};
  Map<DocxAnchor, double> _knownTops = {};
  /// Kertas bagian yang sedang disusun.
  DocxPage _page = const DocxPage();

  static const _aliases = {
    ...DocxFontShape.bases,
    'calibri': 'carlito',
    'carlito': 'carlito',
    'caladea': 'caladea',
    'arial': 'libsans',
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
        // Tinggi huruf Windows ditambah jarak bawaan font yang belum tercakup
        // di dalamnya (Times New Roman dan Arial punya sedikit).
        final asc = (os2 == null ? ttf.ascent : data.getUint16(os2 + 74)) / upm;
        final box = os2 == null ? pdfH : (data.getUint16(os2 + 74) + data.getUint16(os2 + 76)) / upm;
        final lead = math.max(0.0, ttf.lineGap / upm - (box - pdfH));
        final winH = box + lead;
        _leads[key] = lead;
        _heights[key] = (winH, pdfH);
        _ascents[key] = asc;
      } catch (_) {
        // Huruf rusak: pakai yang lain.
      }
    }

    files.forEach(load);
    doc.embeddedFonts.forEach((k, v) => load('emb:$k', v));
    // Word menyimpan gaya biasa di tempat gaya yang tidak dimiliki fontnya,
    // lalu menebalkan atau memiringkannya sendiri.
    for (final k in doc.embeddedFonts.keys) {
      final m = _metrics['emb:$k'];
      if (m == null) continue;
      final style = k.split('-').last, os2 = m.tableOffsets['OS/2'];
      final flags = os2 == null ? 0x21 : m.bytes.getUint16(os2 + 62);
      final bold = style.contains('b') && flags & 0x20 == 0, slant = style.contains('i') && flags & 0x201 == 0;
      if ((!bold && !slant) || m.tableOffsets['glyf'] == null) continue;
      try {
        load('emb:$k', DocxFontShape.restyle(m, slant: slant, embolden: bold).buffer.asUint8List());
      } catch (_) {
        // Biarkan bentuk aslinya.
      }
    }
  }

  /// Mengembalikan isi PDF dan jumlah halamannya.
  Future<(Uint8List, int)> render() async {
    // Spasi teks rata kiri-kanan boleh dirapatkan seperti di Word.
    pw.RichText.justifyCompression = true;
    try {
      // Gambar yang posisinya diukur dari kertas baru bisa dibungkus teks
      // setelah letak paragrafnya diketahui: susun ulang bila ada.
      for (var pass = 0;; pass++) {
        final renderer = pass == 0 ? this : DocxPdfRenderer._again(this);
        final pdf = pw.Document(creator: 'Nih Kompress', producer: 'Nih Kompress');
        pdf.addPage(FlowDocument(
          state: renderer._state,
          filler: renderer._filler,
          regions: renderer._regions(),
          baseTheme: pw.ThemeData.withFont(base: _font(const DocxRunStyle(size: 11))),
        ));
        final bytes = await pdf.save();
        final moved = renderer._anchorTops.entries.where((e) =>
            e.key.wrap &&
            _page.verticalArea(e.key.vFrom) != null &&
            ((_knownTops[e.key] ?? double.infinity) - e.value).abs() > 0.5);
        if (moved.isEmpty || pass >= 3) return (bytes, pdf.document.pdfPageList.pages.length);
        _knownTops = renderer._anchorTops;
      }
    } finally {
      pw.RichText.justifyCompression = false;
    }
  }

  /// Penyusun baru untuk dokumen yang sama, dengan letak gambar yang sudah
  /// diketahui dari susunan sebelumnya.
  DocxPdfRenderer._again(DocxPdfRenderer from) : doc = from.doc {
    _fonts.addAll(from._fonts);
    _metrics.addAll(from._metrics);
    _heights.addAll(from._heights);
    _leads.addAll(from._leads);
    _ascents.addAll(from._ascents);
    _knownTops = from._knownTops;
    _shapes.addAll(from._shapes);
  }

  /// Bagian dokumen siap disusun: kertas, kolom, dan header/footernya.
  List<FlowRegion> _regions() => [
        for (final (i, section) in doc.sections.indexed)
          _region(section, balance: i + 1 < doc.sections.length && doc.sections[i + 1].continuous),
      ];

  FlowRegion _region(DocxSection section, {required bool balance}) {
    final page = section.page;
    _page = page;
    final columns = <(double, double)>[];
    var x = page.marginLeft;
    for (final (w, space) in section.columns.isEmpty ? [(page.contentWidth, 0.0)] : section.columns) {
      columns.add((x, w));
      x += w + space;
    }
    // Header dan footer mulai di jaraknya dari tepi kertas. Isinya yang
    // lebih tinggi dari margin mendorong isi halaman, seperti di Word.
    final headerTop = page.header.clamp(0, page.marginTop).toDouble();
    final footerBottom = page.footer.clamp(0, page.marginBottom).toDouble();
    DocxHeaderFooter? head(int local, int number) => section.headerFor(local, number, doc.evenAndOdd);
    DocxHeaderFooter? foot(int local, int number) => section.footerFor(local, number, doc.evenAndOdd);
    return FlowRegion(
      width: page.width,
      height: page.height,
      headerTop: headerTop,
      footerBottom: footerBottom,
      left: page.marginLeft,
      contentWidth: page.contentWidth,
      columns: columns,
      rule: section.columnRule,
      balance: balance,
      newPage: !section.continuous,
      pageStart: section.pageStart,
      startOdd: section.startOdd,
      paired: doc.mirrorMargins || doc.evenAndOdd,
      mirror: doc.mirrorMargins ? page.marginRight - page.marginLeft : 0,
      vAlign: switch (section.vAlign) { DocxVAlign.center => 0.5, DocxVAlign.bottom => 1, _ => 0 },
      frame: doc.background == null && section.borders == null
          ? null
          : (ctx, local, shift, {required under}) => _pageFrame(ctx.canvas, section, local, shift, under: under),
      lineNumber: section.lineNumbers == null ? null : (ctx, n, left, top) => _lineNumber(ctx, section.lineNumbers!, n, left, top),
      lineStart: section.lineNumbers?.start ?? 1,
      lineRestart: section.lineNumbers?.restart ?? 'newPage',
      children: section.blocks.isEmpty ? [pw.SizedBox()] : _blocks(section.blocks, columns.first.$2, flow: true),
      header: (ctx, local, number) =>
          _headerFooterArea(page, head(local, number), ctx, number, page.marginTop - headerTop, top: true),
      footer: (ctx, local, number) =>
          _headerFooterArea(page, foot(local, number), ctx, number, page.marginBottom - footerBottom, top: false),
      layer: (local, number, behind) =>
          _floatLayer(page, [head(local, number), foot(local, number)], behind: behind),
    );
  }

  /// Warna latar ([under]) atau bingkai halaman.
  void _pageFrame(PdfGraphics g, DocxSection section, int local, double shift, {required bool under}) {
    final page = section.page;
    if (under) {
      if (doc.background case final color?) {
        g
          ..setFillColor(_color(color))
          ..drawRect(0, 0, page.width, page.height)
          ..fillPath();
      }
      return;
    }
    final b = section.borders;
    if (b == null || (b.display == 'firstPage' && local != 1) || (b.display == 'notFirstPage' && local == 1)) return;
    // Sisi luar tiap garis, dari tepi kertas.
    double edge(DocxBorder? e, double margin) => e == null
        ? 0
        : b.fromPage
            ? e.space
            : math.max(0, margin - e.space - e.width);
    final l = edge(b.left, page.marginLeft + shift), r = page.width - edge(b.right, page.marginRight - shift);
    final t = page.height - edge(b.top, page.marginTop), d = edge(b.bottom, page.marginBottom);
    void bar(DocxBorder e, double x, double y, double w, double h) => g
      ..setFillColor(_color(e.color))
      ..drawRect(x, y, w, h)
      ..fillPath();
    if (b.top case final e?) bar(e, l, t - e.width, r - l, e.width);
    if (b.bottom case final e?) bar(e, l, d, r - l, e.width);
    if (b.left case final e?) bar(e, l, d, e.width, t - d);
    if (b.right case final e?) bar(e, r - e.width, d, e.width, t - d);
  }

  /// Nomor baris rata kanan di margin; [top] tepi atas barisnya.
  void _lineNumber(pw.Context context, DocxLineNumbers setup, int n, double left, double top) {
    if (n % setup.every != 0) return;
    final w = pw.Text('$n', softWrap: false, style: _style(setup.style, 0))..layout(context, const pw.BoxConstraints());
    w.box = PdfRect(left - setup.distance - w.box!.width, top - w.box!.height, w.box!.width, w.box!.height);
    w.paint(context);
  }

  List<pw.Widget> _note(int number, double width) => _blocks(doc.footnotes[number] ?? const [], width);

  /// Garis pemisah di atas catatan: 144 pt, sedikit di atas garis dasar.
  pw.Widget _separator(DocxParagraph? p, double width) {
    final style = p?.baseStyle ?? const DocxRunStyle(size: 11);
    final height = p == null ? _lineMetrics(style).$1 : _lineTarget(p, style);
    final ascent = _ascent(style) * _size(style);
    final center = (ascent - 0.205 * _size(style)).clamp(0.4, math.max(0.4, height - 0.4)).toDouble();
    return pw.SizedBox(
      width: width,
      height: height,
      child: pw.Stack(children: [
        pw.Positioned(
          left: 0,
          top: center - 0.375,
          child: pw.Container(width: math.min(144, width), height: 0.75, color: PdfColors.black),
        ),
      ]),
    );
  }

  pw.Widget _headerFooterArea(DocxPage page, DocxHeaderFooter? hf, pw.Context ctx, int number, double minHeight,
      {required bool top}) {
    _page = page;
    _pageNo = number;
    _pageCount = ctx.pagesCount;
    final children = hf == null ? const <pw.Widget>[] : _blocks(hf.blocks, page.contentWidth);
    _pageNo = null;
    _pageCount = null;
    return pw.Container(
      constraints: pw.BoxConstraints(minHeight: minHeight < 0 ? 0 : minHeight),
      alignment: top ? pw.Alignment.topLeft : pw.Alignment.bottomLeft,
      child: pw.Column(
        mainAxisSize: pw.MainAxisSize.min,
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: children,
      ),
    );
  }

  /// Gambar mengambang header/footer (misalnya logo) di posisi tetap.
  pw.Widget? _floatLayer(DocxPage page, List<DocxHeaderFooter?> parts, {required bool behind}) {
    _page = page;
    final items = [for (final p in parts) ...?p?.floats].where((f) => f.behind == behind);
    if (items.isEmpty) return null;
    return pw.Stack(overflow: pw.Overflow.visible, children: [
      for (final f in items)
        if (_artShift(f.box, f.hAlign, f.vAlign) case (final dx, final dy))
          pw.Positioned(left: f.x + dx, top: f.y + dy, child: _shape(f.image, f.box)),
    ]);
  }

  String _fieldText(DocxField f) {
    final v = f.total ? _pageCount : _pageNo;
    return v == null ? f.fallback : '$v';
  }

  // ---------- Huruf ----------

  static String _suffix(DocxRunStyle s) => s.bold && s.italic ? 'bi' : s.bold ? 'b' : s.italic ? 'i' : 'r';

  /// Nama font huruf kecil. Huruf Latin Segoe UI Symbol sama dengan Segoe UI.
  static String _family(DocxRunStyle s) => switch (s.family.toLowerCase()) {
        'segoe ui symbol' => 'segoe ui',
        final f => f,
      };

  /// Kunci huruf terbaik untuk gaya ini, atau null bila tidak ada sama sekali.
  String? _fontKey(DocxRunStyle s) {
    final fam = _family(s);
    final prefixes = [
      'emb:${s.family.toLowerCase()}',
      if (_aliases[fam] case final a?) a,
      switch (s.font) {
        DocxFontKind.sans => 'libsans',
        DocxFontKind.serif => 'libserif',
        DocxFontKind.mono => 'libmono',
      },
      s.font.name,
    ];
    // Impact selalu tebal, meski gayanya biasa.
    if (_fonts.containsKey('${prefixes.first}-${_suffix(s)}')) return '${prefixes.first}-${_suffix(s)}';
    final own = DocxFontShape.style(fam, _suffix(s));
    final suffix = fam == 'impact' ? 'b' : own;
    for (final p in prefixes) {
      if (_fonts.containsKey('$p-$suffix')) return '$p-$suffix';
    }
    for (final p in prefixes) {
      if (_fonts.containsKey('$p-r')) return '$p-r';
    }
    return null;
  }

  pw.Font _font(DocxRunStyle s) {
    final key = _fontKey(s);
    final f = _fonts[key];
    if (f != null) {
      final fit = _fit(s);
      if (!s.kerning && fit == null && s.stretch == 1) return f;
      final kern = s.kerning ? _kerning(key)!.pair : null;
      final wide = s.stretch, scale = (fit?.scale ?? 1) * wide;
      return _adjusted['$key ${fit == null ? '' : '${_family(s)}${_suffix(s)}'} ${s.kerning} $wide'] ??= pw.Font.ttf(
        _fitted(s)?.bytes ?? _metrics[key]!.bytes,
        kerning: kern == null || scale == 1 ? kern : (a, b) => kern(a, b) * scale,
        advance: fit == null || wide == 1
            ? fit?.advance
            : (r) {
                final a = fit.advance(r);
                return a == null ? null : a * wide;
              },
        // Huruf yang sudah disesuaikan tidak perlu dilebarkan lagi.
        widthScale: _fitted(s) == null ? scale : wide,
      );
    }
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

  /// Font dengan pasangan huruf dirapatkan atau lebar mengikuti font aslinya.
  final Map<String, pw.Font> _adjusted = {};
  final Map<String, DocxFontFit?> _fits = {};

  /// Ukuran font asli dokumen bila yang dipakai font pengganti.
  DocxFontFit? _fit(DocxRunStyle s) {
    final key = _fontKey(s);
    if (key == null || key.startsWith('emb:')) return null;
    final family = _family(s), suffix = _suffix(s);
    return _fits.putIfAbsent('$key $family/$suffix', () => DocxFontFit.of(family, suffix, _metrics[key]!));
  }

  final Map<String, KerningReader> _kernings = {};
  KerningReader? _kerning(String? key) {
    final m = _metrics[key];
    return m == null ? null : _kernings[key!] ??= KerningReader(m);
  }

  TtfParser? _metric(DocxRunStyle s) => _metrics[_fontKey(s)];

  /// Font pengganti yang bentuk hurufnya sudah didekatkan ke font asli dokumen.
  final Map<String, TtfParser?> _shapes = {};
  TtfParser? _fitted(DocxRunStyle s) {
    final fit = _fit(s);
    if (fit == null) return null;
    var family = _family(s);
    if (family == 'cambria math') family = 'cambria';
    final suffix = _suffix(s), key = _fontKey(s)!;
    return _shapes.putIfAbsent('$key $family/$suffix', () {
      // Gaya yang tidak dimiliki fontnya (misalnya Tahoma miring) dibuat dari
      // gaya biasanya, sama seperti yang dilakukan Word.
      final own = DocxFontShape.style(family, suffix);
      final data = DocxFontShape.build(
        _metrics[key]!,
        family,
        own,
        fit.advance,
        slant: suffix.contains('i') && !own.contains('i'),
        embolden: suffix.contains('b') && !own.contains('b'),
      );
      return data == null ? null : TtfParser(data);
    });
  }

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
    final kern = s.kerning ? _kerning(_fontKey(s)) : null;
    final fit = _fit(s), wide = s.stretch, scale = (fit?.scale ?? 1.0) * wide;
    int? before;
    for (final r in text.runes) {
      if (_symbol(s, r) case final symbol?) {
        w += symbol.advance * size + _tracking(s);
        before = null;
        continue;
      }
      final g = m.charToGlyphIndexMap[r] ?? 0;
      if (g == 0 && r > 0x20) {
        // Tidak ada di font ini: diambil dari font cadangan.
        for (final k in _spare) {
          final f = _metrics[k]?.charToGlyphIndexMap[r] ?? 0;
          if (f == 0) continue;
          w += (_metrics[k]!.glyphInfoMap[f]?.advanceWidth ?? 0.5) * size + _tracking(s);
          break;
        }
        before = null;
        continue;
      }
      if (kern != null && before != null) w += kern.pair(before, r) * scale * size;
      before = r;
      final own = fit?.advance(r);
      w += (own != null ? own * wide : (m.glyphInfoMap[g]?.advanceWidth ?? 0.5) * scale) * size + _tracking(s);
    }
    return w;
  }

  /// Font cadangan untuk huruf yang tidak dimiliki font pilihan.
  static const _spare = ['libsans-r', 'libserif-r', 'sans-r', 'serif-r', 'mono-r'];

  /// Simbol yang harus digambar sendiri untuk huruf ini, atau null.
  DocxSymbol? _symbol(DocxRunStyle s, int rune) {
    if (rune < 0x80 && !_family(s).startsWith('wingdings')) return null;
    if (rune < 0xF000 && rune < 0x2000) return DocxSymbol.find(s.family, rune, known: true);
    return DocxSymbol.find(s.family, rune, known: _hasGlyph(s, rune));
  }

  double _tracking(DocxRunStyle s) => s.spacing;

  static double _size(DocxRunStyle s) => s.vertical != 0 ? s.size * 0.65 : s.size;

  static PdfColor _color(int argb) => PdfColor.fromInt(argb);

  pw.TextStyle _style(DocxRunStyle s, double lineSpacing) {
    final decorations = [
      if (s.underline) pw.TextDecoration.underline,
      if (s.strike) pw.TextDecoration.lineThrough,
    ];
    final fallback = [
      for (final k in _spare)
        if (_fonts[k] != null) _fonts[k]!,
    ];
    return pw.TextStyle(
      font: _font(s),
      fontFallback: fallback,
      fontSize: _size(s),
      color: _color(s.color ?? 0xFF000000),
      decoration: decorations.isEmpty ? null : pw.TextDecoration.combine(decorations),
      decorationStyle: s.doubleStrike || (s.doubleUnderline && !s.strike)
          ? pw.TextDecorationStyle.double
          : switch (s.strike ? null : s.underlineKind) {
              'wave' => pw.TextDecorationStyle.wavy,
              'dotted' => pw.TextDecorationStyle.dotted,
              'dash' => pw.TextDecorationStyle.dashed,
              'thick' => pw.TextDecorationStyle.thick,
              _ => null,
            },
      background: s.highlight == null && s.border == null
          ? null
          : pw.BoxDecoration(
              color: s.highlight == null ? null : _color(s.highlight!),
              border: s.border == null ? null : pw.Border.all(color: _color(s.border!.color), width: s.border!.width),
            ),
      lineSpacing: lineSpacing,
      letterSpacing: _tracking(s) == 0 ? null : _tracking(s),
      layers: _layers(s),
    );
  }

  /// Lapisan huruf berefek seperti di PDF buatan Word, atau null untuk huruf
  /// biasa.
  static List<pw.TextLayer>? _layers(DocxRunStyle s) {
    if (s.effect == null && s.outline == null && s.filled) return null;
    final ink = _color(s.color ?? 0xFF000000), near = 0.04 * _size(s);
    const pale = PdfColor(0.753, 0.753, 0.753), gray = PdfColor(0.6, 0.6, 0.6);
    return [
      if (s.filled)
        ...switch (s.effect) {
          'shadow' => [pw.TextLayer(pale, dx: near, dy: -near), pw.TextLayer(ink)],
          'emboss' => [const pw.TextLayer(gray), pw.TextLayer(ink, dx: -1.92, dy: 1.92), pw.TextLayer(ink, dx: -0.96, dy: 0.96)],
          'imprint' => [pw.TextLayer(ink, dx: 1.92, dy: -1.92), const pw.TextLayer(gray), pw.TextLayer(ink, dx: 0.96, dy: -0.96)],
          _ => [pw.TextLayer(ink)],
        },
      if (s.outline case (final color, final width)) pw.TextLayer(_color(color), stroke: width),
    ];
  }

  /// (tinggi baris tunggal Word, tinggi baris paket pdf) untuk gaya ini.
  (double, double) _lineMetrics(DocxRunStyle s) {
    final (win, pdf) = _heights[_fontKey(s)] ?? (1.15, 1.15);
    return ((_fit(s)?.height ?? win) * s.size, pdf * s.size);
  }

  /// Tinggi huruf di atas garis dasar, em.
  double _ascent(DocxRunStyle s) => _fit(s)?.ascent ?? _ascents[_fontKey(s)] ?? 0.9;

  /// Jarak tambahan di atas huruf supaya garis dasarnya setinggi di Word, em.
  double _lead(DocxRunStyle s) {
    final key = _fontKey(s), fit = _fit(s);
    final m = _metrics[key];
    if (fit == null || m == null) {
      final lead = _leads[key] ?? 0;
      // Font tertanam bisa menulis dua ukuran tinggi yang berbeda; Word memakai
      // ukuran Windows.
      if (m == null || !key!.startsWith('emb:')) return lead;
      return lead + (_ascents[key] ?? 0) - m.ascent / m.unitsPerEm;
    }
    return fit.ascent + fit.gap - m.ascent / m.unitsPerEm;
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
    if (p.lineExact == null) {
      if (DocxSymbolWidget.lineOf(s.family) case (final up, final down)) return (p.lineFactor - 1) * (up + down) * _size(s);
    }
    final (_, pdfH) = _lineMetrics(s);
    return (_lineTarget(p, s) - pdfH).clamp(-pdfH * 0.5, 400).toDouble();
  }

  // ---------- Blok ----------

  /// Menyusun blok berurutan dengan aturan spasi paragraf Word:
  /// - jarak antar dua paragraf = yang terbesar dari "sesudah" dan "sebelum"
  ///   (tidak dijumlah);
  /// - "sebelum" dihapus untuk paragraf pertama setelah pindah halaman;
  /// - "sesudah" paragraf terakhir tetap dihitung (misalnya di dalam sel).
  /// [flow] untuk isi utama dokumen: judul tetap bersama paragraf sesudahnya.
  List<pw.Widget> _blocks(List<DocxBlock> blocks, double width, {bool flow = false}) {
    final out = <pw.Widget>[];
    var pendingAfter = 0.0;
    var afterBreak = false;
    List<pw.Widget>? frame;
    // Huruf besar awal paragraf, digambar bersama paragraf berikutnya.
    DocxParagraph? capital;
    // Susunan ini bisa berada di dalam tabel mengambang milik luar.
    final outer = _floats;
    _floats = [];
    // Gambar/kotak yang masih menjorok ke paragraf berikutnya.
    var obstacles = <_Obstacle>[];
    List<_Obstacle> moved(List<_Obstacle> list, double dy) => [
          for (final o in list)
            if (o.bottom - dy > 0) o.up(dy),
        ];
    void gap(double h) {
      if (h > 0) out.add(_Gap(_state, h));
    }

    for (final (index, b) in blocks.indexed) {
      final from = out.length, marks = _marks;
      switch (b) {
        case DocxSectionBreak():
          break;
        case DocxNoteSeparator():
          gap(pendingAfter);
          out.add(_separator(b.paragraph, width));
          pendingAfter = b.paragraph?.spaceAfter ?? 0;
          obstacles = [];
        case DocxPageBreak():
          if (flow) out.add(FlowBreak(column: b.column));
          pendingAfter = 0;
          afterBreak = true;
          obstacles = [];
        case DocxParagraph() when b.dropLines > 0 && index + 1 < blocks.length && blocks[index + 1] is DocxParagraph:
          capital = b;
          gap(math.max(b.spaceBefore, pendingAfter));
          pendingAfter = 0;
        case DocxParagraph() when !flow && b.frame && index + 1 < blocks.length && blocks[index + 1] is DocxParagraph:
          // Bingkai digambar menumpuk pada paragraf berikutnya.
          frame = _paragraph(b, width);
        case DocxParagraph() when frame != null:
          gap(math.max(b.spaceBefore, pendingAfter));
          out.add(pw.Stack(children: [
            pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: _paragraph(b, width)),
            pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: frame),
          ]));
          frame = null;
          pendingAfter = b.spaceAfter;
          afterBreak = false;
        case DocxParagraph():
          final g = afterBreak ? 0.0 : math.max(b.spaceBefore, pendingAfter);
          final drop = capital == null ? null : _dropCap(capital, b);
          final here = [
            ...moved(obstacles, g),
            ..._ownObstacles(b, width),
            if (drop != null && !capital!.dropMargin) _Obstacle(-10000, drop.$2, 0, drop.$3 - 0.5),
          ];
          capital = null;
          final widgets = _paragraph(b, width, obstacles: here, cap: drop?.$1);
          obstacles = moved(here, _lastHeight);
          final keep = flow && (b.keepNext || b.keepLines) && _estimate(b, width) < _bodyHeight * 0.6;
          if (keep) {
            final need = b.keepNext ? _needAfter(blocks, index, width, 0) : 0.0;
            out.add(_Keep(_state, widgets, g, need));
            if (need > 0) out.add(_Reclaim(need));
          } else {
            gap(g);
            out.addAll(widgets);
          }
          pendingAfter = b.spaceAfter;
          afterBreak = false;
        case DocxTable()
            when b.float != null &&
                index + 1 < blocks.length &&
                blocks.skip(index + 1).firstWhere((n) => n is! DocxTable || n.float == null, orElse: () => b)
                    is DocxParagraph &&
                _floating(b, width):
          _floats = [..._floats, b.float!];
        case DocxTable():
          gap(pendingAfter + (b.float?.vFrom == 'paragraph' ? math.max(0, b.float!.y ?? 0) : 0));
          obstacles = [];
          out.addAll(_table(b, width));
          pendingAfter = 0;
          afterBreak = false;
      }
      // Hanya widget bernomor catatan kaki yang perlu dicari letak nomornya.
      if (_marks > marks) _state.withNotes.addAll(out.skip(from));
    }
    gap(pendingAfter);
    _floats = outer;
    return out;
  }

  /// Isi di depan tab terakhir baris pertama, digambar menumpuk di atas teks.
  pw.Widget? _prefix;

  /// Tinggi (perkiraan) paragraf terakhir yang disusun [_paragraph].
  double _lastHeight = 0;

  /// Gambar/kotak yang dibungkus teks milik paragraf ini, dalam koordinat area
  /// teks (x dari tepi kiri area, y dari atas paragraf).
  List<_Obstacle> _ownObstacles(DocxParagraph p, double width) {
    final out = <_Obstacle>[];
    for (final a in [..._floats, ...p.inlines.whereType<DocxAnchor>()]) {
      if (!a.wrap || a.vFrom == 'line') continue;
      var y = a.y ?? 0;
      if (_page.verticalArea(a.vFrom) case (final start, final size)) {
        // Diukur dari kertas: perlu letak paragraf dari susunan sebelumnya.
        final top = _knownTops[a];
        if (top == null) continue;
        y = start +
            (a.y ??
                switch (a.vAlign) {
                  'center' => (size - a.height) / 2,
                  'bottom' || 'outside' => size - a.height,
                  _ => 0.0,
                }) -
            top;
      }
      final above = y - a.distTop, below = y + a.height + a.distBottom;
      if (a.topBottom) {
        out.add(_Obstacle(-10000, 10000, above, below));
        continue;
      }
      final (start, size) = switch (a.hFrom) {
        'page' => (-_page.marginLeft, _page.width),
        'leftMargin' || 'insideMargin' => (-_page.marginLeft, _page.marginLeft),
        'rightMargin' || 'outsideMargin' => (width, _page.marginRight),
        _ => (0.0, width),
      };
      final x = start +
          (a.x ??
              switch (a.hAlign) {
                'center' => (size - a.width) / 2,
                'right' || 'outside' => size - a.width,
                _ => 0.0,
              });
      out.add(_Obstacle(x - a.distLeft, x + a.width + a.distRight, above, below,
          outline: [for (final (px, py) in a.outline) (x + px * a.width, y + py * a.height)],
          padLeft: a.distLeft,
          padRight: a.distRight,
          side: a.wrapSide,
          gap: a.table == null ? _minWrap : 24));
    }
    return out;
  }

  /// Tabel mengambang yang menempel pada paragraf yang sedang disusun.
  List<DocxAnchor> _floats = [];

  /// Tabel [t] ditaruh di samping teks? Yang selebar halaman, atau terlalu
  /// tinggi untuk satu halaman, mengalir seperti tabel biasa.
  bool _floating(DocxTable t, double width) {
    final a = t.float;
    if (a == null) return false;
    a.tableHeight = _tableHeight(a.table!, t.width);
    if (a.height > _bodyHeight * 0.9) return false;
    return a.vFrom != 'paragraph' || t.width < width - 36;
  }

  /// Tinggi tabel tanpa dipotong halaman.
  double _tableHeight(DocxTable t, double width) {
    double content(DocxCell c, double w) {
      var h = 0.0, after = 0.0;
      for (final b in c.blocks) {
        if (b is DocxParagraph) {
          _paragraph(b, w);
          h += math.max(after, b.spaceBefore) + _lastHeight;
          after = b.spaceAfter;
        } else if (b is DocxTable) {
          h += after + _tableHeight(b, w);
          after = 0;
        }
      }
      return h + after + c.padTop + c.padBottom;
    }

    final marks = _marks;
    var total = 0.0;
    for (final row in t.rows) {
      var col = row.skip, h = 0.0, line = 0.0;
      for (final c in row.cells) {
        final w = t.grid.skip(col).take(c.span).fold(0.0, (a, b) => a + b);
        if (!c.mergedContinue && !c.mergedStart && c.turn == 0) {
          h = math.max(h, content(c, math.max(10, w - c.padLeft - c.padRight)));
        }
        line = math.max(line, c.borderTop?.width ?? 0);
        col += c.span;
      }
      final min = row.height ?? 0;
      total += line + (row.exact ? min : math.max(h, min)) + (t.spacing > 0 ? 2 * t.spacing + line : 0);
    }
    _marks = marks;
    return total + (t.rows.lastOrNull?.cells.fold<double>(0, (m, c) => math.max(m, c.borderBottom?.width ?? 0)) ?? 0);
  }

  /// Word tidak mengisi celah di samping gambar yang lebih sempit dari 1 inci.
  static const _minWrap = 72.0;

  /// Kata-kata paragraf (tiap kata bisa berisi beberapa gaya) dan tanda ganti
  /// baris paksa sesudahnya.
  List<(List<DocxText>, bool)> _words(DocxParagraph p) {
    final words = <(List<DocxText>, bool)>[];
    var cur = <DocxText>[];
    final buf = StringBuffer();
    DocxRunStyle? bufStyle;
    void flushBuf() {
      if (buf.isNotEmpty) cur.add(DocxText(buf.toString(), bufStyle!));
      buf.clear();
    }

    void endWord({bool newline = false}) {
      flushBuf();
      if (cur.isNotEmpty || newline) words.add((cur, newline));
      cur = [];
    }

    for (final i in p.inlines) {
      if (i is DocxFootnoteRef) {
        flushBuf();
        cur.add(_NoteText(i.number, i.label, i.style));
        continue;
      }
      if (i is DocxMath) {
        flushBuf();
        cur.addAll([for (final m in _formula(i)) _MathText(m, i.style)]);
        continue;
      }
      if (i is _MathText) {
        flushBuf();
        cur.add(i);
        continue;
      }
      final (text, st) = switch (i) {
        DocxText() => (i.style.caps ? i.text.toUpperCase() : i.text, i.style),
        DocxField() => (_fieldText(i), i.style),
        _ => ('', p.baseStyle),
      };
      for (final ch in text.split('')) {
        if (bufStyle != st) flushBuf();
        bufStyle = st;
        if (ch == ' ') {
          endWord();
        } else if (ch == '\n') {
          endWord(newline: true);
        } else {
          buf.write(ch);
        }
      }
    }
    endWord();
    return words;
  }

  double _wordWidth(List<DocxText> w) => w.fold(0.0, (a, t) => a + (t is _MathText ? t.math.width : _width(t.text, t.style)));

  /// Mengisi satu baris selebar [avail] mulai kata ke-[i]; mengembalikan kata
  /// berikutnya dan lebar baris itu.
  (int, double) _fillLine(DocxParagraph p, List<(List<DocxText>, bool)> words, int i, double avail) {
    var w = 0.0, n = 0;
    while (i < words.length) {
      final (word, forced) = words[i];
      final ww = _wordWidth(word);
      final before = n == 0 ? null : words[i - 1].$1;
      final sp = before == null ? 0.0 : _width(' ', before.isEmpty ? p.baseStyle : before.last.style);
      // Rata kiri-kanan: spasi boleh dirapatkan seperti di Word.
      final allowance = p.align == DocxAlign.justify ? math.min(0.25 * sp * n, 0.4 * ww) : 0.0;
      if (n > 0 && w + sp + ww > avail + 0.01 + allowance) break;
      w += sp + ww;
      n++;
      i++;
      if (forced) break;
    }
    return (i, w);
  }

  /// Menyusun baris paragraf yang bersebelahan dengan gambar/kotak: tiap baris
  /// mengisi ruang kosong di kiri dan kanannya, rata kiri-kanan dihitung
  /// sendiri. Sisa paragraf di bawahnya disusun biasa.
  /// Null bila paragraf tidak bersinggungan atau berisi tab.
  List<pw.Widget>? _wrapAround(DocxParagraph p, double inner, List<_Obstacle> obstacles) {
    if (p.inlines.any((i) => i is DocxImage || (i is DocxText && i.text.contains('\t')))) return null;
    final texts = p.inlines.whereType<DocxText>().toList();
    final style = texts.isEmpty ? p.baseStyle : texts.first.style;
    final step = _lineTarget(p, style);
    final words = _words(p);
    final firstIndent = _firstOffset(p);

    final lines = <pw.Widget>[];
    var top = 0.0;
    var i = 0;
    var lineNo = 0;
    var touched = false;
    var empty = words.isEmpty;
    while (i < words.length || empty) {
      if (obstacles.every((o) => o.bottom <= top)) break;
      // Ruang kosong di baris ini.
      var free = [(lineNo == 0 ? firstIndent : 0.0, inner)];
      double? nextTop;
      var least = _minWrap;
      for (final o in obstacles) {
        // Word: setiap baris yang bersinggungan sedikit pun ikut menyamping.
        final span = o.at(top, top + step);
        if (span == null) continue;
        touched = true;
        least = math.min(least, o.gap);
        nextTop = nextTop == null ? o.bottom : math.min(nextTop, o.bottom);
        final l = span.$1 - p.indentLeft, r = span.$2 - p.indentLeft;
        final wideLeft = l > inner - r;
        final useLeft = o.side == 'bothSides' || o.side == 'left' || (o.side == 'largest' && wideLeft);
        final useRight = o.side == 'bothSides' || o.side == 'right' || (o.side == 'largest' && !wideLeft);
        free = [
          for (final (a, b) in free) ...[
            if (l > a && useLeft) (a, math.min(b, l)),
            if (r < b && useRight) (math.max(a, r), b),
          ],
        ];
      }
      final full = nextTop == null;
      free = [
        for (final (a, b) in free)
          if (b - a >= (full ? 1 : math.min(least, inner))) (a, b),
      ];
      if (free.isEmpty) {
        // Tidak ada tempat di samping: lanjut tepat di bawah penghalang.
        final skip = math.max(0.5, (nextTop ?? top + step) - top);
        lines.add(pw.SizedBox(height: skip));
        top += skip;
        continue;
      }
      if (empty) {
        // Paragraf kosong tetap mengambil satu baris di bawah penghalang.
        lines.add(pw.SizedBox(height: step));
        top += step;
        empty = false;
        break;
      }
      final parts = <pw.Widget>[];
      final before = i;
      for (final (x, end) in free) {
        if (i >= words.length) break;
        final avail = end - x, from = i;
        final double w;
        (i, w) = _fillLine(p, words, i, avail);
        final line = [for (var k = from; k < i; k++) words[k].$1];
        final forced = words[i - 1].$2;
        final last = i >= words.length || forced;
        parts.add(_wrapPart(p, line, x, avail, w, justify: p.align == DocxAlign.justify && (!last || w > avail)));
        if (forced) break;
      }
      // Rumus yang tinggi meninggikan barisnya.
      final tall = words
          .sublist(before, i)
          .expand((w) => w.$1)
          .whereType<_MathText>()
          .fold(step, (h, t) => math.max(h, t.math.ascent + t.math.descent + step * 0.25));
      lines.add(pw.SizedBox(width: inner, height: tall, child: pw.Stack(children: parts)));
      top += tall;
      lineNo++;
    }
    if (!touched) return null;
    // Sisa paragraf dengan lebar penuh.
    if (i < words.length) {
      final rest = <DocxInline>[];
      for (var k = i; k < words.length; k++) {
        final (word, forced) = words[k];
        rest.addAll(word);
        if (k + 1 < words.length || forced) {
          rest.add(DocxText(forced ? '\n' : ' ', word.isEmpty ? style : word.last.style));
        }
      }
      lines.add(_rich(p, rest, inner));
      while (i < words.length) {
        i = _fillLine(p, words, i, inner).$1;
        top += step;
      }
    }
    _lastHeight = top;
    return lines;
  }

  /// Satu potongan baris di samping gambar, mulai [x] selebar [avail].
  pw.Widget _wrapPart(DocxParagraph p, List<List<DocxText>> words, double x, double avail, double natural,
      {required bool justify}) {
    final spaces = words.length - 1;
    final spaceW = _width(' ', words.isEmpty || words.first.isEmpty ? p.baseStyle : words.first.first.style);
    final factor = justify && spaces > 0 && spaceW > 0 ? 1 + (avail - natural) / spaces / spaceW : 1.0;
    final spans = <pw.InlineSpan>[];
    for (final (k, w) in words.indexed) {
      if (k > 0) {
        final st = words[k - 1].isEmpty ? p.baseStyle : words[k - 1].last.style;
        spans.add(pw.TextSpan(text: ' ', style: _style(st, 0).copyWith(wordSpacing: factor)));
      }
      for (final t in w) {
        t is _MathText ? spans.add(_mathSpan(t.math, _size(t.style))) : spans.addAll(_textSpans(t, t.text, 0, wordSpacing: factor));
      }
    }
    final width = justify ? avail : natural;
    final left = switch (p.align) {
      DocxAlign.center => x + (avail - natural) / 2,
      DocxAlign.right => x + avail - natural,
      _ => x,
    };
    return pw.Positioned(
      left: left,
      top: 0,
      child: pw.SizedBox(width: width + 1, child: pw.RichText(softWrap: false, text: pw.TextSpan(children: spans))),
    );
  }

  double get _bodyHeight => _page.height - _page.marginTop - _page.marginBottom;

  /// Jumlah baris paragraf, dipatahkan per kata seperti saat disusun.
  int _estimateLines(DocxParagraph p, double width) {
    if (p.inlines.any((i) => i is DocxImage || (i is DocxMath && i.display) || (i is DocxAnchor && i.vFrom == 'line'))) return 1;
    final inner = (width - p.indentLeft - p.indentRight).clamp(20.0, math.max(20.0, width)).toDouble();
    final words = _words(p);
    var lines = 0;
    for (var i = 0; i < words.length; lines++) {
      final first = lines == 0 ? _firstOffset(p) : 0.0;
      i = _fillLine(p, words, i, math.max(20.0, inner - first)).$1;
    }
    return math.max(1, lines);
  }

  /// Perkiraan tinggi paragraf.
  double _estimate(DocxParagraph p, double width) =>
      _estimateLines(p, width) * _lineTarget(p, p.baseStyle) +
      p.inlines.whereType<DocxMath>().where((m) => m.display).fold(0.0, (h, m) => h + _formulaHeight(m)) +
      (p.borderTop == null ? 0 : p.borderTop!.width + p.borderTop!.space) +
      (p.borderBottom == null ? 0 : p.borderBottom!.width + p.borderBottom!.space);

  /// Ruang yang harus tersedia di bawah paragraf "tetap dengan berikutnya":
  /// jarak ke paragraf berikutnya dan baris-baris pertamanya.
  double _needAfter(List<DocxBlock> blocks, int index, double width, int depth) {
    if (index + 1 >= blocks.length || depth > 4) return 0;
    final p = blocks[index] as DocxParagraph;
    final next = blocks[index + 1];
    switch (next) {
      case DocxParagraph():
        final g = math.max(p.spaceAfter, next.spaceBefore);
        if (next.keepNext) return g + _estimate(next, width) + _needAfter(blocks, index + 1, width, depth + 1);
        final lines = _estimateLines(next, width);
        // Dengan kontrol baris yatim, paragraf 3 baris tidak bisa dipecah 2+1.
        final first = !next.widowControl || lines < 2 ? 1 : (lines == 3 ? 3 : 2);
        return g + first * _lineTarget(next, next.baseStyle);
      case DocxTable():
        return p.spaceAfter + 16;
      case DocxPageBreak() || DocxSectionBreak() || DocxNoteSeparator():
        return 0;
    }
  }

  List<pw.Widget> _paragraph(DocxParagraph p, double width, {List<_Obstacle> obstacles = const [], pw.Widget? cap}) {
    _prefix = null;
    final floats = _floats;
    _floats = [];
    // Spasi sebelum/sesudah diatur oleh [_blocks].
    final out = <pw.Widget>[];
    final inner = (width - p.indentLeft - p.indentRight).clamp(20.0, width).toDouble();
    pw.Widget body;
    // Paket pdf tidak menambah jarak baris setelah baris terakhir; Word ya.
    var trailing = 0.0;
    final images = p.inlines.whereType<DocxImage>().toList();
    final lineBoxes = p.inlines.whereType<DocxAnchor>().where((a) => a.vFrom == 'line').toList();
    final onlyImages = (images.isNotEmpty || lineBoxes.isNotEmpty) &&
        p.inlines.every((i) =>
            i is DocxImage || (i is DocxAnchor && i.vFrom == 'line') || (i is DocxText && i.text.trim().isEmpty));
    _lastHeight = _estimate(p, width);
    List<pw.Widget>? wrapped;
    if (obstacles.isNotEmpty && !onlyImages) wrapped = _wrapAround(p, inner, obstacles);
    // Isi kotak teks disusun lewat [_paragraph] juga; simpan tinggi paragraf ini.
    final height = _lastHeight;
    if (wrapped != null) {
      body = pw.SizedBox();
      // Sisa paragraf (lebar penuh) tetap mendapat jarak baris di bawah baris
      // terakhirnya, seperti paragraf biasa.
      if (wrapped.last is pw.RichText) trailing = _text(p, inner).$2;
    } else if (p.inlines.isEmpty ||
        (p.isEmpty && images.isEmpty && lineBoxes.isEmpty && !p.inlines.any((i) => i is DocxText && i.text.contains('\n')))) {
      body = pw.SizedBox(height: _lineTarget(p, p.baseStyle));
    } else if (onlyImages) {
      body = pw.Wrap(
        alignment: switch (p.align) {
          DocxAlign.center => pw.WrapAlignment.center,
          DocxAlign.right => pw.WrapAlignment.end,
          _ => pw.WrapAlignment.start,
        },
        crossAxisAlignment: pw.WrapCrossAlignment.end,
        children: [
          for (final i in p.inlines)
            if (i is DocxText && i.text.isNotEmpty)
              // Spasi di antara gambar.
              pw.SizedBox(width: _width(i.text.replaceAll(RegExp(r'[^ ]'), ''), i.style))
            else if (i is DocxImage)
              _imageWidget(i, inner)
            else if (i is DocxAnchor && i.vFrom == 'line')
              _inlineShape(i),
        ],
      );
      // Word menambah jarak baris (di atas tinggi tunggal) di bawah gambar.
      final (natural, _) = _lineMetrics(p.baseStyle);
      trailing = _lineTarget(p, p.baseStyle) - natural;
    } else if (p.inlines.any((i) => i is DocxMath && i.display) &&
        p.inlines.every((i) => i is DocxAnchor || i is DocxMath || (i is DocxText && i.text.trim().isEmpty))) {
      (body, trailing) = _formulaBlock(p, inner);
    } else {
      (body, trailing) = _text(p, inner);
    }

    final prefix = cap ?? _prefix;
    _prefix = null;
    final label = p.listLabel;
    final labelStyle = p.labelStyle ?? p.baseStyle;
    final labelWidget = label == null || label.isEmpty ? null : _labelWidget(p, label, labelStyle);
    final labelX = -p.hanging -
        switch (p.labelAlign) {
          DocxAlign.right => _width(label ?? '', labelStyle),
          DocxAlign.center => _width(label ?? '', labelStyle) / 2,
          _ => 0.0,
        };
    // Butir Symbol lebih tinggi dari huruf teks: Word menurunkan baris pertama.
    if (p.labelSymbol) {
      const symbolAscent = 2059 / 2048;
      final asc = _ascent(p.baseStyle);
      final lift = (symbolAscent - asc) * p.baseStyle.size * (p.lineExact == null ? p.lineFactor : 1);
      if (lift > 0) out.add(pw.SizedBox(height: lift));
    }
    // Word menaruh jarak bawaan font di atas baris, bukan di bawahnya.
    var leading = 0.0;
    if (body is pw.RichText && p.lineExact == null) {
      final first = p.inlines.whereType<DocxText>().firstOrNull?.style ?? p.baseStyle;
      final lead = _lead(first) * _size(first);
      if (lead.abs() > 0.01) {
        leading = lead;
        // Bisa negatif: font aslinya lebih pendek dari penggantinya.
        out.add(lead > 0 ? pw.SizedBox(height: lead) : _Reclaim(-lead));
        trailing -= lead;
      }
    }
    final left = p.indentLeft.clamp(0, width * 0.8).toDouble();
    final right = p.indentRight.clamp(0, width * 0.5).toDouble();
    pw.Widget border(DocxBorder b) => pw.Padding(
          padding: pw.EdgeInsets.only(left: left, right: right),
          child: pw.Container(height: b.width, color: _color(b.color)),
        );
    if (p.borderTop case final b?) {
      out
        ..add(border(b))
        ..add(pw.SizedBox(height: b.space));
    }
    // Kontrol baris yatim hanya untuk paragraf teks dengan satu ukuran huruf.
    final texts = p.inlines.whereType<DocxText>().toList();
    final uniform = p.widowControl &&
        body is pw.RichText &&
        texts.isNotEmpty &&
        p.inlines.every((i) => i is DocxText || i is DocxField || i is DocxFootnoteRef || i is DocxAnchor) &&
        texts.every((t) => t.style.size == texts.first.style.size);
    final style = uniform ? texts.first.style : p.baseStyle;
    final anchors = [
      for (final a in [...floats, ...p.inlines.whereType<DocxAnchor>()])
        if (a.table case final t?)
          (
            a,
            pw.Column(
              mainAxisSize: pw.MainAxisSize.min,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: _table(t, t.width, left: 0),
            )
          )
        else if (a.vFrom != 'line')
          (a, _shape(a.image, a.box)),
    ];
    if (wrapped != null) {
      // Baris di samping gambar/kotak disusun satu per satu; sisa paragraf
      // (bila ada) memakai lebar penuh.
      // Gambar di belakang teks digambar bersama baris pertama, yang di depan
      // bersama baris terakhir supaya menutupi semua baris.
      var shift = 0.0;
      for (final (k, line) in wrapped.indexed) {
        final last = k == wrapped.length - 1, text = line is pw.RichText;
        out.add(_Indent(
          this,
          page: _page,
          anchors: k == 0 || last ? anchors : const [],
          anchorShift: shift,
          anchorLayer: k == 0 && last ? null : (k == 0 ? true : false),
          left: left,
          right: right,
          label: k == 0 ? labelWidget : null,
          labelX: labelX,
          prefix: k == 0 ? prefix : null,
          widow: text && p.widowControl,
          step: text ? _lineTarget(p, style) : 0,
          countLines: !p.skipLineNumbers,
          extra: text ? _extraLine(p, style) : 0,
          shading: p.shadingColor,
          borderLeft: p.borderLeft,
          borderRight: p.borderRight,
          child: line,
        ));
        if (line is pw.SizedBox) shift += line.height ?? 0;
      }
    } else {
      out.add(_Indent(
        this,
        page: _page,
        anchors: anchors,
        left: left,
        right: right,
        label: labelWidget,
        labelX: labelX,
        prefix: prefix,
        widow: uniform,
        step: body is pw.RichText ? _lineTarget(p, style) : 0,
        countLines: !p.skipLineNumbers,
        extra: body is pw.RichText ? _extraLine(p, style) : 0,
        lead: leading,
        after: trailing + p.spaceAfter,
        shading: p.shadingColor,
        borderLeft: p.borderLeft,
        borderRight: p.borderRight,
        child: body,
      ));
    }
    if (trailing.abs() > 0.001) out.add(_Gap(_state, trailing));
    if (p.borderBottom case final b?) {
      out
        ..add(pw.SizedBox(height: b.space))
        ..add(border(b));
    }
    _lastHeight = height;
    return out;
  }

  /// Label daftar sebagai satu baris teks. Garis dasarnya disamakan dengan
  /// baris pertama paragraf walau hurufnya berbeda.
  pw.Widget _labelWidget(DocxParagraph p, String label, DocxRunStyle style) {
    if (p.labelImage case final image?) {
      // Butir gambar berdiri di garis dasar, 9 point untuk huruf 11 point.
      final size = _size(style) * 9 / 11, first = p.inlines.whereType<DocxText>().firstOrNull?.style ?? p.baseStyle;
      final m = _metric(first);
      return _Drop(_drawn(image, size, size), (m == null ? 0.9 : m.ascent / m.unitsPerEm) * _size(first) - size);
    }
    final text = pw.RichText(
      softWrap: false,
      text: pw.TextSpan(children: _textSpans(DocxText(label, style), label, 0)),
    );
    if (style.family == p.baseStyle.family && style.size == p.baseStyle.size && style.bold == p.baseStyle.bold) return text;
    double top(DocxRunStyle s) {
      final m = _metric(s);
      return (m == null ? 0.9 : m.ascent / m.unitsPerEm) * _size(s);
    }

    final first = p.inlines.whereType<DocxText>().firstOrNull?.style ?? p.baseStyle;
    final drop = top(first) - (label.runes.every((r) => _symbol(style, r) != null) ? _inkTop(label, style) : top(style));
    return drop.abs() < 0.01 ? text : _Drop(text, drop);
  }

  /// Tinggi simbol tertinggi di atas garis dasar.
  double _inkTop(String text, DocxRunStyle s) =>
      text.runes.fold(0.0, (h, r) => math.max(h, (_symbol(s, r)?.top ?? 0) * _size(s)));

  /// Huruf besar di awal paragraf: garis dasarnya di baris ke-[dropLines]
  /// paragraf [next], teksnya mengalir di sampingnya.
  (pw.Widget, double, double)? _dropCap(DocxParagraph cap, DocxParagraph next) {
    final t = cap.inlines.whereType<DocxText>().firstOrNull;
    if (t == null || t.text.isEmpty) return null;
    final body = next.inlines.whereType<DocxText>().firstOrNull?.style ?? next.baseStyle;
    final step = _lineTarget(next, body), m = _metric(t.style), n = _metric(body);
    final height = cap.dropLines * step;
    final base = (cap.dropLines - 1) * step + (n == null ? 0.9 : n.ascent / n.unitsPerEm) * _size(body);
    final top = base - (m == null ? 0.9 : m.ascent / m.unitsPerEm) * _size(t.style);
    final width = _width(t.text, t.style);
    final x = cap.dropMargin ? -width - cap.dropGap - next.indentLeft : -next.indentLeft;
    final text = pw.RichText(softWrap: false, text: pw.TextSpan(children: _textSpans(t, t.text, 0)));
    return (_Drop(text, top, x), width + cap.dropGap, height);
  }

  /// Gambar atau bentuk berukuran tetap.
  pw.Widget _shape(DocxImage? image, DocxTextBox? box) {
    if (box == null) {
      return _drawn(image!, image.width, image.height);
    }
    if (box.chart case final chart?) {
      return DocxChartWidget(chart, box.width, box.height, (font: _font, width: _width));
    }
    final innerW = (box.width - box.insetLeft - box.insetRight).clamp(10.0, 2000.0).toDouble();
    return DocxShapeWidget(
      box,
      art: box.art == null ? const [] : _artLines(box.art!),
      picture: box.picture == null ? null : _shape(box.picture, null),
      children: [
        for (final c in box.children)
          // Gambar isi bentuk mengikuti ukuran bentuknya.
          (c.x, c.y, c.width, c.height, _shape(c.image, c.box)),
      ],
      content: box.blocks.isEmpty
          ? null
          : pw.Column(
              mainAxisSize: pw.MainAxisSize.min,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: _blocks(box.blocks, innerW),
            ),
    );
  }

  /// Gambar titik, atau gambar vektor Windows yang digambar ulang.
  pw.Widget _drawn(DocxImage i, double w, double h, {pw.BoxFit fit = pw.BoxFit.fill}) {
    final body = DocxMetafileWidget.supports(i.bytes)
        ? DocxMetafileWidget(
            i.bytes, w, h, (font: _font, width: _width, ascent: _ascent, height: (s) => _lineMetrics(s).$1 / s.size, has: _hasGlyph),
            crop: i.crop)
        : pw.Image(pw.MemoryImage(i.bytes), width: w, height: h, fit: fit);
    return i.opacity < 1 ? pw.Opacity(opacity: i.opacity, child: body) : body;
  }

  /// Word meratakan WordArt menurut tinta huruf yang sudah diputar, bukan
  /// kotaknya: geseran dari letak kotak untuk perataan ini.
  (double, double) _artShift(DocxTextBox? box, String? h, String? v) {
    if (box?.art == null || (h == null && v == null)) return (0, 0);
    final ink = DocxShapeWidget(box!, art: _artLines(box.art!)).inkBounds;
    if (ink == null) return (0, 0);
    final (l, t, r, b) = ink;
    return (
      switch (h) {
        null => 0,
        'center' => box.width / 2 - (l + r) / 2,
        'right' || 'outside' => box.width - r,
        _ => -l,
      },
      switch (v) {
        null => 0,
        'center' => box.height / 2 - (t + b) / 2,
        'bottom' || 'outside' => box.height - b,
        _ => -t,
      },
    );
  }

  /// Garis huruf WordArt, satu daftar per baris teks.
  List<GlyphPath> _artLines(DocxWordArt art) {
    final font = _fitted(art.style) ?? _metric(art.style);
    if (font == null) return const [];
    final reader = GlyphReader(font);
    final upm = font.unitsPerEm;
    return [
      for (final line in art.text.split('\n'))
        () {
          final out = <(String, List<double>)>[];
          var x = 0.0;
          for (final rune in line.runes) {
            final g = font.charToGlyphIndexMap[rune] ?? 0;
            for (final (op, v) in reader.read(g)) {
              out.add((op, [for (var i = 0; i < v.length; i += 2) ...[v[i] + x, v[i + 1]]]));
            }
            x += (font.glyphInfoMap[g]?.advanceWidth ?? 0.5) * upm;
          }
          return out;
        }(),
    ];
  }

  pw.Widget _imageWidget(DocxImage i, double maxWidth) {
    final maxHeight = _page.height - _page.marginTop - _page.marginBottom - 40;
    var w = i.width, h = i.height;
    // Word membiarkan gambar sedikit melewati tepi, misalnya di dalam sel.
    if (w > maxWidth + 6) {
      h = h * maxWidth / w;
      w = maxWidth;
    }
    if (h > maxHeight) {
      w = w * maxHeight / h;
      h = maxHeight;
    }
    pw.Widget body;
    try {
      body = _drawn(i, w, h, fit: pw.BoxFit.contain);
    } catch (_) {
      body = pw.SizedBox(width: w, height: h);
    }
    return _spaced(body, i.spaceTop, i.spaceBottom, i.spaceLeft, i.spaceRight);
  }

  pw.Widget _inlineShape(DocxAnchor a) => _spaced(_shape(a.image, a.box), a.distTop, a.distBottom, a.distLeft, a.distRight);

  pw.Widget _spaced(pw.Widget child, double above, double below, double left, double right) => above <= 0 && below <= 0 && left <= 0 && right <= 0
      ? child
      : pw.Padding(padding: pw.EdgeInsets.fromLTRB(math.max(0, left), math.max(0, above), math.max(0, right), math.max(0, below)), child: child);

  pw.TextAlign _align(DocxAlign a) => switch (a) {
        DocxAlign.center => pw.TextAlign.center,
        DocxAlign.right => pw.TextAlign.right,
        DocxAlign.justify => pw.TextAlign.justify,
        DocxAlign.left => pw.TextAlign.left,
      };

  /// Isi teks paragraf. Baris yang memakai tab disusun per posisi tab supaya
  /// kolom seperti "Nama : ..." tetap lurus.
  /// Mengembalikan widget dan jarak yang masih harus ditambahkan di bawahnya.
  /// Gaya huruf di akhir paragraf, penentu jarak di bawah baris terakhirnya.
  static DocxRunStyle _endStyle(DocxParagraph p) =>
      p.inlines.whereType<DocxText>().where((t) => t.style.vertical == 0 && t.text.isNotEmpty).lastOrNull?.style ??
      p.baseStyle;

  (pw.Widget, double) _text(DocxParagraph p, double width) {
    _prefix = null;
    final hasTab = p.inlines.any((i) => i is DocxText && i.text.contains('\t'));
    final first = _firstOffset(p);
    final extra = _extraLine(p, _endStyle(p));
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
        final (fixed, rest, start) = _tabLine(p, line, width, n == 0 ? first : 0);
        if (rest == null) {
          rows.add(fixed);
          continue;
        }
        // Teks setelah tab terakhir mengalir seperti paragraf biasa: baris
        // lanjutannya kembali ke tepi kiri paragraf.
        final text = _rich(p, rest, width, start);
        if (lines.length == 1) {
          _prefix = fixed;
          return (text, extra);
        }
        rows.add(pw.Stack(overflow: pw.Overflow.visible, children: [text, pw.Positioned(left: 0, top: 0, child: fixed)]));
        if (extra > 0) rows.add(pw.SizedBox(height: extra));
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

  /// Teks dengan gayanya; nomor catatan kaki ikut dicatat letaknya.
  pw.TextSpan _textSpan(DocxText t, String text, double extra, {double? wordSpacing}) {
    final st = t.style;
    if (t is _NoteText) _marks++;
    return pw.TextSpan(
      text: text,
      style: _style(st, extra).copyWith(wordSpacing: wordSpacing),
      baseline: st.raise + (st.vertical == 1 ? st.size * 0.33 : (st.vertical == -1 ? -st.size * 0.12 : 0)),
      annotation: t is _NoteText ? FlowNoteMark(_state, t.note) : null,
    );
  }

  /// Seperti [_textSpan], dengan simbol yang digambar sendiri.
  /// [lead]: jarak yang sudah diberikan di atas baris, em.
  List<pw.InlineSpan> _textSpans(DocxText t, String text, double extra, {double? wordSpacing, double lead = 0}) {
    final st = t.style;
    if (t is _NoteText || !text.runes.any((r) => _symbol(st, r) != null)) {
      return [_textSpan(t, text, extra, wordSpacing: wordSpacing)];
    }
    final line = DocxSymbolWidget.lineOf(st.family);
    final out = <pw.InlineSpan>[];
    final buf = StringBuffer();
    void flush() {
      if (buf.isEmpty) return;
      out.add(_textSpan(DocxText('', st), buf.toString(), extra, wordSpacing: wordSpacing));
      buf.clear();
    }

    for (final r in text.runes) {
      final symbol = _symbol(st, r);
      if (symbol == null) {
        buf.writeCharCode(r);
        continue;
      }
      flush();
      final w = DocxSymbolWidget(symbol, _size(st), _color(st.color ?? 0xFF000000), line == null ? null : (line.$1 - lead, line.$2));
      out.add(pw.WidgetSpan(child: w, baseline: w.baseline + st.raise, style: pw.TextStyle(lineSpacing: extra)));
    }
    flush();
    return out;
  }

  /// Awal teks baris pertama terhadap tepi kiri paragraf: jorokan atau
  /// gantungan, atau tempat teks mulai setelah label daftar.
  double _firstOffset(DocxParagraph p) {
    final label = p.listLabel;
    if (label == null) return p.firstLine;
    final style = p.labelStyle ?? p.baseStyle;
    final w = _width(label, style), x = -p.hanging;
    final end = switch (p.labelAlign) { DocxAlign.right => x, DocxAlign.center => x + w / 2, _ => x + w };
    if (p.labelSuffix == 'nothing') return end;
    if (p.labelSuffix == 'space') return end + _width(' ', style);
    final next = p.tabs.where((t) => t.pos - p.indentLeft > end + 0.05).firstOrNull;
    if (end <= 0.05) return next == null ? 0 : math.min(0, next.pos - p.indentLeft);
    if (next != null) return next.pos - p.indentLeft;
    final abs = end + p.indentLeft;
    return ((abs / doc.defaultTab).floor() + 1) * doc.defaultTab - p.indentLeft;
  }

  List<pw.InlineSpan> _spans(DocxParagraph p, List<DocxInline> inlines, double width) => [
        for (final i in inlines)
          ...switch (i) {
            _MathText() => [_mathSpan(i.math, _size(i.style))],
            DocxMath() => [for (final m in _formula(i)) _mathSpan(m, _size(i.style))],
            DocxText() =>
              _textSpans(i, (i.style.caps ? i.text.toUpperCase() : i.text).replaceAll('\t', '    '), _extraLine(p, i.style),
                  lead: _lead(p.inlines.whereType<DocxText>().firstOrNull?.style ?? p.baseStyle)),
            DocxImage() => [pw.WidgetSpan(child: _imageWidget(i, width))],
            DocxField() => [_textSpan(DocxText('', i.style), _fieldText(i), _extraLine(p, i.style))],
            DocxFootnoteRef() => [_textSpan(_NoteText(i.number, i.label, i.style), i.label, _extraLine(p, i.style))],
            // Bentuk sebaris dengan teks; yang mengambang digambar terpisah.
            DocxAnchor() when i.vFrom == 'line' => [pw.WidgetSpan(child: _inlineShape(i))],
            DocxAnchor() || DocxInlineBreak() => const <pw.InlineSpan>[],
          },
      ];

  pw.RichText _rich(DocxParagraph p, List<DocxInline> inlines, double width, [double firstLine = 0]) {
    final spans = <pw.InlineSpan>[
      if (firstLine != 0) pw.WidgetSpan(child: DocxShift(firstLine)),
    ];
    spans.addAll(_spans(p, inlines, width));
    // Bingkai teks menambah setengah point di atas dan di bawah barisnya.
    final framed = p.lineExact == null && p.align != DocxAlign.justify
        ? inlines.whereType<DocxText>().where((t) => t.style.border != null).firstOrNull?.style
        : null;
    if (framed != null) {
      final m = _metric(framed), s = _size(framed);
      final up = (m == null ? 0.9 : m.ascent / m.unitsPerEm) * s + 0.5;
      final down = (m == null ? 0.25 : m.descent.abs() / m.unitsPerEm) * s + 0.5;
      spans.add(pw.WidgetSpan(
          child: DocxShift(0, up + down), baseline: -down, style: pw.TextStyle(lineSpacing: _extraLine(p, framed))));
    }
    if (spans.every((s) => s is pw.WidgetSpan && s.child is DocxShift) || spans.isEmpty) spans.add(pw.TextSpan(text: ' ', style: _style(p.baseStyle, 0)));
    return pw.RichText(
      text: pw.TextSpan(children: spans, style: _style(p.baseStyle, _extraLine(p, p.baseStyle))),
      textAlign: _align(p.align),
      // Paragraf panjang boleh bersambung ke halaman berikutnya.
      overflow: pw.TextOverflow.span,
    );
  }

  /// Mengembalikan isi yang letaknya tetap dan, bila segmen terakhir boleh
  /// turun baris, segmen itu beserta awalnya di baris pertama.
  (pw.Widget, List<DocxInline>?, double) _tabLine(DocxParagraph p, List<DocxInline> line, double width, double firstLine) {
    // Kumpulkan segmen di antara tab; gambar dan nomor catatan ikut.
    final segments = <List<DocxInline>>[[]];
    for (final inline in line) {
      final i = switch (inline) {
        DocxField() => DocxText(_fieldText(inline), inline.style),
        DocxFootnoteRef() => _NoteText(inline.number, inline.label, inline.style),
        _ => inline,
      };
      if (i is! DocxText || i is _MathText) {
        if (i is DocxImage || i is DocxMath || i is _MathText || (i is DocxAnchor && i.vFrom == 'line')) segments.last.add(i);
        continue;
      }
      if (i is _NoteText) {
        segments.last.add(i);
        continue;
      }
      final parts = i.text.split('\t');
      for (var k = 0; k < parts.length; k++) {
        if (k > 0) segments.add([]);
        if (parts[k].isNotEmpty) segments.last.add(DocxText(parts[k], i.style));
      }
    }
    double segWidth(List<DocxInline> s) => s.fold(
        0.0,
        (w, t) =>
            w +
            switch (t) {
              _MathText() => t.math.width,
              DocxMath() => _formula(t).fold(0.0, (w, m) => w + m.width),
              DocxText() => _width(t.style.caps ? t.text.toUpperCase() : t.text, t.style),
              DocxImage() => t.width,
              DocxAnchor() => t.width,
              _ => 0.0,
            });
    DocxRunStyle lastStyle(List<DocxInline> s) => s.whereType<DocxText>().lastOrNull?.style ?? p.baseStyle;

    final placed = <(double, List<DocxInline>, String?)>[];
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
      // Indentasi gantung juga berlaku sebagai titik tab.
      if (x < -0.05 && (stop == null || stop.pos > p.indentLeft)) stop = DocxTabStop(p.indentLeft, DocxTabAlign.left);
      stop ??= DocxTabStop(((abs / doc.defaultTab).floor() + 1) * doc.defaultTab, DocxTabAlign.left);
      final w = segWidth(segments[k]);
      final stopX = stop.pos - p.indentLeft;
      var start = switch (stop.align) {
        DocxTabAlign.left => stopX,
        DocxTabAlign.right => stopX - w,
        DocxTabAlign.center => stopX - w / 2,
        // Tanda desimal pertama tepat di titik tab.
        DocxTabAlign.decimal => stopX - segWidth(_untilMark(segments[k])),
      };
      if (start < x) start = x;
      if (start > width) start = x + 4;
      String? leader;
      if (stop.leader != null && segments[k - 1].isNotEmpty) {
        final style = lastStyle(segments[k - 1]);
        final lw = _width(stop.leader!, style);
        final n = lw <= 0 ? 0 : ((start - x - 2) / lw).floor();
        if (n > 0) leader = stop.leader! * n;
      }
      placed.add((start, segments[k], leader));
      x = start + w;
      lastAlign = stop.align;
    }

    pw.Widget seg(List<DocxInline> s) => pw.RichText(
          softWrap: false,
          textAlign: pw.TextAlign.left,
          text: pw.TextSpan(children: [
            ..._spans(p, s, width),
            if (s.isEmpty) pw.TextSpan(text: ' ', style: _style(p.baseStyle, 0)),
          ]),
        );

    // Gambar sebaris meninggikan baris.
    final tallest = segments.expand((s) => s).fold(0.0, (m, i) => switch (i) {
          DocxImage() => math.max(m, i.height),
          DocxAnchor() => math.max(m, i.height),
          _ => m,
        });
    final single = _lineTarget(p, p.baseStyle);
    final lineH = tallest > 0 ? math.max(single, tallest + single * 0.22) : single;
    final last = placed.last;
    final lastWraps = lastAlign == DocxTabAlign.left && last.$1 < width - 20;
    final fixed = lastWraps ? placed.sublist(0, placed.length - 1) : placed;
    final children = <pw.Widget>[];
    void lead(String text, (double, List<DocxInline>, String?) after) => children.add(pw.Positioned(
          left: after.$1 + segWidth(after.$2) + 1,
          top: 0,
          child: pw.Text(text, softWrap: false, style: _style(lastStyle(after.$2), 0)),
        ));
    for (final (k, (start, s, leader)) in fixed.indexed) {
      if (leader != null && k > 0) lead(leader, fixed[k - 1]);
      if (start < width && s.isNotEmpty) children.add(pw.Positioned(left: start, top: 0, child: seg(s)));
    }
    // Pengisi (titik-titik) menuju segmen terakhir yang bisa turun baris.
    if (lastWraps && last.$3 != null && fixed.isNotEmpty) lead(last.$3!, fixed.last);
    final stack = pw.SizedBox(
      width: width,
      height: lineH,
      child: pw.Stack(overflow: pw.Overflow.visible, children: children),
    );
    return lastWraps ? (stack, last.$2, last.$1) : (stack, null, 0);
  }

  /// Bagian segmen sebelum tanda desimal pertamanya.
  List<DocxInline> _untilMark(List<DocxInline> segment) {
    final out = <DocxInline>[];
    for (final i in segment) {
      final at = i is DocxText ? i.text.indexOf(doc.decimalMark) : -1;
      if (at >= 0) return [...out, DocxText((i as DocxText).text.substring(0, at), i.style)];
      out.add(i);
    }
    return out;
  }

  // ---------- Rumus ----------

  final Map<DocxMath, List<MathLayout>> _formulas = {};

  /// Rumus yang sudah disusun, dipecah di tempat baris boleh patah.
  List<MathLayout> _formula(DocxMath m) =>
      _formulas[m] ??= MathTypesetter(_size(m.style), _color(m.style.color ?? 0xFF000000), _mathFont)
          .pieces(m.node, display: m.display);

  final Map<String, pw.Font> _mathFonts = {};

  (pw.Font, TtfParser)? _mathFont(int rune, bool italic, bool bold) {
    final suffix = bold && italic ? 'bi' : bold ? 'b' : italic ? 'i' : 'r';
    for (final family in const ['caladea', 'libserif', 'libsans', 'carlito']) {
      if (family == 'caladea') {
        // Huruf rumus di Word memakai Cambria Math.
        final m = _fitted(DocxRunStyle(size: 11, family: 'Cambria', font: DocxFontKind.serif, bold: bold, italic: italic));
        if (m != null && (m.charToGlyphIndexMap[rune] ?? 0) != 0) {
          return (_mathFonts[suffix] ??= pw.Font.ttf(m.bytes), m);
        }
      }
      final key = '$family-$suffix', m = _metrics[key];
      if (m != null && (m.charToGlyphIndexMap[rune] ?? 0) != 0) return (_fonts[key]!, m);
    }
    return null;
  }

  pw.WidgetSpan _mathSpan(MathLayout m, double size) {
    // Pecahan di dalam baris diberi sedikit ruang di atasnya.
    final w = DocxMathWidget(m, above: m.simple ? 0 : 0.13 * size);
    return pw.WidgetSpan(child: w, baseline: -w.descent);
  }

  double _formulaHeight(DocxMath m) =>
      _formula(m).fold(0.0, (h, x) => math.max(h, x.ascent + x.descent));

  /// Rumus yang berdiri sendiri, dipecah bila lebih lebar dari kolom.
  (pw.Widget, double) _formulaBlock(DocxParagraph p, double width) {
    final rows = <pw.Widget>[];
    for (final m in p.inlines.whereType<DocxMath>()) {
      // Word menjorokkan baris lanjutan satu inci.
      final indent = math.min(72.0, width / 4);
      final lines = <(double, List<MathLayout>)>[(0, [])];
      var w = 0.0;
      for (final piece in _formula(m)) {
        if (w > 0 && w + piece.width > width + 0.1) {
          lines.add((indent, []));
          w = indent;
        }
        lines.last.$2.add(piece);
        w += piece.width;
      }
      double end((double, List<MathLayout>) l) => l.$2.fold(l.$1, (s, x) => s + x.width);
      final room = math.max(0.0, width - lines.fold(0.0, (s, l) => math.max(s, end(l))));
      final start = switch (m.align) { DocxAlign.left => 0.0, DocxAlign.right => room, _ => room / 2 };
      final (above, below) = _formulaLeading(m);
      for (final (dx, line) in lines) {
        // Paling rendah setinggi satu baris Cambria Math.
        final em = _size(m.style);
        final asc = math.max(0.95 * em, line.fold(0.0, (h, x) => math.max(h, x.ascent)) + above);
        final desc = math.max(0.335 * em, line.fold(0.0, (h, x) => math.max(h, x.descent)) + below);
        rows.add(pw.SizedBox(
          width: width,
          height: asc + desc,
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.SizedBox(width: start + dx),
              for (final x in line) DocxMathWidget(x, above: asc - x.ascent, below: desc - x.descent),
            ],
          ),
        ));
      }
    }
    return (pw.Column(mainAxisSize: pw.MainAxisSize.min, children: rows), 0);
  }

  /// Ruang di atas dan di bawah rumus yang berdiri sendiri.
  (double, double) _formulaLeading(DocxMath m) => (0.115 * _size(m.style), 0.115 * _size(m.style));

  // ---------- Tabel ----------

  /// Baris tabel sebagai widget terpisah supaya bisa pindah atau terpotong
  /// halaman satu per satu.
  List<pw.Widget> _table(DocxTable t, double width, {double? left}) {
    var grid = t.grid;
    var total = grid.fold(0.0, (a, b) => a + b);
    if (total <= 0) {
      grid = List.filled(grid.length, math.max(40.0, width - t.indent) / grid.length);
      total = grid.fold(0.0, (a, b) => a + b);
    }
    // Tabel boleh melewati margin, tetapi tidak keluar kertas.
    final most = math.max(width, _page.width - _page.marginLeft) + 6;
    if (total > most) {
      final scale = math.max(40.0, width) / total;
      grid = [for (final g in grid) g * scale];
      total *= scale;
    }
    final x0 = left ??
        switch ((t.float?.hAlign, t.align)) {
          ('center', _) || (null, DocxAlign.center) when t.float?.x == null => (width - total) / 2,
          ('right' || 'outside', _) || (null, DocxAlign.right) when t.float?.x == null => width - total,
          _ when t.float != null => (t.float!.x ?? 0) - (t.float!.hFrom == 'page' ? _page.marginLeft : 0),
          _ => t.indent,
        };
    // Sel berjarak: ruang di antara bingkai dibagi menurut lebar kolomnya.
    final s = t.spacing, line = t.frameLeft?.width ?? 0;
    final from = x0 + 2 * s + 1.66 * line, seam = 2 * s + 2 * line;
    double place(double at) => s <= 0 ? at : from + (at - x0) * (total - 4 * s - 2 * line + seam) / total;
    final columns = <int, int>{};
    final out = <_TableRow>[];
    final heads = <pw.Widget>[];
    var leading = true;
    final merges = <int, _Merge>{};
    for (final (n, row) in t.rows.indexed) {
      var col = row.skip;
      var x = x0 + grid.take(col).fold(0.0, (a, b) => a + b);
      final cells = <_RowCell>[];
      final marks = _marks;
      for (final c in row.cells) {
        final w = grid.skip(col).take(c.span).fold(0.0, (a, b) => a + b);
        final cx = place(x), cw = s <= 0 ? w : place(x + w) - place(x) - seam;
        final cell = _RowCell(c, cx, cw, const []);
        final filled = _RowCell(c, cx, cw, c.mergedContinue || c.turn != 0 ? const [] : _blocks(c.blocks, cell.inner));
        if (c.turn != 0 && !c.mergedContinue) filled.upright = (length) => _blocks(c.blocks, length);
        if (c.mergedStart) {
          filled.merge = merges[col] = _Merge(n, filled);
        } else if (c.mergedContinue && merges[col] != null) {
          filled.merge = merges[col]!..last = n;
        } else {
          merges.remove(col);
        }
        cells.add(filled);
        x += w;
        col += c.span;
      }
      if (cells.isEmpty) continue;
      final widget = _TableRow(this, n, row, cells, heads,
          last: n == t.rows.length - 1, table: t, x0: x0, total: total, columns: columns);
      leading = leading && row.header;
      if (leading) heads.add(widget);
      if (_marks > marks) _state.withNotes.add(widget);
      out.add(widget);
    }
    return out;
  }
}
