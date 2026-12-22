import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:image/image.dart' as img;
import 'package:xml/xml.dart';
import 'docx_model.dart';

/// Berkas bukan .docx yang bisa dibaca. [legacyDoc] true untuk .doc lama
/// atau .docx yang dikunci password (keduanya berformat OLE).
class DocxFormatException implements Exception {
  final bool legacyDoc;
  const DocxFormatException({this.legacyDoc = false});
}

/// Membaca .docx (ZIP berisi XML) menjadi [DocxDocument]. Murni Dart,
/// aman dijalankan di isolate.
class DocxParser {
  final Archive _zip;
  Map<String, String> _rels = {};
  /// Catatan kaki: id di footnotes.xml ke nomor urut tampilannya.
  final Map<String, int> _footnoteIds = {};
  /// Nomor catatan kaki yang isinya sedang dibaca (untuk w:footnoteRef).
  int? _footnoteNumber;
  DocxParagraph? _footnoteSeparator;
  /// Penampung gambar mengambang saat membaca header/footer.
  List<DocxFloat>? _floats;
  DocxPage _pageInfo = const DocxPage();
  /// sectPr milik tiap penanda akhir bagian.
  final Map<DocxSectionBreak, XmlElement> _sectMarks = {};
  bool _inHeader = true;
  // Status field (PAGE, NUMPAGES) di paragraf yang sedang dibaca.
  int _fldDepth = 0;
  int _fldState = 0; // 0 tidak ada, 1 kode, 2 hasil biasa, 3 hasil dilewati
  final StringBuffer _fldInstr = StringBuffer();
  final StringBuffer _fldResult = StringBuffer();
  DocxRunStyle? _fldStyle;
  final Map<String, _Style> _styles = {};
  _RunProps _defRun = _RunProps();
  _ParaProps _defPara = _ParaProps();
  String? _defParaStyle;
  String? _defTableStyle;
  final Map<String, String> _themeFonts = {};
  final Map<String, Map<int, _Level>> _abstract = {};
  final Map<String, String> _numToAbstract = {};
  final Map<String, Map<int, int>> _startOverride = {};
  final Map<String, List<int>> _counters = {};
  double _defaultTab = 36;

  DocxParser._(this._zip);

  static DocxDocument parse(Uint8List bytes) {
    if (bytes.length >= 4 && bytes[0] == 0xD0 && bytes[1] == 0xCF && bytes[2] == 0x11 && bytes[3] == 0xE0) {
      throw const DocxFormatException(legacyDoc: true);
    }
    final Archive zip;
    try {
      zip = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw const DocxFormatException();
    }
    final p = DocxParser._(zip);
    final doc = p._xml('word/document.xml');
    if (doc == null) throw const DocxFormatException();
    return p._parse(doc);
  }

  // ---------- Bantuan XML ----------

  XmlElement? _xml(String path) {
    final f = _zip.findFile(path);
    if (f == null) return null;
    try {
      return XmlDocument.parse(utf8.decode(f.content, allowMalformed: true)).rootElement;
    } catch (_) {
      return null;
    }
  }

  static Iterable<XmlElement> _kids(XmlElement? e, String local) =>
      e == null ? const [] : e.childElements.where((c) => c.name.local == local);
  static XmlElement? _child(XmlElement? e, String local) => _kids(e, local).firstOrNull;
  static String? _attr(XmlElement? e, String local) {
    if (e == null) return null;
    for (final a in e.attributes) {
      if (a.name.local == local) return a.value;
    }
    return null;
  }

  static double? _num(XmlElement? e, String local) => double.tryParse(_attr(e, local) ?? '');
  static bool _on(XmlElement? e) {
    if (e == null) return false;
    final v = _attr(e, 'val');
    return v == null || !(v == '0' || v == 'false' || v == 'off' || v == 'none');
  }

  static int? _color(String? hex) {
    if (hex == null || hex.length != 6 || hex == 'auto') return null;
    final v = int.tryParse(hex, radix: 16);
    return v == null ? null : 0xFF000000 | v;
  }

  // ---------- Persiapan ----------

  DocxDocument _parse(XmlElement doc) {
    final rels = _xml('word/_rels/document.xml.rels');
    for (final r in _kids(rels, 'Relationship')) {
      final id = _attr(r, 'Id'), target = _attr(r, 'Target');
      if (id != null && target != null) _rels[id] = target;
    }
    _loadTheme();
    _loadStyles();
    _loadNumbering();
    final settings = _xml('word/settings.xml');
    final tab = _num(_child(settings, 'defaultTabStop'), 'val');
    if (tab != null && tab > 0) _defaultTab = tab / 20;

    final body = _child(doc, 'body');
    final blocks = _blocks(body, null);
    // Pisah per bagian: sectPr di paragraf menutup bagian sebelumnya,
    // sectPr di akhir body menutup bagian terakhir.
    final groups = <(List<DocxBlock>, XmlElement?)>[];
    var current = <DocxBlock>[];
    for (final b in blocks) {
      if (b is DocxSectionBreak) {
        groups.add((current, _sectMarks[b]));
        current = [];
      } else {
        current.add(b);
      }
    }
    groups.add((current, _kids(body, 'sectPr').lastOrNull));

    final sections = <DocxSection>[];
    var headers = <String, DocxHeaderFooter>{}, footers = <String, DocxHeaderFooter>{};
    for (final (part, sect) in groups) {
      final page = _page(sect);
      _pageInfo = page;
      // Header yang tidak ditulis diwarisi dari bagian sebelumnya.
      headers = Map.of(headers);
      footers = Map.of(footers);
      for (final ref in sect?.childElements ?? const <XmlElement>[]) {
        final isHeader = ref.name.local == 'headerReference';
        if (!isHeader && ref.name.local != 'footerReference') continue;
        final target = _rels[_attr(ref, 'id') ?? ''];
        if (target == null) continue;
        final hf = _headerFooter(_resolve(target), isHeader);
        if (hf != null) (isHeader ? headers : footers)[_attr(ref, 'type') ?? 'default'] = hf;
      }
      final last = sections.lastOrNull;
      final continuous = _attr(_child(sect, 'type'), 'val') == 'continuous';
      if (last != null &&
          continuous &&
          (last.page.width - page.width).abs() < 1 &&
          (last.page.height - page.height).abs() < 1) {
        // Bagian bersambung di kertas yang sama: tidak pindah halaman.
        sections[sections.length - 1] = DocxSection(
          page: last.page,
          blocks: [...last.blocks, ...part],
          headers: last.headers,
          footers: last.footers,
          titlePage: last.titlePage,
          pageStart: last.pageStart,
        );
        continue;
      }
      sections.add(DocxSection(
        page: page,
        blocks: part,
        headers: headers,
        footers: footers,
        titlePage: _on(_child(sect, 'titlePg')),
        pageStart: int.tryParse(_attr(_child(sect, 'pgNumType'), 'start') ?? ''),
      ));
    }
    return DocxDocument(
      sections: sections,
      evenAndOdd: _on(_child(settings, 'evenAndOddHeaders')),
      defaultTab: _defaultTab,
      embeddedFonts: _embeddedFonts(),
      footnotes: _footnotes(),
      footnoteSeparator: _footnoteSeparator,
    );
  }

