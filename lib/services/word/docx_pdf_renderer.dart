import 'dart:math' as math;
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
  /// Nomor halaman dan jumlah halaman saat menyusun header/footer.
  int? _pageNo, _pageCount;
  /// Catatan kaki: halaman (nomor dokumen) tempat nomornya tampil, dari
  /// susunan sebelumnya, dan yang tercatat pada susunan sekarang.
  Map<int, int> _footnotePage = {};
  Map<int, int> _footnoteSeen = {};
  /// Catatan yang terdorong ke halaman berikutnya bersama nomornya: ruangnya
  /// tetap dipesan (tak terlihat) di halaman semula agar nomornya tidak
  /// kembali naik, seperti Word memindahkan baris yang tidak muat.
  final Map<int, int> _footnoteReserve = {};
  /// Kertas bagian yang sedang disusun.
  DocxPage _page = const DocxPage();
  /// Widget isi pertama di tiap halaman (untuk aturan spasi di awal halaman).
  final Map<Object, Object> _firstOnPage = {};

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
    final first = pw.Document(creator: 'Nih Kompress', producer: 'Nih Kompress');
    // Spasi teks rata kiri-kanan boleh dirapatkan seperti di Word.
    pw.RichText.justifyCompression = true;
    try {
      // Catatan kaki menempati bawah halaman tempat nomornya muncul, dan
      // ruangnya menggeser isi: susun ulang sampai letaknya tetap.
      for (var pass = 0;; pass++) {
        final pdf = pass == 0 ? first : pw.Document(creator: 'Nih Kompress', producer: 'Nih Kompress');
        _footnoteSeen = {};
        for (final section in doc.sections) {
          _addSection(pdf, section);
        }
        final bytes = await pdf.save();
        final stable = _footnoteSeen.length == _footnotePage.length &&
            _footnoteSeen.entries.every((e) => _footnotePage[e.key] == e.value);
        if (doc.footnotes.isEmpty || stable || pass >= 8) {
          return (bytes, pdf.document.pdfPageList.pages.length);
        }
        _footnotePage = _nextFootnotePages();
      }
    } finally {
      pw.RichText.justifyCompression = false;
    }
  }

  /// Satu bagian dokumen: kertas, margin, dan header/footer sendiri,
  /// selalu mulai di halaman baru.
  void _addSection(pw.Document pdf, DocxSection section) {
    final page = section.page;
    _page = page;
    final content = section.blocks.isEmpty
        ? <pw.Widget>[pw.SizedBox()]
        : _blocks(section.blocks, page.contentWidth, flow: true);
    // Header dan footer mulai di jaraknya dari tepi kertas. Isinya yang
    // lebih tinggi dari margin mendorong isi halaman, seperti di Word.
    final headerTop = page.header.clamp(0, page.marginTop).toDouble();
    final footerBottom = page.footer.clamp(0, page.marginBottom).toDouble();
    final hasFloats = [...section.headers.values, ...section.footers.values].any((h) => h.floats.isNotEmpty);
    int? first; // nomor halaman dokumen tempat bagian ini mulai
    (int, int) where(pw.Context ctx) {
      first ??= ctx.pageNumber;
      final local = ctx.pageNumber - first! + 1;
      return (local, section.pageStart == null ? ctx.pageNumber : section.pageStart! + local - 1);
    }

    DocxHeaderFooter? headerOf(pw.Context ctx) {
      final (local, number) = where(ctx);
      return section.headerFor(local, number, doc.evenAndOdd);
    }

    DocxHeaderFooter? footerOf(pw.Context ctx) {
      final (local, number) = where(ctx);
      return section.footerFor(local, number, doc.evenAndOdd);
    }

    pdf.addPage(pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat(
          page.width,
          page.height,
          marginTop: headerTop,
          marginBottom: footerBottom,
          marginLeft: page.marginLeft,
          marginRight: page.marginRight,
        ),
        theme: pw.ThemeData.withFont(base: _font(const DocxRunStyle(size: 11))),
        buildBackground: hasFloats ? (ctx) => _floatLayer(page, [headerOf(ctx), footerOf(ctx)], behind: true) : null,
        buildForeground: hasFloats ? (ctx) => _floatLayer(page, [headerOf(ctx), footerOf(ctx)], behind: false) : null,
      ),
      header: (ctx) =>
          _headerFooterArea(page, headerOf(ctx), ctx, where(ctx).$2, page.marginTop - headerTop, top: true),
      footer: (ctx) {
        final area =
            _headerFooterArea(page, footerOf(ctx), ctx, where(ctx).$2, page.marginBottom - footerBottom, top: false);
        final notes = _footnoteArea(page, ctx.pageNumber);
        if (notes == null) return area;
        return pw.Column(
          mainAxisSize: pw.MainAxisSize.min,
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [notes, area],
        );
      },
      maxPages: 2000,
      build: (_) => content,
    ));
  }

  /// Garis pemisah dan catatan kaki halaman ini, tepat di atas margin bawah.
  pw.Widget? _footnoteArea(DocxPage page, int pageNumber) {
    final numbers = [
      for (final e in _footnotePage.entries)
        if (e.value == pageNumber && doc.footnotes.containsKey(e.key)) e.key,
    ]..sort();
    final reserved = [
      for (final e in _footnoteReserve.entries)
        if (e.value == pageNumber && _footnotePage[e.key] != pageNumber && doc.footnotes.containsKey(e.key)) e.key,
    ]..sort();
    if (numbers.isEmpty && reserved.isEmpty) return null;
    _page = page;
    final sep = doc.footnoteSeparator;
    final sepStyle = sep?.baseStyle ?? const DocxRunStyle(size: 11);
    final sepHeight = sep == null ? _lineMetrics(sepStyle).$1 : _lineTarget(sep, sepStyle);
    // Garis Word: 144 pt, sedikit di atas garis dasar baris pemisah.
    final ascent = (_ascents[_fontKey(sepStyle)] ?? 0.9) * _size(sepStyle);
    final lineCenter = (ascent - 0.205 * _size(sepStyle)).clamp(0.4, sepHeight - 0.4).toDouble();
    return pw.Column(
      mainAxisSize: pw.MainAxisSize.min,
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(
          height: sepHeight,
          child: pw.Stack(children: [
            pw.Positioned(
              left: 0,
              top: lineCenter - 0.375,
              child: pw.Container(width: math.min(144, page.contentWidth), height: 0.75, color: PdfColors.black),
            ),
          ]),
        ),
        for (final n in numbers) ..._blocks(doc.footnotes[n]!, page.contentWidth),
      ],
    ).let((area) {
      if (reserved.isEmpty) return area;
      final hidden = _Hidden(pw.Column(
        mainAxisSize: pw.MainAxisSize.min,
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [for (final n in reserved) ..._blocks(doc.footnotes[n]!, page.contentWidth)],
      ));
      return numbers.isEmpty
          ? _Hidden(pw.Column(mainAxisSize: pw.MainAxisSize.min, children: [area, hidden]))
          : pw.Column(
              mainAxisSize: pw.MainAxisSize.min,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [hidden, area],
            );
    });
  }

  /// Halaman ini memuat (atau memesan ruang) catatan kaki.
  bool _hasFootnotes(int pageNumber) =>
      _footnotePage.values.contains(pageNumber) || _footnoteReserve.values.contains(pageNumber);

  /// Letak catatan kaki untuk susunan berikutnya. Catatan yang nomornya
  /// terdorong ke halaman berikut diuji satu per satu (terkecil dulu); bila
  /// hanya catatan terakhir halaman itu yang terdorong, berarti ia memang tidak
  /// muat bersama barisnya: ruangnya dipesan dan ia pindah bersama barisnya.
  Map<int, int> _nextFootnotePages() {
    final next = Map.of(_footnoteSeen);
    final pushed = <int, List<int>>{};
    for (final e in _footnoteSeen.entries) {
      final before = _footnotePage[e.key];
      if (before != null && e.value > before) (pushed[before] ??= []).add(e.key);
    }
    for (final MapEntry(key: page, value: list) in pushed.entries) {
      list.sort();
      final assigned = [for (final e in _footnotePage.entries) if (e.value == page) e.key];
      final last = assigned.reduce(math.max);
      if (list.length == 1 && list.first == last) {
        _footnoteReserve[last] = page;
      } else {
        next[list.first] = page;
      }
    }
    return next;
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
  pw.Widget _floatLayer(DocxPage page, List<DocxHeaderFooter?> parts, {required bool behind}) {
    _page = page;
    final items = [for (final p in parts) ...?p?.floats].where((f) => f.behind == behind);
    if (items.isEmpty) return pw.SizedBox();
    return pw.FullPage(
      ignoreMargins: true,
      child: pw.Stack(children: [
        for (final f in items) pw.Positioned(left: f.x, top: f.y, child: _shape(f.image, f.box, page.width)),
      ]),
    );
  }

  String _fieldText(DocxField f) {
    final v = f.total ? _pageCount : _pageNo;
    return v == null ? f.fallback : '$v';
  }

  /// Menandai widget isi pertama di halaman ini. Hasilnya tetap sama saat
  /// widget yang sama disusun ulang untuk digambar.
  bool _claimFirst(pw.Context context, Object widget) =>
      identical(_firstOnPage.putIfAbsent(context.page, () => widget), widget);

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
      w += (m.glyphInfoMap[g]?.advanceWidth ?? 0.5) * size + _tracking(s);
    }
    return w;
  }

  /// Jarak antarhuruf. Calibri Light (huruf judul bawaan Word) 1,3% lebih
  /// sempit dari Carlito secara merata (0,006 em per huruf, diukur dari
  /// huruf aslinya), jadi dirapatkan supaya baris judul patah sama.
  double _tracking(DocxRunStyle s) {
    final light = s.family.toLowerCase() == 'calibri light' && !(_fontKey(s)?.startsWith('emb:') ?? false);
    return s.spacing + (light ? -0.006 * _size(s) : 0);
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
      letterSpacing: _tracking(s) == 0 ? null : _tracking(s),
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
  /// [flow] untuk isi utama dokumen: di awal halaman baru tidak ada jarak
  /// antarparagraf, judul tetap bersama paragraf sesudahnya, dan
  /// tidak ada satu baris paragraf yang tertinggal sendirian.
  List<pw.Widget> _blocks(List<DocxBlock> blocks, double width, {bool inCell = false, bool flow = false}) {
    final out = <pw.Widget>[];
    var pendingAfter = 0.0;
    var afterBreak = false;
    List<pw.Widget>? frame;
    // Gambar/kotak bungkus persegi yang masih menjorok ke paragraf berikutnya.
    var obstacles = <_Obstacle>[];
    List<_Obstacle> moved(List<_Obstacle> list, double dy) =>
        [for (final o in list) if (o.bottom - dy > 0) _Obstacle(o.left, o.right, o.top - dy, o.bottom - dy)];
    void gap(double h, [double atTop = 0]) {
      if (h <= 0) return;
      out.add(flow ? _Gap(this, h, atTop) : pw.SizedBox(height: h));
    }

    for (final (index, b) in blocks.indexed) {
      switch (b) {
        case DocxSectionBreak():
          break;
        case DocxPageBreak():
          if (!inCell) out.add(pw.NewPage());
          pendingAfter = 0;
          afterBreak = true;
          obstacles = [];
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
          // Word juga menghapus spasi "sebelum" di awal halaman baru.
          const atTop = 0.0;
          final own = _ownObstacles(b, width);
          final here = [...moved(obstacles, g), ...own];
          final widgets = _paragraph(b, width, flow: flow, obstacles: here);
          obstacles = moved(here, _lastHeight);
          final keep = flow && (b.keepNext || b.keepLines) && _estimate(b, width) < _bodyHeight * 0.6;
          if (keep) {
            final need = b.keepNext ? _needAfter(blocks, index, width, 0) : 0.0;
            out.add(_Keep(this, widgets, g, atTop, need));
            if (need > 0) out.add(_Reclaim(need));
          } else {
            gap(g, atTop);
            out.addAll(widgets);
          }
          pendingAfter = b.spaceAfter;
          afterBreak = false;
        case DocxTable():
          gap(pendingAfter);
          obstacles = [];
          out.addAll(_table(b, width));
          pendingAfter = 0;
          afterBreak = false;
      }
    }
    gap(pendingAfter);
    if (!flow) return out;
    // Semua widget isi utama ikut ditandai agar "awal halaman" tepat.
    return [
      for (final w in out)
        w is _Gap || w is _Keep || w is _Reclaim || w is pw.NewPage || (w is _Indent && w.flow != null)
            ? w
            : _Track(this, w),
    ];
  }

  /// Tinggi (perkiraan) paragraf terakhir yang disusun [_paragraph].
  double _lastHeight = 0;

  /// Gambar/kotak bungkus persegi milik paragraf ini, dalam koordinat area
  /// teks (x dari tepi kiri area, y dari atas paragraf).
  List<_Obstacle> _ownObstacles(DocxParagraph p, double width) {
    final out = <_Obstacle>[];
    for (final a in p.inlines.whereType<DocxAnchor>()) {
      if (!a.wrap || a.vFrom != 'paragraph') continue;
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
      final y = a.y ?? 0;
      out.add(_Obstacle(x - a.distLeft, x + a.width + a.distRight, y - a.distTop, y + a.height + a.distBottom));
    }
    return out;
  }

  /// Menyusun baris paragraf yang bersebelahan dengan gambar/kotak bungkus
  /// persegi: tiap baris memakai ruang kosong terlebar di sampingnya, rata
  /// kiri-kanan dihitung sendiri. Sisa paragraf di bawahnya disusun biasa.
  /// Null bila paragraf tidak bersinggungan atau berisi tab.
  List<pw.Widget>? _wrapAround(DocxParagraph p, double inner, List<_Obstacle> obstacles) {
    if (p.inlines.any((i) => i is DocxImage || (i is DocxText && i.text.contains('\t')))) return null;
    final texts = p.inlines.whereType<DocxText>().toList();
    final style = texts.isEmpty ? p.baseStyle : texts.first.style;
    final step = _lineTarget(p, style);
    final estimate = _lastHeight;
    final relevant = [for (final o in obstacles) if (o.top < estimate && o.bottom > 0) o];
    if (relevant.isEmpty) return null;

    // Pecah menjadi kata (bisa berisi beberapa gaya) dan tanda ganti baris.
    final words = <List<DocxText>>[];
    final forced = <bool>[];
    var cur = <DocxText>[];
    final buf = StringBuffer();
    DocxRunStyle? bufStyle;
    void flushBuf() {
      if (buf.isNotEmpty) cur.add(DocxText(buf.toString(), bufStyle!));
      buf.clear();
    }

    void endWord({bool newline = false}) {
      flushBuf();
      if (cur.isNotEmpty || newline) {
        words.add(cur);
        forced.add(newline);
      }
      cur = [];
    }

    for (final i in p.inlines) {
      final (text, st) = switch (i) {
        DocxText() => (i.style.caps ? i.text.toUpperCase() : i.text, i.style),
        DocxField() => (_fieldText(i), i.style),
        DocxFootnoteRef() => ('${i.number}', i.style),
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

    double wordWidth(List<DocxText> w) => w.fold(0.0, (a, t) => a + _width(t.text, t.style));
    double spaceOf(List<DocxText> w) => _width(' ', w.isEmpty ? style : w.last.style);
    final lowest = relevant.map((o) => o.bottom).reduce(math.max);
    final firstIndent = p.listLabel == null && p.firstLine > 0 ? p.firstLine : 0.0;

    final lines = <pw.Widget>[];
    var top = 0.0;
    var i = 0;
    var lineNo = 0;
    while (i < words.length && lowest > top) {
      // Ruang kosong terlebar di baris ini.
      var free = [(lineNo == 0 ? firstIndent : 0.0, inner)];
      for (final o in relevant) {
        // Word: setiap baris yang bersinggungan sedikit pun ikut menyamping.
        if (o.bottom <= top || o.top >= top + step) continue;
        final l = o.left - p.indentLeft, r = o.right - p.indentLeft;
        free = [
          for (final (a, b) in free) ...[
            if (l > a) (a, math.min(b, l)),
            if (r < b) (math.max(a, r), b),
          ],
        ].where((f) => f.$2 > f.$1).toList();
      }
      final (x, end) = free.isEmpty ? (0.0, 0.0) : free.reduce((a, b) => (b.$2 - b.$1) > (a.$2 - a.$1) ? b : a);
      final avail = end - x;
      if (avail < 24) {
        lines.add(pw.SizedBox(height: step));
        top += step;
        continue;
      }
      final line = <List<DocxText>>[];
      var w = 0.0;
      while (i < words.length) {
        final ww = wordWidth(words[i]);
        final sp = line.isEmpty ? 0.0 : spaceOf(line.last);
        // Rata kiri-kanan: spasi boleh dirapatkan seperti di Word.
        final allowance = p.align == DocxAlign.justify ? math.min(0.25 * sp * line.length, 0.4 * ww) : 0.0;
        if (line.isNotEmpty && w + sp + ww > avail + 0.01 + allowance) break;
        line.add(words[i]);
        w += sp + ww;
        i++;
        if (forced[i - 1]) break;
      }
      final last = i >= words.length || forced[i - 1];
      lines.add(_wrapLine(p, line, x, avail, w, inner, step, justify: p.align == DocxAlign.justify && (!last || w > avail)));
      top += step;
      lineNo++;
    }
    // Sisa paragraf dengan lebar penuh.
    if (i < words.length) {
      final rest = <DocxInline>[];
      for (var k = i; k < words.length; k++) {
        rest.addAll(words[k]);
        if (k + 1 < words.length) rest.add(DocxText(forced[k] ? '\n' : ' ', words[k].isEmpty ? style : words[k].last.style));
      }
      lines.add(_rich(p, rest, inner));
      _lastHeight = top + (estimate - top).clamp(step, 100000);
    } else {
      _lastHeight = top;
    }
    return lines;
  }

  pw.Widget _wrapLine(DocxParagraph p, List<List<DocxText>> words, double x, double avail, double natural,
      double inner, double step,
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
        spans.add(pw.TextSpan(text: t.text, style: _style(t.style, 0).copyWith(wordSpacing: factor)));
      }
    }
    final width = justify ? avail : natural;
    final left = switch (p.align) {
      DocxAlign.center => x + (avail - natural) / 2,
      DocxAlign.right => x + avail - natural,
      _ => x,
    };
    return pw.SizedBox(
      width: inner,
      height: step,
      child: pw.Stack(children: [
        pw.Positioned(
          left: left,
          top: 0,
          child: pw.SizedBox(width: width + 1, child: pw.RichText(softWrap: false, text: pw.TextSpan(children: spans))),
        ),
      ]),
    );
  }

  double get _bodyHeight => _page.height - _page.marginTop - _page.marginBottom;

  /// Perkiraan jumlah baris paragraf.
  int _estimateLines(DocxParagraph p, double width) {
    final inner = (width - p.indentLeft - p.indentRight).clamp(20.0, width).toDouble();
    var lines = 1;
    var w = p.firstLine > 0 ? p.firstLine : 0.0;
    for (final i in p.inlines) {
      if (i is DocxText) {
        final parts = i.text.split('\n');
        for (var k = 0; k < parts.length; k++) {
          if (k > 0) {
            lines += (w / inner).ceil().clamp(1, 1000);
            w = 0;
          }
          w += _width(parts[k].replaceAll('\t', '    '), i.style);
        }
      } else if (i is DocxImage) {
        return 1;
      }
    }
    return lines - 1 + (w / inner).ceil().clamp(1, 1000);
  }

  /// Perkiraan tinggi paragraf.
  double _estimate(DocxParagraph p, double width) =>
      _estimateLines(p, width) * _lineTarget(p, p.baseStyle) +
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
      case DocxPageBreak() || DocxSectionBreak():
        return 0;
    }
  }

  List<pw.Widget> _paragraph(DocxParagraph p, double width, {bool flow = false, List<_Obstacle> obstacles = const []}) {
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
    } else if (p.inlines.isEmpty || (p.isEmpty && images.isEmpty && lineBoxes.isEmpty)) {
      body = pw.SizedBox(height: _lineTarget(p, p.baseStyle));
    } else if (onlyImages) {
      body = pw.Wrap(
        alignment: switch (p.align) {
          DocxAlign.center => pw.WrapAlignment.center,
          DocxAlign.right => pw.WrapAlignment.end,
          _ => pw.WrapAlignment.start,
        },
        spacing: 4,
        children: [
          for (final i in p.inlines)
            if (i is DocxImage)
              _imageWidget(i, inner)
            else if (i is DocxAnchor && i.vFrom == 'line')
              _shape(i.image, i.box, inner),
        ],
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
    final uniform = flow &&
        p.widowControl &&
        body is pw.RichText &&
        texts.isNotEmpty &&
        p.inlines.every((i) => i is DocxText || i is DocxField || i is DocxFootnoteRef || i is DocxAnchor) &&
        texts.every((t) => t.style.size == texts.first.style.size && t.style.vertical == 0);
    final style = uniform ? texts.first.style : p.baseStyle;
    final anchors = [
      for (final a in p.inlines.whereType<DocxAnchor>())
        if (a.vFrom != 'line') (a, _shape(a.image, a.box, width)),
    ];
    final indent = _Indent(
      page: _page,
      anchors: anchors,
      left: left,
      right: right,
      label: labelWidget,
      labelOffset: p.hanging,
      firstLine: firstIndent,
      flow: flow && p.shadingColor == null ? this : null,
      widow: uniform,
      step: _lineTarget(p, style),
      extra: _extraLine(p, style),
      after: trailing + p.spaceAfter,
      child: body is pw.SpanningWidget ? body : _Wrap(body),
    );
    if (wrapped != null) {
      // Baris di samping gambar/kotak disusun satu per satu; sisa paragraf
      // (bila ada) memakai lebar penuh.
      // Gambar di belakang teks digambar bersama baris pertama, yang di depan
      // bersama baris terakhir supaya menutupi semua baris.
      var shift = 0.0;
      for (final (k, line) in wrapped.indexed) {
        final last = k == wrapped.length - 1;
        out.add(_Indent(
          page: _page,
          anchors: k == 0 || last ? anchors : const [],
          anchorShift: shift,
          anchorLayer: k == 0 && last ? null : (k == 0 ? true : false),
          left: left,
          right: right,
          label: k == 0 ? labelWidget : null,
          labelOffset: p.hanging,
          flow: flow ? this : null,
          child: line is pw.SpanningWidget ? line : _Wrap(line),
        ));
        if (line is pw.SizedBox) shift += line.height ?? 0;
      }
    } else {
      out.add(p.shadingColor == null ? indent : pw.Container(color: _color(p.shadingColor!), child: indent));
    }
    if (trailing > 0) out.add(flow ? _Gap(this, trailing, 0) : pw.SizedBox(height: trailing));
    if (p.borderBottom case final b?) {
      out
        ..add(pw.SizedBox(height: b.space))
        ..add(border(b));
    }
    _lastHeight = height;
    return out;
  }

  /// Gambar atau kotak teks berukuran tetap.
  pw.Widget _shape(DocxImage? image, DocxTextBox? box, double maxWidth) {
    if (box == null) {
      return pw.Image(pw.MemoryImage(image!.bytes), width: image.width, height: image.height, fit: pw.BoxFit.fill);
    }
    final innerW = (box.width - box.insetLeft - box.insetRight).clamp(10.0, 2000.0).toDouble();
    return pw.Container(
      width: box.width,
      height: box.height,
      decoration: pw.BoxDecoration(
        color: box.fill == null ? null : _color(box.fill!),
        border: box.line > 0 ? pw.Border.all(width: box.line, color: _color(box.lineColor)) : null,
      ),
      padding: pw.EdgeInsets.fromLTRB(box.insetLeft, box.insetTop, box.insetRight, box.insetBottom),
      alignment: pw.Alignment.topLeft,
      child: pw.Column(
        mainAxisSize: pw.MainAxisSize.min,
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: _blocks(box.blocks, innerW, inCell: true),
      ),
    );
  }

  pw.Widget _imageWidget(DocxImage i, double maxWidth) {
    final maxHeight = _page.height - _page.marginTop - _page.marginBottom - 40;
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
        case DocxField():
          spans.add(pw.TextSpan(text: _fieldText(i), style: _style(i.style, _extraLine(p, i.style))));
        case DocxFootnoteRef():
          // Nomor catatan kaki; halamannya dicatat saat digambar.
          spans.add(pw.TextSpan(
            text: '${i.number}',
            style: _style(i.style, _extraLine(p, i.style)),
            baseline: i.style.vertical == 1 ? i.style.size * 0.33 : (i.style.vertical == -1 ? -i.style.size * 0.12 : 0),
            annotation: _FootnoteMark(this, i.number),
          ));
        case DocxAnchor() || DocxInlineBreak():
          break;
      }
    }
    if (spans.every((s) => s is pw.WidgetSpan && firstLine > 0) || spans.isEmpty) spans.add(pw.TextSpan(text: ' ', style: _style(p.baseStyle, 0)));
    return pw.RichText(
      text: pw.TextSpan(children: spans, style: _style(p.baseStyle, _extraLine(p, p.baseStyle))),
      textAlign: _align(p.align),
      // Paragraf panjang boleh bersambung ke halaman berikutnya.
      overflow: pw.TextOverflow.span,
    );
  }

  pw.Widget _tabLine(DocxParagraph p, List<DocxInline> line, double width, double firstLine) {
    // Kumpulkan segmen di antara tab.
    final segments = <List<DocxText>>[[]];
    for (final inline in line) {
      final i = switch (inline) {
        DocxField() => DocxText(_fieldText(inline), inline.style),
        DocxFootnoteRef() => DocxText('${inline.number}', inline.style),
        _ => inline,
      };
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
          // Garis tabel menambah tinggi baris setebal garisnya, seperti di Word.
          padding: pw.EdgeInsets.symmetric(horizontal: 5.4, vertical: t.borders ? 0.5 : 0),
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

/// Memakan tempat seperti [child] tanpa menggambarnya.
class _Hidden extends pw.StatelessWidget {
  final pw.Widget child;
  _Hidden(this.child);

  @override
  pw.Widget build(pw.Context context) => _HiddenBox(child);
}

class _HiddenBox extends pw.Widget {
  final pw.Widget child;
  _HiddenBox(this.child);

  @override
  void layout(pw.Context context, pw.BoxConstraints constraints, {bool parentUsesSize = false}) {
    child.layout(context, constraints, parentUsesSize: true);
    box = PdfRect(0, 0, child.box!.width, child.box!.height);
  }
}

extension<T> on T {
  R let<R>(R Function(T) f) => f(this);
}

/// Mencatat halaman tempat nomor catatan kaki digambar.
class _FootnoteMark extends pw.PaintObserver {
  final DocxPdfRenderer renderer;
  final int number;
  _FootnoteMark(this.renderer, this.number);

  @override
  void observe(pw.Context context, PdfRect box) {
    renderer._footnoteSeen.putIfAbsent(number, () => context.pageNumber);
  }
}

/// Area yang tidak boleh diisi teks: x dari tepi kiri area teks, y dari
/// atas paragraf.
class _Obstacle {
  final double left, right, top, bottom;
  const _Obstacle(this.left, this.right, this.top, this.bottom);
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

/// Jarak antarparagraf di isi utama. Di awal halaman baru tingginya
/// menjadi [atTop] (0), seperti di Word.
class _Gap extends pw.Widget {
  final DocxPdfRenderer r;
  final double height, atTop;
  _Gap(this.r, this.height, this.atTop);

  @override
  void layout(pw.Context context, pw.BoxConstraints constraints, {bool parentUsesSize = false}) {
    final first = r._claimFirst(context, this) && context.pageNumber > 1;
    box = PdfRect(0, 0, 0, first ? atTop : height);
  }
}

/// Membungkus widget lain di isi utama supaya ikut ditandai "awal halaman".
class _Track extends pw.Widget {
  final DocxPdfRenderer r;
  final pw.Widget child;
  _Track(this.r, this.child);

  @override
  void layout(pw.Context context, pw.BoxConstraints constraints, {bool parentUsesSize = false}) {
    r._claimFirst(context, this);
    child.layout(context, constraints, parentUsesSize: parentUsesSize);
    final b = child.box!;
    child.box = PdfRect(0, 0, b.width, b.height);
    box = PdfRect(0, 0, b.width, b.height);
  }

  @override
  void paint(pw.Context context) {
    super.paint(context);
    _paintAt(context, box!, child, 0, 0);
  }
}

/// Paragraf yang harus satu halaman dengan paragraf berikutnya (judul) atau
/// yang semua barisnya harus bersama. Tingginya dilaporkan termasuk [need]
/// (ruang untuk awal paragraf berikutnya), jadi bila tidak cukup, seluruhnya
/// pindah ke halaman baru. [_Reclaim] sesudahnya mengembalikan ruang itu.
class _Keep extends pw.Widget {
  final DocxPdfRenderer r;
  final pw.Widget child;
  final double gap, atTop, need;
  double _lead = 0;
  _Keep(this.r, List<pw.Widget> children, this.gap, this.atTop, this.need)
      : child = pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: children);

  @override
  void layout(pw.Context context, pw.BoxConstraints constraints, {bool parentUsesSize = false}) {
    final first = r._claimFirst(context, this) && context.pageNumber > 1;
    _lead = first ? atTop : gap;
    child.layout(context, pw.BoxConstraints(maxWidth: constraints.maxWidth), parentUsesSize: true);
    final b = child.box!;
    child.box = PdfRect(0, 0, b.width, b.height);
    box = PdfRect(0, 0, constraints.maxWidth, _lead + b.height + need);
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
class _Indent extends pw.Widget with pw.SpanningWidget implements pw.TrailingSpace {
  final double left, right, labelOffset, firstLine;
  final pw.Widget? label;
  final pw.SpanningWidget child;
  /// Renderer bila paragraf ini bagian isi utama.
  final DocxPdfRenderer? flow;
  /// Kontrol baris yatim, dengan tinggi tiap baris [step] dan jarak antar
  /// baris [extra] (tidak ada setelah baris terakhir).
  final bool widow;
  final double step, extra;
  /// Gambar mengambang milik paragraf ini dan ukuran kertasnya.
  final List<(DocxAnchor, pw.Widget)> anchors;
  final DocxPage page;
  /// Untuk baris paragraf yang disusun satu per satu: jarak baris ini dari
  /// atas paragraf, dan lapisan yang digambar (true belakang, false depan).
  final double anchorShift;
  final bool? anchorLayer;
  /// Spasi di bawah paragraf; di halaman bercatatan kaki Word ikut
  /// menghitungnya saat menentukan paragraf muat atau tidak.
  final double after;
  bool _labelPainted = false;
  bool _anchorsPainted = false;
  bool _empty = false;

  _Indent({
    this.anchors = const [],
    this.page = const DocxPage(),
    this.anchorShift = 0,
    this.anchorLayer,
    this.after = 0,
    required this.left,
    required this.right,
    required this.child,
    this.label,
    this.labelOffset = 0,
    this.firstLine = 0,
    this.flow,
    this.widow = false,
    this.step = 0,
    this.extra = 0,
  });

  @override
  void layout(pw.Context context, pw.BoxConstraints constraints, {bool parentUsesSize = false}) {
    flow?._claimFirst(context, this);
    final maxW = constraints.maxWidth.isFinite ? constraints.maxWidth : 500.0;
    final innerW = (maxW - left - right).clamp(10.0, maxW).toDouble();
    pw.BoxConstraints inner(double h) => pw.BoxConstraints(minWidth: innerW, maxWidth: innerW, maxHeight: h);
    var maxH = constraints.maxHeight;
    child.layout(context, inner(maxH), parentUsesSize: parentUsesSize);
    final c = child;
    if (constraints.hasBoundedHeight && trailingSpace(context) > 0 && c is pw.RichText) {
      // Akhir paragraf beserta spasinya harus muat di atas catatan kaki.
      final fit = (c.saveContext() as pw.RichTextContext).endOffset;
      c.layout(context, inner(double.infinity), parentUsesSize: parentUsesSize);
      final all = (c.saveContext() as pw.RichTextContext).endOffset;
      if (fit >= all - 0.01 && all + (c.saveContext() as pw.RichTextContext).startOffset + after > maxH + 0.01) {
        maxH = math.max(0.01, maxH - after);
      }
      c.layout(context, inner(maxH), parentUsesSize: parentUsesSize);
    }
    _empty = false;
    final rt = child;
    if (widow && step > 0 && constraints.hasBoundedHeight && rt is pw.RichText) {
      // Bagian paragraf yang terpotong di bawah halaman. Semua ukuran
      // dihitung dari awal paragraf.
      final fit = (rt.saveContext() as pw.RichTextContext).endOffset;
      final consumed = -(rt.saveContext() as pw.RichTextContext).startOffset;
      rt.layout(context, inner(double.infinity), parentUsesSize: parentUsesSize);
      final all = (rt.saveContext() as pw.RichTextContext).endOffset;
      final total = ((all + extra) / step).round();
      final done = (consumed / step).round();
      final upTo = (fit / step).round();
      final firstPart = done == 0;
      var keep = upTo;
      if (upTo < total) {
        if (firstPart && upTo - done == 1) {
          keep = done; // satu baris pertama sendirian: pindah semua
        } else if (total - upTo == 1) {
          keep = upTo - 1; // satu baris terakhir sendirian: bawa satu baris
          if (firstPart && keep - done < 2) keep = done;
        }
      }
      final limit = keep <= done ? 0.01 : keep * step - extra - consumed + 0.5;
      rt.layout(context, inner(keep == upTo ? maxH : limit), parentUsesSize: parentUsesSize);
      _empty = keep <= done;
    }
    final cb = child.box!;
    child.box = PdfRect(left, 0, cb.width, cb.height);
    label?.layout(context, pw.BoxConstraints(maxWidth: labelOffset > 0 ? labelOffset + left : maxW));
    for (final (a, img) in anchors) {
      img.layout(context, pw.BoxConstraints.tightFor(width: a.width, height: a.height));
    }
    box = PdfRect(0, 0, constraints.hasBoundedWidth ? maxW : cb.width + left + right, cb.height);
  }

  @override
  void paint(pw.Context context) {
    super.paint(context);
    if (_empty) return;
    final mat = Matrix4.identity()..translateByDouble(box!.left, box!.bottom, 0, 1);
    context.canvas
      ..saveContext()
      ..setTransform(mat);
    final paintAnchors = anchors.isNotEmpty && !_anchorsPainted;
    _anchorsPainted = true;
    if (paintAnchors && anchorLayer != false) _paintAnchors(context, behind: true);
    child.paint(context);
    if (paintAnchors && anchorLayer != true) _paintAnchors(context, behind: false);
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

  /// Menggambar tanda tangan/stempel di posisinya. Koordinat setempat
  /// diubah dari posisi mutlak kertas memakai transformasi kanvas.
  void _paintAnchors(pw.Context context, {required bool behind}) {
    final m = context.canvas.getTransform();
    final ox = m.storage[12], oy = m.storage[13];
    final w = box!.width, h = box!.height;
    // Tepi atas paragraf diukur dari atas kertas.
    final paraTop = page.height - (oy + h) - anchorShift;
    for (final (a, img) in anchors) {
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
      final (vs, vz) = switch (a.vFrom) {
        'page' => (0.0, page.height),
        'margin' => (page.marginTop, page.height - page.marginTop - page.marginBottom),
        'topMargin' => (0.0, page.marginTop),
        'bottomMargin' => (page.height - page.marginBottom, page.marginBottom),
        _ => (paraTop, 0.0), // paragraf/baris
      };
      final top = vs +
          (a.y ??
              switch (a.vAlign) {
                'center' => (vz - ih) / 2,
                'bottom' || 'outside' => vz - ih,
                _ => 0.0,
              });
      img.box = PdfRect(x - ox, page.height - top - ih - oy, iw, ih);
      img.paint(context);
    }
  }

  @override
  bool get canSpan => child.canSpan;

  @override
  bool get hasMoreWidgets => child.hasMoreWidgets;

  @override
  double trailingSpace(pw.Context context) =>
      after > 0 && flow != null && flow!._hasFootnotes(context.pageNumber) ? after : 0;

  @override
  pw.WidgetContext saveContext() => child.saveContext();

  @override
  void restoreContext(pw.WidgetContext context) => child.restoreContext(context);
}