  /// Isi catatan kaki yang dirujuk di teks, menurut nomornya.
  Map<int, List<DocxBlock>> _footnotes() {
    if (_footnoteIds.isEmpty) return const {};
    const path = 'word/footnotes.xml';
    final root = _xml(path);
    if (root == null) return const {};
    final saved = _rels;
    _rels = {};
    for (final r in _kids(_xml('word/_rels/footnotes.xml.rels'), 'Relationship')) {
      final id = _attr(r, 'Id'), target = _attr(r, 'Target');
      if (id != null && target != null) _rels[id] = target;
    }
    final out = <int, List<DocxBlock>>{};
    try {
      for (final f in _kids(root, 'footnote')) {
        if (_attr(f, 'type') == 'separator') {
          _footnoteSeparator = _blocks(f, null).whereType<DocxParagraph>().firstOrNull;
          continue;
        }
        final number = _footnoteIds[_attr(f, 'id') ?? ''];
        if (number == null) continue;
        _footnoteNumber = number;
        out[number] = _blocks(f, null);
      }
    } finally {
      _footnoteNumber = null;
      _rels = saved;
    }
    return out;
  }

  /// Membaca header/footer dengan rels miliknya sendiri.
  DocxHeaderFooter? _headerFooter(String path, bool isHeader) {
    final root = _xml(path);
    if (root == null) return null;
    final saved = _rels;
    final slash = path.lastIndexOf('/');
    final relsPath = '${path.substring(0, slash + 1)}_rels/${path.substring(slash + 1)}.rels';
    _rels = {};
    for (final r in _kids(_xml(relsPath), 'Relationship')) {
      final id = _attr(r, 'Id'), target = _attr(r, 'Target');
      if (id != null && target != null) _rels[id] = target;
    }
    _floats = [];
    _inHeader = isHeader;
    try {
      return DocxHeaderFooter(_blocks(root, null), _floats!);
    } finally {
      _floats = null;
      _rels = saved;
    }
  }

  /// Posisi gambar mengambang (wp:anchor) dari pojok kiri atas kertas.
  DocxFloat _float(XmlElement anchor, DocxImage? image, [DocxTextBox? box]) {
    final iw = box?.width ?? image!.width, ih = box?.height ?? image!.height;
    final pg = _pageInfo;
    double place(String local, bool horiz) {
      final pos = _child(anchor, local);
      final from = _attr(pos, 'relativeFrom') ?? (horiz ? 'column' : 'paragraph');
      final (start, size) = horiz
          ? switch (from) {
              'page' => (0.0, pg.width),
              'leftMargin' || 'insideMargin' => (0.0, pg.marginLeft),
              'rightMargin' || 'outsideMargin' => (pg.width - pg.marginRight, pg.marginRight),
              _ => (pg.marginLeft, pg.contentWidth),
            }
          : switch (from) {
              'page' => (0.0, pg.height),
              'margin' => (pg.marginTop, pg.height - pg.marginTop - pg.marginBottom),
              'topMargin' => (0.0, pg.marginTop),
              'bottomMargin' => (pg.height - pg.marginBottom, pg.marginBottom),
              // Relatif ke paragraf: perkiraan awal area header/footer.
              _ => _inHeader ? (pg.header, 0.0) : (pg.height - pg.footer - ih, 0.0),
            };
      final extent = horiz ? iw : ih;
      final off = double.tryParse(_child(pos, 'posOffset')?.innerText.trim() ?? '');
      if (off != null) return start + off / 12700;
      return switch (_child(pos, 'align')?.innerText.trim()) {
        'center' => start + (size - extent) / 2,
        'right' || 'bottom' || 'outside' => start + size - extent,
        _ => start,
      };
    }

    return DocxFloat(image, place('positionH', true), place('positionV', false),
        behind: _attr(anchor, 'behindDoc') == '1', box: box);
  }

  DocxAnchor _anchor(XmlElement anchor, DocxImage? image, [DocxTextBox? box]) {
    final ph = _child(anchor, 'positionH'), pv = _child(anchor, 'positionV');
    double? off(XmlElement? p) {
      final v = double.tryParse(_child(p, 'posOffset')?.innerText.trim() ?? '');
      return v == null ? null : v / 12700;
    }

    return DocxAnchor(
      image,
      hFrom: _attr(ph, 'relativeFrom') ?? 'column',
      vFrom: _attr(pv, 'relativeFrom') ?? 'paragraph',
      x: off(ph),
      y: off(pv),
      hAlign: _child(ph, 'align')?.innerText.trim(),
      vAlign: _child(pv, 'align')?.innerText.trim(),
      behind: _attr(anchor, 'behindDoc') == '1',
      box: box,
      wrap: _child(anchor, 'wrapNone') == null,
      distLeft: (_num(anchor, 'distL') ?? 0) / 12700,
      distRight: (_num(anchor, 'distR') ?? 0) / 12700,
      distTop: (_num(anchor, 'distT') ?? 0) / 12700,
      distBottom: (_num(anchor, 'distB') ?? 0) / 12700,
    );
  }

  /// Huruf tertanam (Simpan huruf dalam berkas di Word). Berkas .odttf
  /// disamarkan dengan XOR 32 byte pertama memakai fontKey.
  Map<String, Uint8List> _embeddedFonts() {
    final table = _xml('word/fontTable.xml');
    if (table == null) return const {};
    final rels = <String, String>{};
    for (final r in _kids(_xml('word/_rels/fontTable.xml.rels'), 'Relationship')) {
      final id = _attr(r, 'Id'), target = _attr(r, 'Target');
      if (id != null && target != null) rels[id] = target;
    }
    const kinds = {'embedRegular': 'r', 'embedBold': 'b', 'embedItalic': 'i', 'embedBoldItalic': 'bi'};
    final out = <String, Uint8List>{};
    for (final f in _kids(table, 'font')) {
      final name = _attr(f, 'name');
      if (name == null) continue;
      for (final e in f.childElements) {
        final kind = kinds[e.name.local];
        final target = rels[_attr(e, 'id') ?? ''];
        if (kind == null || target == null) continue;
        final file = _zip.findFile(_resolve(target));
        if (file == null) continue;
        final data = Uint8List.fromList(file.content);
        final key = (_attr(e, 'fontKey') ?? '').replaceAll(RegExp(r'[{}\-]'), '');
        if (key.length == 32 && data.length > 32) {
          final k = [for (var i = 0; i < 16; i++) int.parse(key.substring(i * 2, i * 2 + 2), radix: 16)];
          for (var i = 0; i < 32; i++) {
            data[i] ^= k[15 - i % 16];
          }
        }
        out['${name.toLowerCase()}-$kind'] = data;
      }
    }
    return out;
  }

  void _loadTheme() {
    final themeTarget = _rels.values.where((t) => t.contains('theme')).firstOrNull;
    final theme = _xml(themeTarget == null ? 'word/theme/theme1.xml' : _resolve(themeTarget));
    if (theme == null) return;
    for (final e in theme.descendantElements) {
      if (e.name.local == 'majorFont' || e.name.local == 'minorFont') {
        final latin = _attr(_child(e, 'latin'), 'typeface');
        if (latin != null) _themeFonts[e.name.local == 'majorFont' ? 'major' : 'minor'] = latin;
      }
    }
  }

  void _loadStyles() {
    final styles = _xml('word/styles.xml');
    if (styles == null) return;
    final defaults = _child(styles, 'docDefaults');
    _defRun = _RunProps()..apply(_child(_child(defaults, 'rPrDefault'), 'rPr'), _themeFonts);
    _defPara = _ParaProps()..apply(_child(_child(defaults, 'pPrDefault'), 'pPr'));
    for (final s in _kids(styles, 'style')) {
      final id = _attr(s, 'styleId');
      if (id == null) continue;
      final type = _attr(s, 'type');
      _styles[id] = _Style(
        basedOn: _attr(_child(s, 'basedOn'), 'val'),
        pPr: _child(s, 'pPr'),
        rPr: _child(s, 'rPr'),
        tblPr: _child(s, 'tblPr'),
      );
      if (_attr(s, 'default') == '1') {
        if (type == 'paragraph') _defParaStyle = id;
        if (type == 'table') _defTableStyle = id;
      }
    }
  }

  List<_Style> _chain(String? id) {
    final out = <_Style>[];
    final seen = <String>{};
    while (id != null && seen.add(id)) {
      final s = _styles[id];
      if (s == null) break;
      out.insert(0, s);
      id = s.basedOn;
    }
    return out;
  }

  void _loadNumbering() {
    final n = _xml('word/numbering.xml');
    if (n == null) return;
    for (final a in _kids(n, 'abstractNum')) {
      final id = _attr(a, 'abstractNumId');
      if (id == null) continue;
      final levels = <int, _Level>{};
      for (final l in _kids(a, 'lvl')) {
        final ilvl = int.tryParse(_attr(l, 'ilvl') ?? '') ?? 0;
        final ind = _child(_child(l, 'pPr'), 'ind');
        levels[ilvl] = _Level(
          format: _attr(_child(l, 'numFmt'), 'val') ?? 'decimal',
          text: _attr(_child(l, 'lvlText'), 'val') ?? '',
          start: int.tryParse(_attr(_child(l, 'start'), 'val') ?? '') ?? 1,
          left: ((_num(ind, 'left') ?? _num(ind, 'start') ?? (720.0 * (ilvl + 1))) / 20),
          hanging: ((_num(ind, 'hanging') ?? 360) / 20),
          symbolFont: (_attr(_child(_child(l, 'rPr'), 'rFonts'), 'ascii') ?? '').toLowerCase(),
        );
      }
      _abstract[id] = levels;
    }
    for (final num in _kids(n, 'num')) {
      final id = _attr(num, 'numId');
      final abs = _attr(_child(num, 'abstractNumId'), 'val');
      if (id == null || abs == null) continue;
      _numToAbstract[id] = abs;
      for (final o in _kids(num, 'lvlOverride')) {
        final start = int.tryParse(_attr(_child(o, 'startOverride'), 'val') ?? '');
        if (start != null) (_startOverride[id] ??= {})[int.tryParse(_attr(o, 'ilvl') ?? '') ?? 0] = start;
      }
    }
  }

  String _resolve(String target) {
    if (target.startsWith('/')) return target.substring(1);
    var parts = ['word', ...target.split('/')];
    final out = <String>[];
    for (final p in parts) {
      if (p == '..') {
        if (out.isNotEmpty) out.removeLast();
      } else if (p != '.') {
        out.add(p);
      }
    }
    return out.join('/');
  }

  DocxPage _page(XmlElement? sect) {
    final sz = _child(sect, 'pgSz');
    final mar = _child(sect, 'pgMar');
    double t(XmlElement? e, String a, double def) => (_num(e, a) ?? def * 20) / 20;
    return DocxPage(
      width: t(sz, 'w', 595.3),
      height: t(sz, 'h', 841.9),
      marginTop: t(mar, 'top', 72).abs(),
      marginRight: t(mar, 'right', 72),
      marginBottom: t(mar, 'bottom', 72).abs(),
      marginLeft: t(mar, 'left', 72),
      header: t(mar, 'header', 36),
      footer: t(mar, 'footer', 36),
    );
  }

  // ---------- Isi dokumen ----------

  List<DocxBlock> _blocks(XmlElement? parent, String? tableStyle) {
    final out = <DocxBlock>[];
    String? prevStyle;
    bool prevContextual = false;
    for (final e in parent?.childElements ?? const <XmlElement>[]) {
      switch (e.name.local) {
        case 'p':
          final style = _attr(_child(_child(e, 'pPr'), 'pStyle'), 'val') ?? _defParaStyle;
          final props = _paraProps(e, tableStyle);
          // Spasi kontekstual: tanpa jarak antar paragraf bergaya sama.
          if (props.contextual && prevContextual && prevStyle == style) {
            final last = out.isNotEmpty ? out.last : null;
            if (last is DocxParagraph) out[out.length - 1] = _withSpaceAfter(last, 0);
            props.before = 0;
          }
          final sect = _child(_child(e, 'pPr'), 'sectPr');
          final paras = _paragraph(e, props, tableStyle);
          // Paragraf kosong yang hanya memuat pemisah bagian tidak tampil di Word.
          final onlyMark = sect != null &&
              paras.every((b) => b is DocxParagraph && b.isEmpty && b.inlines.every((i) => i is! DocxAnchor));
          if (!onlyMark) out.addAll(paras);
          if (sect != null) {
            final mark = DocxSectionBreak();
            _sectMarks[mark] = sect;
            out.add(mark);
          }
          prevStyle = style;
          prevContextual = props.contextual;
        case 'tbl':
          out.add(_table(e));
          prevStyle = null;
        case 'sdt':
          out.addAll(_blocks(_child(e, 'sdtContent'), tableStyle));
        case 'customXml':
          out.addAll(_blocks(e, tableStyle));
      }
    }
    return out;
  }

  static DocxParagraph _withSpaceAfter(DocxParagraph p, double after) => DocxParagraph(
        inlines: p.inlines,
        align: p.align,
        spaceBefore: p.spaceBefore,
        spaceAfter: after,
        lineFactor: p.lineFactor,
        lineExact: p.lineExact,
        lineAtLeast: p.lineAtLeast,
        indentLeft: p.indentLeft,
        indentRight: p.indentRight,
        firstLine: p.firstLine,
        tabs: p.tabs,
        listLabel: p.listLabel,
        labelSymbol: p.labelSymbol,
        hanging: p.hanging,
        baseStyle: p.baseStyle,
        shadingColor: p.shadingColor,
        borderTop: p.borderTop,
        borderBottom: p.borderBottom,
        keepNext: p.keepNext,
        keepLines: p.keepLines,
        widowControl: p.widowControl,
        frame: p.frame,
      );

  _ParaProps _paraProps(XmlElement p, String? tableStyle) {
    final pPr = _child(p, 'pPr');
    final props = _defPara.copy();
    for (final s in _chain(tableStyle)) {
      props.apply(s.pPr);
    }
    final styleId = _attr(_child(pPr, 'pStyle'), 'val') ?? _defParaStyle;
    for (final s in _chain(styleId)) {
      props.apply(s.pPr);
    }
    props.apply(pPr);
    return props;
  }

  _RunProps _paraRunBase(XmlElement p, String? tableStyle) {
    final r = _defRun.copy();
    for (final s in _chain(tableStyle)) {
      r.apply(s.rPr, _themeFonts);
    }
    final styleId = _attr(_child(_child(p, 'pPr'), 'pStyle'), 'val') ?? _defParaStyle;
    for (final s in _chain(styleId)) {
      r.apply(s.rPr, _themeFonts);
    }
    return r;
  }

  List<DocxBlock> _paragraph(XmlElement p, _ParaProps props, String? tableStyle) {
    final base = _paraRunBase(p, tableStyle);
    final inlines = <DocxInline>[];
    _fldDepth = 0;
    _fldState = 0;
    _inlines(p, base, inlines);

    String? label;
    var labelSymbol = false;
    var left = props.left, hanging = props.hanging, first = props.firstLine;
    final numId = props.numId;
    if (numId != null && numId != '0') {
      final lvl = _abstract[_numToAbstract[numId]]?[props.ilvl];
      if (lvl != null) {
        label = _label(numId, props.ilvl, lvl);
        labelSymbol = lvl.format == 'bullet' && lvl.symbolFont.contains('symbol');
        if (!props.leftSet) left = lvl.left;
        if (!props.hangingSet) hanging = lvl.hanging;
      }
    }
    if (label != null) first = 0;

    final out = <DocxBlock>[];
    if (props.pageBreakBefore) out.add(const DocxPageBreak());
    // Pecah paragraf di titik pindah halaman.
    var part = <DocxInline>[];
    var firstPart = true;
    DocxParagraph make(List<DocxInline> ins, {required bool isFirst, required bool isLast}) => DocxParagraph(
          inlines: ins,
          align: props.align,
          spaceBefore: isFirst ? props.before : 0,
          spaceAfter: isLast ? props.after : 0,
          lineFactor: props.lineFactor,
          lineExact: props.lineExact,
          lineAtLeast: props.lineAtLeast,
          indentLeft: left,
          indentRight: props.right,
          firstLine: isFirst ? first : 0,
          tabs: props.tabs,
          listLabel: isFirst ? label : null,
          labelSymbol: isFirst && labelSymbol,
          hanging: label != null ? hanging : 0,
          baseStyle: base.toStyle(),
          shadingColor: props.shading,
          borderTop: isFirst ? props.borderTop : null,
          borderBottom: isLast ? props.borderBottom : null,
          keepNext: isLast && props.keepNext,
          keepLines: props.keepLines,
          widowControl: props.widowControl,
          frame: props.frame,
        );
    for (final i in inlines) {
      if (i is DocxInlineBreak) {
        if (part.isNotEmpty) out.add(make(part, isFirst: firstPart, isLast: false));
        out.add(const DocxPageBreak());
        part = [];
        firstPart = false;
      } else {
        part.add(i);
      }
    }
    if (part.isNotEmpty || firstPart) out.add(make(part, isFirst: firstPart, isLast: true));
    return out;
  }

  String _label(String numId, int ilvl, _Level lvl) {
    final levels = _abstract[_numToAbstract[numId]]!;
    final counters = _counters[numId] ??= List.filled(9, 0);
    for (var i = 0; i < 9; i++) {
      if (i == ilvl) {
        counters[i] = counters[i] == 0
            ? (_startOverride[numId]?[i] ?? lvl.start)
            : counters[i] + 1;
      } else if (i > ilvl) {
        counters[i] = 0;
      }
    }
    if (lvl.format == 'bullet') {
      final t = lvl.text;
      if (t == 'o') return '◦';
      if (t.isEmpty || lvl.symbolFont.contains('symbol') || lvl.symbolFont.contains('wingdings') ||
          t.codeUnitAt(0) >= 0xE000) {
        return ilvl % 3 == 1 ? '◦' : (ilvl % 3 == 2 ? '▪' : '•');
      }
      return t;
    }
    if (lvl.format == 'none') return '';
    return lvl.text.replaceAllMapped(RegExp(r'%(\d)'), (m) {
      final i = int.parse(m.group(1)!) - 1;
      final l = levels[i];
      final v = counters[i] == 0 ? (l?.start ?? 1) : counters[i];
      return _format(v, l?.format ?? 'decimal');
    });
  }

  static String _format(int v, String fmt) => switch (fmt) {
        'lowerLetter' => _letters(v).toLowerCase(),
        'upperLetter' => _letters(v),
        'lowerRoman' => _roman(v).toLowerCase(),
        'upperRoman' => _roman(v),
        _ => '$v',
      };

  static String _letters(int v) {
    var s = '';
    while (v > 0) {
      v--;
      s = String.fromCharCode(65 + v % 26) + s;
      v ~/= 26;
    }
    return s;
  }

  static String _roman(int v) {
    const map = [
      (1000, 'M'), (900, 'CM'), (500, 'D'), (400, 'CD'), (100, 'C'), (90, 'XC'),
      (50, 'L'), (40, 'XL'), (10, 'X'), (9, 'IX'), (5, 'V'), (4, 'IV'), (1, 'I'),
    ];
    var s = '';
    for (final (n, r) in map) {
      while (v >= n) {
        s += r;
        v -= n;
      }
    }
    return s;
  }

  void _inlines(XmlElement parent, _RunProps base, List<DocxInline> out) {
    for (final e in parent.childElements) {
      switch (e.name.local) {
        case 'r':
          _run(e, base, out);
        case 'fldSimple' when _pageField(_attr(e, 'instr') ?? '') != null:
          final style = _runStyle(_kids(e, 'r').firstOrNull, base);
          final text = e.descendantElements.where((d) => d.name.local == 't').map((d) => d.innerText).join();
          out.add(DocxField(_pageField(_attr(e, 'instr')!)!, style, text));
        case 'hyperlink' || 'ins' || 'smartTag' || 'fldSimple' || 'customXml' || 'dir' || 'bdo':
          _inlines(e, base, out);
        case 'sdt':
          final c = _child(e, 'sdtContent');
          if (c != null) _inlines(c, base, out);
      }
    }
  }

  /// true untuk NUMPAGES, false untuk PAGE, null untuk field lain.
  static bool? _pageField(String instr) {
    final code = instr.trim().split(RegExp(r'\s+')).firstOrNull?.toUpperCase();
    return switch (code) { 'PAGE' => false, 'NUMPAGES' || 'SECTIONPAGES' => true, _ => null };
  }

  DocxRunStyle _runStyle(XmlElement? r, _RunProps base) {
    final rPr = _child(r, 'rPr');
    final props = base.copy();
    final rStyle = _attr(_child(rPr, 'rStyle'), 'val');
    for (final s in _chain(rStyle)) {
      props.apply(s.rPr, _themeFonts);
    }
    props.apply(rPr, _themeFonts);
    return props.toStyle();
  }

  void _run(XmlElement r, _RunProps base, List<DocxInline> out) {
    final style = _runStyle(r, base);
    final buf = StringBuffer();
    void flush() {
      if (buf.isNotEmpty) {
        out.add(DocxText(buf.toString(), style));
        buf.clear();
      }
    }

    void handle(XmlElement c) {
      final name = c.name.local;
      if (name == 'AlternateContent') {
        // Pilihan baru (wps/wpg) dulu; versi lama (VML) bila tidak terbaca.
        final before = out.length + buf.length;
        for (final e in _child(c, 'Choice')?.childElements ?? const <XmlElement>[]) {
          handle(e);
        }
        if (out.length + buf.length == before) {
          for (final e in _child(c, 'Fallback')?.childElements ?? const <XmlElement>[]) {
            handle(e);
          }
        }
        return;
      }
      if (name == 'fldChar') {
        switch (_attr(c, 'fldCharType')) {
          case 'begin':
            if (++_fldDepth == 1) {
              _fldState = 1;
              _fldInstr.clear();
              _fldResult.clear();
              _fldStyle = style;
            }
          case 'separate':
            if (_fldDepth == 1) _fldState = _pageField(_fldInstr.toString()) == null ? 2 : 3;
          case 'end':
            if (_fldDepth == 1) {
              final total = _pageField(_fldInstr.toString());
              if (total != null) {
                flush();
                out.add(DocxField(total, _fldStyle ?? style, _fldResult.toString()));
              }
              _fldState = 0;
            }
            if (_fldDepth > 0) _fldDepth--;
        }
        return;
      }
      if (name == 'instrText') {
        if (_fldState == 1 && _fldDepth == 1) _fldInstr.write(c.innerText);
        return;
      }
      // Kode field tidak ditampilkan; hasil PAGE/NUMPAGES diganti nomor asli.
      if (_fldState == 1) return;
      if (_fldState == 3) {
        if (name == 't') _fldResult.write(c.innerText);
        return;
      }
      switch (name) {
        case 't':
          buf.write(c.innerText);
        case 'tab':
          buf.write('\t');
        case 'br':
          if (_attr(c, 'type') == 'page') {
            flush();
            out.add(const DocxInlineBreak());
          } else {
            buf.write('\n');
          }
        case 'cr':
          buf.write('\n');
        case 'noBreakHyphen':
          buf.write('-');
        case 'footnoteReference':
          final id = _attr(c, 'id');
          if (id != null && _attr(c, 'customMarkFollows') != '1') {
            flush();
            final number = _footnoteIds.putIfAbsent(id, () => _footnoteIds.length + 1);
            out.add(DocxFootnoteRef(number, style));
          }
        case 'footnoteRef':
          if (_footnoteNumber != null) buf.write('$_footnoteNumber');
        case 'sym':
          buf.write('•');
        case 'drawing' || 'pict' || 'object':
          flush();
          final anchor = name == 'drawing' ? _child(c, 'anchor') : null;
          final inline = name == 'drawing' ? _child(c, 'inline') : null;
          final box = name == 'drawing' ? _textBox(c) : null;
          final image = box == null ? _image(c) : null;
          if (box == null && image == null) return;
          if (anchor != null && _floats != null) {
            _floats!.add(_float(anchor, image, box));
          } else if (anchor != null && _child(anchor, 'wrapTopAndBottom') == null) {
            // Di depan/belakang teks melayang tanpa mendorong teks; dengan
            // bungkus persegi/ketat teks mengalir di sampingnya.
            out.add(_anchor(anchor, image, box));
          } else if (box != null) {
            // Kotak teks sebaris atau atas-bawah: menempati barisnya sendiri.
            out.add(DocxAnchor(null, box: box, wrap: true, x: 0, y: 0, hFrom: 'column', vFrom: inline != null ? 'line' : 'paragraph'));
          } else {
            out.add(image!);
          }
      }
    }

    for (final c in r.childElements) {
      handle(c);
    }
    flush();
  }

  /// Kotak teks (wps:txbx) di dalam gambar, atau null.
  DocxTextBox? _textBox(XmlElement drawing) {
    XmlElement? content, wsp, extent;
    for (final d in drawing.descendantElements) {
      final n = d.name.local;
      if (n == 'extent' && extent == null) extent = d;
      if (n == 'wsp' && wsp == null) wsp = d;
      if (n == 'txbxContent') {
        content = d;
        break;
      }
    }
    if (content == null) return null;
    final spPr = _child(wsp, 'spPr');
    int? clr(XmlElement? fill) {
      if (fill == null) return null;
      final rgb = _attr(_child(fill, 'srgbClr'), 'val');
      if (rgb != null) return _color(rgb);
      final preset = _attr(_child(fill, 'prstClr'), 'val');
      return preset == 'white' ? 0xFFFFFFFF : 0xFF000000;
    }

    final ln = _child(spPr, 'ln');
    final hasLine = ln != null && _child(ln, 'noFill') == null;
    final body = _child(wsp, 'bodyPr');
    double ins(String k, double def) => (_num(body, k) ?? def * 12700) / 12700;
    // Isi kotak dibaca seperti paragraf biasa; simpan status field paragraf luar.
    final depth = _fldDepth, state = _fldState, style = _fldStyle;
    final instr = _fldInstr.toString(), result = _fldResult.toString();
    final blocks = _blocks(content, null);
    _fldDepth = depth;
    _fldState = state;
    _fldStyle = style;
    _fldInstr
      ..clear()
      ..write(instr);
    _fldResult
      ..clear()
      ..write(result);
    return DocxTextBox(
      blocks: blocks,
      width: (_num(extent, 'cx') ?? 0) / 12700,
      height: (_num(extent, 'cy') ?? 0) / 12700,
      fill: clr(_child(spPr, 'solidFill')),
      line: hasLine ? (_num(ln, 'w') ?? 9525) / 12700 : 0,
      lineColor: hasLine ? (clr(_child(ln, 'solidFill')) ?? 0xFF000000) : 0xFF000000,
      insetLeft: ins('lIns', 7.2),
      insetTop: ins('tIns', 3.6),
      insetRight: ins('rIns', 7.2),
      insetBottom: ins('bIns', 3.6),
    );
  }

  DocxImage? _image(XmlElement e) {
    String? relId;
    double? w, h;
    for (final d in e.descendantElements) {
      final n = d.name.local;
      if (n == 'extent' && w == null) {
        final cx = _num(d, 'cx'), cy = _num(d, 'cy');
        if (cx != null && cy != null) {
          w = cx / 12700;
          h = cy / 12700;
        }
      } else if (n == 'blip') {
        relId ??= _attr(d, 'embed');
      } else if (n == 'imagedata') {
        relId ??= _attr(d, 'id');
      } else if (n == 'shape' && w == null) {
        final style = _attr(d, 'style') ?? '';
        double? dim(String k) {
          final m = RegExp('$k:([0-9.]+)(pt|in|px)').firstMatch(style);
          if (m == null) return null;
          final v = double.parse(m.group(1)!);
          return switch (m.group(2)) { 'in' => v * 72, 'px' => v * 0.75, _ => v };
        }
        w = dim('width');
        h = dim('height');
      }
    }
    final target = relId == null ? null : _rels[relId];
    if (target == null) return null;
    final file = _zip.findFile(_resolve(target));
    if (file == null) return null;
    var bytes = Uint8List.fromList(file.content);
    final isPng = bytes.length > 4 && bytes[0] == 0x89 && bytes[1] == 0x50;
    final isJpg = bytes.length > 2 && bytes[0] == 0xFF && bytes[1] == 0xD8;
    img.Image? decoded;
    if (!isPng && !isJpg) {
      // GIF, BMP, TIFF, WebP diubah ke PNG; EMF/WMF dilewati.
      decoded = img.decodeImage(bytes);
      if (decoded == null) return null;
      bytes = Uint8List.fromList(img.encodePng(decoded));
    }
    if (w == null || h == null || w <= 0 || h <= 0) {
      decoded ??= img.decodeImage(bytes);
      if (decoded == null) return null;
      w = decoded.width * 0.75;
      h = decoded.height * 0.75;
    }
    return DocxImage(bytes, w, h);
  }

  DocxTable _table(XmlElement t) {
    final tblPr = _child(t, 'tblPr');
    final styleId = _attr(_child(tblPr, 'tblStyle'), 'val') ?? _defTableStyle;
    final grid = [
      for (final g in _kids(_child(t, 'tblGrid'), 'gridCol')) (_num(g, 'w') ?? 0) / 20,
    ];
    final borders = _tableBorders(tblPr, styleId);
    final rows = <DocxRow>[];
    for (final tr in _kids(t, 'tr')) {
      final cells = <DocxCell>[];
      for (final tc in _kids(tr, 'tc')) {
        final tcPr = _child(tc, 'tcPr');
        final vMerge = _child(tcPr, 'vMerge');
        cells.add(DocxCell(
          span: int.tryParse(_attr(_child(tcPr, 'gridSpan'), 'val') ?? '') ?? 1,
          mergedContinue: vMerge != null && _attr(vMerge, 'val') != 'restart',
          blocks: _blocks(tc, styleId),
          fill: _color(_attr(_child(tcPr, 'shd'), 'fill')),
        ));
      }
      rows.add(DocxRow(cells));
    }
    var g = grid;
    final maxCols = rows.fold<int>(0, (m, r) => r.cells.fold<int>(0, (s, c) => s + c.span) > m
        ? r.cells.fold<int>(0, (s, c) => s + c.span)
        : m);
    if (g.length < maxCols || g.every((w) => w <= 0)) {
      g = List.filled(maxCols == 0 ? 1 : maxCols, 0);
    }
    return DocxTable(
      grid: g,
      rows: rows,
      borders: borders,
      indent: (_num(_child(tblPr, 'tblInd'), 'w') ?? 0) / 20,
    );
  }

  bool _tableBorders(XmlElement? tblPr, String? styleId) {
    XmlElement? b = _child(tblPr, 'tblBorders');
    if (b == null) {
      for (final s in _chain(styleId).reversed) {
        b = _child(s.tblPr, 'tblBorders');
        if (b != null) break;
      }
    }
    if (b == null) return false;
    return b.childElements.any((e) {
      final v = _attr(e, 'val');
      return v != null && v != 'nil' && v != 'none';
    });
  }
}

class _Style {
  final String? basedOn;
  final XmlElement? pPr, rPr, tblPr;
  _Style({this.basedOn, this.pPr, this.rPr, this.tblPr});
}

class _Level {
  final String format, text, symbolFont;
  final int start;
  final double left, hanging;
  _Level({
    required this.format,
    required this.text,
    required this.start,
    required this.left,
    required this.hanging,
    required this.symbolFont,
  });
}

class _RunProps {
  bool bold = false, italic = false, underline = false, strike = false, caps = false;
  double size = 10;
  int? color, highlight;
  String font = 'Calibri';
  int vertical = 0;
  double spacing = 0;

  _RunProps copy() => _RunProps()
    ..spacing = spacing
    ..bold = bold
    ..italic = italic
    ..underline = underline
    ..strike = strike
    ..caps = caps
    ..size = size
    ..color = color
    ..highlight = highlight
    ..font = font
    ..vertical = vertical;

  void apply(XmlElement? rPr, Map<String, String> theme) {
    if (rPr == null) return;
    for (final e in rPr.childElements) {
      switch (e.name.local) {
        case 'b':
          bold = DocxParser._on(e);
        case 'i':
          italic = DocxParser._on(e);
        case 'u':
          underline = DocxParser._on(e);
        case 'strike' || 'dstrike':
          strike = DocxParser._on(e);
        case 'caps':
          caps = DocxParser._on(e);
        case 'sz':
          final v = DocxParser._num(e, 'val');
          if (v != null && v > 0) size = v / 2;
        case 'color':
          color = DocxParser._color(DocxParser._attr(e, 'val'));
        case 'highlight':
          highlight = _highlight(DocxParser._attr(e, 'val'));
        case 'spacing':
          spacing = (DocxParser._num(e, 'val') ?? 0) / 20;
        case 'vertAlign':
          final v = DocxParser._attr(e, 'val');
          vertical = v == 'superscript' ? 1 : (v == 'subscript' ? -1 : 0);
        case 'rFonts':
          final direct = DocxParser._attr(e, 'ascii') ?? DocxParser._attr(e, 'hAnsi');
          final themed = DocxParser._attr(e, 'asciiTheme') ?? DocxParser._attr(e, 'hAnsiTheme');
          if (direct != null) {
            font = direct;
          } else if (themed != null) {
            font = theme[themed.startsWith('major') ? 'major' : 'minor'] ?? font;
          }
      }
    }
  }

  static int? _highlight(String? v) => switch (v) {
        'yellow' => 0xFFFFFF00,
        'green' => 0xFF00FF00,
        'cyan' => 0xFF00FFFF,
        'magenta' => 0xFFFF00FF,
        'lightGray' => 0xFFD3D3D3,
        'red' => 0xFFFF0000,
        'blue' => 0xFF0000FF,
        _ => null,
      };

  DocxRunStyle toStyle() {
    final f = font.toLowerCase();
    final kind = RegExp(r'courier|consolas|mono|lucida console').hasMatch(f)
        ? DocxFontKind.mono
        : RegExp(r'times|cambria|georgia|garamond|book antiqua|palatino|bookman|constantia|serif|caladea|century')
                .hasMatch(f)
            ? DocxFontKind.serif
            : DocxFontKind.sans;
    return DocxRunStyle(
      bold: bold,
      italic: italic,
      underline: underline,
      strike: strike,
      size: size,
      color: color,
      highlight: highlight,
      font: kind,
      family: font,
      vertical: vertical,
      caps: caps,
      spacing: spacing,
    );
  }
}

class _ParaProps {
  DocxAlign align = DocxAlign.left;
  double before = 0, after = 0, lineFactor = 1;
  double? lineExact;
  bool lineAtLeast = false;
  double left = 0, right = 0, firstLine = 0, hanging = 0;
  bool leftSet = false, hangingSet = false;
  bool pageBreakBefore = false, contextual = false;
  String? numId;
  int ilvl = 0;
  int? shading;
  List<DocxTabStop> tabs = const [];
  DocxBorder? borderTop, borderBottom;
  bool keepNext = false, keepLines = false, widowControl = true, frame = false;

  _ParaProps copy() => _ParaProps()
    ..frame = frame
    ..borderTop = borderTop
    ..borderBottom = borderBottom
    ..keepNext = keepNext
    ..keepLines = keepLines
    ..widowControl = widowControl
    ..align = align
    ..before = before
    ..after = after
    ..lineFactor = lineFactor
    ..lineExact = lineExact
    ..lineAtLeast = lineAtLeast
    ..left = left
    ..right = right
    ..firstLine = firstLine
    ..hanging = hanging
    ..leftSet = leftSet
    ..hangingSet = hangingSet
    ..pageBreakBefore = pageBreakBefore
    ..contextual = contextual
    ..numId = numId
    ..ilvl = ilvl
    ..shading = shading
    ..tabs = tabs;

  void apply(XmlElement? pPr) {
    if (pPr == null) return;
    for (final e in pPr.childElements) {
      switch (e.name.local) {
        case 'jc':
          align = switch (DocxParser._attr(e, 'val')) {
            'center' => DocxAlign.center,
            'right' || 'end' => DocxAlign.right,
            'both' || 'distribute' => DocxAlign.justify,
            _ => DocxAlign.left,
          };
        case 'spacing':
          final b = DocxParser._num(e, 'before'), a = DocxParser._num(e, 'after');
          if (b != null) before = b / 20;
          if (a != null) after = a / 20;
          if (DocxParser._attr(e, 'beforeAutospacing') == '1') before = 14;
          if (DocxParser._attr(e, 'afterAutospacing') == '1') after = 14;
          final line = DocxParser._num(e, 'line');
          if (line != null && line > 0) {
            final rule = DocxParser._attr(e, 'lineRule') ?? 'auto';
            if (rule == 'auto') {
              lineFactor = line / 240;
              lineExact = null;
            } else {
              lineExact = line / 20;
              lineAtLeast = rule == 'atLeast';
            }
          }
        case 'ind':
          final l = DocxParser._num(e, 'left') ?? DocxParser._num(e, 'start');
          final r = DocxParser._num(e, 'right') ?? DocxParser._num(e, 'end');
          final f = DocxParser._num(e, 'firstLine'), h = DocxParser._num(e, 'hanging');
          if (l != null) {
            left = l / 20;
            leftSet = true;
          }
          if (r != null) right = r / 20;
          if (f != null) firstLine = f / 20;
          if (h != null) {
            hanging = h / 20;
            firstLine = -h / 20;
            hangingSet = true;
          }
        case 'numPr':
          final id = DocxParser._attr(DocxParser._child(e, 'numId'), 'val');
          if (id != null) numId = id;
          ilvl = int.tryParse(DocxParser._attr(DocxParser._child(e, 'ilvl'), 'val') ?? '') ?? ilvl;
        case 'pageBreakBefore':
          pageBreakBefore = DocxParser._on(e);
        case 'framePr':
          frame = true;
          // Posisi mendatar bingkai berlaku sebagai perataan.
          final x = DocxParser._attr(e, 'xAlign');
          if (x == 'center') align = DocxAlign.center;
          if (x == 'right' || x == 'outside') align = DocxAlign.right;
        case 'keepNext':
          keepNext = DocxParser._on(e);
        case 'keepLines':
          keepLines = DocxParser._on(e);
        case 'widowControl':
          widowControl = DocxParser._on(e);
        case 'pBdr':
          DocxBorder? border(String side) {
            final b = DocxParser._child(e, side);
            if (b == null) return null;
            final v = DocxParser._attr(b, 'val');
            if (v == null || v == 'nil' || v == 'none') return null;
            final sz = (DocxParser._num(b, 'sz') ?? 4) / 8;
            // Garis ganda/tebal ditampilkan sebagai satu garis setebal totalnya.
            final w = v == 'double' ? sz * 3 : (v.startsWith('thick') ? sz * 2 : sz);
            return DocxBorder(w, DocxParser._num(b, 'space') ?? 0,
                DocxParser._color(DocxParser._attr(b, 'color')) ?? 0xFF000000);
          }
          borderTop = border('top');
          borderBottom = border('bottom');
        case 'contextualSpacing':
          contextual = DocxParser._on(e);
        case 'shd':
          shading = DocxParser._color(DocxParser._attr(e, 'fill'));
        case 'tabs':
          final list = [...tabs];
          for (final t in DocxParser._kids(e, 'tab')) {
            final pos = DocxParser._num(t, 'pos');
            if (pos == null) continue;
            final val = DocxParser._attr(t, 'val') ?? 'left';
            list.removeWhere((x) => (x.pos - pos / 20).abs() < 0.5);
            if (val == 'clear') continue;
            final leader = switch (DocxParser._attr(t, 'leader')) {
              'dot' => '.',
              'hyphen' => '-',
              'underscore' => '_',
              _ => null,
            };
            list.add(DocxTabStop(
              pos / 20,
              val == 'right' || val == 'end' ? DocxTabAlign.right : (val == 'center' ? DocxTabAlign.center : DocxTabAlign.left),
              leader,
            ));
          }
          list.sort((a, b) => a.pos.compareTo(b.pos));
          tabs = list;
      }
    }
  }
}
