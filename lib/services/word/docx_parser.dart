import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:image/image.dart' as img;
import 'package:xml/xml.dart';
import 'docx_math.dart';
import 'docx_model.dart';
import 'docx_metafile.dart';
import 'docx_symbols.dart';

part 'docx_parser_math.dart';
part 'docx_parser_shapes.dart';
part 'docx_parser_table.dart';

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
  /// Tanda tiap catatan kaki ("1", "*") menurut urutannya.
  final Map<int, String> _footnoteLabels = {};
  /// Catatan akhir: id di endnotes.xml ke nomor urutnya.
  final Map<String, int> _endnoteIds = {};
  int _footnoteCount = 0;
  String _footnoteFormat = 'decimal', _endnoteFormat = 'lowerRoman';
  int _footnoteStart = 1, _endnoteStart = 1;
  /// Tanda catatan yang isinya sedang dibaca (untuk w:footnoteRef).
  String? _noteLabel;
  /// Catatan dengan tanda buatan sendiri, menunggu teks tandanya.
  int? _customNote;
  /// Mode kompatibilitas Word (15 untuk Word 2013 ke atas).
  int _compat = 15;
  final Map<String, int> _themeColors = {};
  /// Warna huruf bawaan di dalam bentuk yang sedang dibaca.
  int? _boxColor;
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
  /// Tingkat daftar yang ditulis ulang oleh nomor tertentu.
  final Map<String?, Map<int, _Level>> _numLevels = {};
  /// Gambar butir daftar menurut nomornya.
  final Map<String, DocxImage> _bulletImages = {};
  final Map<String, Map<int, int>> _startOverride = {};
  final Map<String, List<int>> _counters = {};
  double _defaultTab = 36;
  bool _mirror = false, _gutterTop = false;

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
    _mirror = _on(_child(settings, 'mirrorMargins'));
    _gutterTop = _on(_child(settings, 'gutterAtTop'));
    final tab = _num(_child(settings, 'defaultTabStop'), 'val');
    if (tab != null && tab > 0) _defaultTab = tab / 20;
    for (final c in _kids(_child(settings, 'compat'), 'compatSetting')) {
      if (_attr(c, 'name') == 'compatibilityMode') _compat = int.tryParse(_attr(c, 'val') ?? '') ?? _compat;
    }
    final body = _child(doc, 'body');
    // Bentuk nomor catatan: bagian terakhir menang atas setelan dokumen.
    for (final holder in [settings, _kids(body, 'sectPr').lastOrNull]) {
      final f = _child(holder, 'footnotePr'), e = _child(holder, 'endnotePr');
      _footnoteFormat = _attr(_child(f, 'numFmt'), 'val') ?? _footnoteFormat;
      _endnoteFormat = _attr(_child(e, 'numFmt'), 'val') ?? _endnoteFormat;
      _footnoteStart = _num(_child(f, 'numStart'), 'val')?.toInt() ?? _footnoteStart;
      _endnoteStart = _num(_child(e, 'numStart'), 'val')?.toInt() ?? _endnoteStart;
    }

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
    current.addAll(_endnotes());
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
      final sameLine = last != null &&
          continuous &&
          (last.page.width - page.width).abs() < 1 &&
          (last.page.height - page.height).abs() < 1;
      final (columns, rule) = _columns(sect);
      final numbers = _lineNumbers(sect), borders = _pageBorders(sect);
      if (sameLine &&
          (numbers == null) == (last.lineNumbers == null) &&
          columns.isEmpty &&
          last.columns.isEmpty &&
          (last.page.marginLeft - page.marginLeft).abs() < 0.5 &&
          (last.page.marginRight - page.marginRight).abs() < 0.5) {
        // Bagian bersambung dengan susunan yang sama: cukup digabung.
        sections[sections.length - 1] = DocxSection(
          page: last.page,
          blocks: [...last.blocks, ...part],
          headers: last.headers,
          footers: last.footers,
          titlePage: last.titlePage,
          pageStart: last.pageStart,
          continuous: last.continuous,
          startOdd: last.startOdd,
          vAlign: last.vAlign,
          borders: last.borders,
          lineNumbers: last.lineNumbers,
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
        continuous: sameLine,
        columns: columns,
        columnRule: rule,
        startOdd: switch (_attr(_child(sect, 'type'), 'val')) { 'oddPage' => true, 'evenPage' => false, _ => null },
        vAlign: switch (_attr(_child(sect, 'vAlign'), 'val')) {
          'center' => DocxVAlign.center,
          'bottom' => DocxVAlign.bottom,
          _ => DocxVAlign.top,
        },
        borders: borders,
        lineNumbers: numbers,
      ));
    }
    return DocxDocument(
      sections: sections,
      evenAndOdd: _on(_child(settings, 'evenAndOddHeaders')),
      defaultTab: _defaultTab,
      mirrorMargins: _mirror,
      background: _color(_attr(_child(doc, 'background'), 'color')),
      decimalMark: _attr(_child(settings, 'decimalSymbol'), 'val') ?? '.',
      embeddedFonts: _embeddedFonts(),
      footnotes: _footnotes(),
      footnoteSeparator: _footnoteSeparator,
    );
  }

  DocxPageBorders? _pageBorders(XmlElement? sect) {
    final b = _child(sect, 'pgBorders');
    if (b == null) return null;
    DocxBorder? side(String name) {
      final e = _child(b, name), v = _attr(e, 'val');
      if (v == null || v == 'nil' || v == 'none') return null;
      final width = (_num(e, 'sz') ?? 4) / 8;
      return DocxBorder(v == 'double' ? width * 3 : width, _num(e, 'space') ?? 0, _color(_attr(e, 'color')) ?? 0xFF000000);
    }

    return DocxPageBorders(
      top: side('top'),
      left: side('left'),
      bottom: side('bottom'),
      right: side('right'),
      fromPage: _attr(b, 'offsetFrom') == 'page',
      display: _attr(b, 'display') ?? 'allPages',
    );
  }

  DocxLineNumbers? _lineNumbers(XmlElement? sect) {
    final e = _child(sect, 'lnNumType');
    final every = _num(e, 'countBy')?.toInt() ?? 0;
    if (every < 1) return null;
    final r = _defRun.copy();
    for (final s in [..._chain(_defParaStyle), ..._chain('LineNumber')]) {
      r.apply(s.rPr, this);
    }
    return DocxLineNumbers(
      every: every,
      // Word menyimpan angka awal dikurangi satu.
      start: (_num(e, 'start')?.toInt() ?? 0) + 1,
      distance: (_num(e, 'distance') ?? 360) / 20,
      restart: _attr(e, 'restart') ?? 'newPage',
      style: r.toStyle(),
    );
  }

  /// Kolom koran: lebar tiap kolom dan jarak sesudahnya, serta garisnya.
  (List<(double, double)>, bool) _columns(XmlElement? sect) {
    final cols = _child(sect, 'cols');
    final n = _num(cols, 'num')?.toInt() ?? 1;
    final own = _kids(cols, 'col').toList();
    final equal = _attr(cols, 'equalWidth');
    final sep = _attr(cols, 'sep');
    final rule = sep == '1' || sep == 'true' || sep == 'on';
    if (own.length > 1 && (equal == '0' || equal == 'false')) {
      return ([for (final c in own) ((_num(c, 'w') ?? 0) / 20, (_num(c, 'space') ?? 0) / 20)], rule);
    }
    if (n < 2) return (const [], false);
    final space = (_num(cols, 'space') ?? 720) / 20;
    final width = (_page(sect).contentWidth - space * (n - 1)) / n;
    if (width < 12) return (const [], false);
    return ([for (var i = 0; i < n; i++) (width, i == n - 1 ? 0.0 : space)], rule);
  }

  /// Menjalankan [read] dengan rels milik berkas [path].
  T _withRels<T>(String path, T Function() read) {
    final saved = _rels;
    final slash = path.lastIndexOf('/');
    _rels = {};
    for (final r in _kids(_xml('${path.substring(0, slash + 1)}_rels/${path.substring(slash + 1)}.rels'), 'Relationship')) {
      final id = _attr(r, 'Id'), target = _attr(r, 'Target');
      if (id != null && target != null) _rels[id] = target;
    }
    try {
      return read();
    } finally {
      _noteLabel = null;
      _rels = saved;
    }
  }

  /// Isi catatan kaki yang dirujuk di teks, menurut urutannya.
  Map<int, List<DocxBlock>> _footnotes() {
    final root = _footnoteIds.isEmpty ? null : _xml('word/footnotes.xml');
    if (root == null) return const {};
    return _withRels('word/footnotes.xml', () {
      final out = <int, List<DocxBlock>>{};
      for (final f in _kids(root, 'footnote')) {
        if (_attr(f, 'type') == 'separator') {
          _footnoteSeparator = _blocks(f, null).whereType<DocxParagraph>().firstOrNull;
          continue;
        }
        final number = _footnoteIds[_attr(f, 'id') ?? ''];
        if (number == null) continue;
        _noteLabel = _footnoteLabels[number];
        out[number] = _blocks(f, null);
      }
      return out;
    });
  }

  /// Catatan akhir: garis pemisah lalu isinya, setelah paragraf terakhir.
  List<DocxBlock> _endnotes() {
    final root = _endnoteIds.isEmpty ? null : _xml('word/endnotes.xml');
    if (root == null) return const [];
    return _withRels('word/endnotes.xml', () {
      DocxParagraph? separator;
      final notes = <int, List<DocxBlock>>{};
      for (final f in _kids(root, 'endnote')) {
        if (_attr(f, 'type') == 'separator') {
          separator = _blocks(f, null).whereType<DocxParagraph>().firstOrNull;
          continue;
        }
        final number = _endnoteIds[_attr(f, 'id') ?? ''];
        if (number == null) continue;
        _noteLabel = _format(number, _endnoteFormat);
        notes[number] = _blocks(f, null);
      }
      return [
        DocxNoteSeparator(separator),
        for (final n in notes.keys.toList()..sort()) ...notes[n]!,
      ];
    });
  }

  /// Membaca header/footer dengan rels miliknya sendiri.
  DocxHeaderFooter? _headerFooter(String path, bool isHeader) {
    final root = _xml(path);
    if (root == null) return null;
    _floats = [];
    _inHeader = isHeader;
    try {
      return _withRels(path, () => DocxHeaderFooter(_blocks(root, null), _floats!));
    } finally {
      _floats = null;
    }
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
      if (e.name.local == 'clrScheme') {
        for (final c in e.childElements) {
          final v = c.childElements.firstOrNull;
          final color = _color(_attr(v, 'lastClr') ?? _attr(v, 'val'));
          if (color != null) _themeColors[c.name.local] = color;
        }
      }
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
    _defRun = _RunProps()..apply(_child(_child(defaults, 'rPrDefault'), 'rPr'), this);
    _defPara = _ParaProps()..apply(_child(_child(defaults, 'pPrDefault'), 'pPr'));
    for (final s in _kids(styles, 'style')) {
      final id = _attr(s, 'styleId');
      if (id == null) continue;
      final type = _attr(s, 'type');
      _styles[id] = _Style(
        id: id,
        basedOn: _attr(_child(s, 'basedOn'), 'val'),
        pPr: _child(s, 'pPr'),
        rPr: _child(s, 'rPr'),
        tblPr: _child(s, 'tblPr'),
        parts: _kids(s, 'tblStylePr').toList(),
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
    final links = <String, String>{};
    final pictures = _kids(n, 'numPicBullet').toList();
    if (pictures.isNotEmpty) {
      _withRels('word/numbering.xml', () {
        for (final b in pictures) {
          final id = _attr(b, 'numPicBulletId'), image = _image(b, 9, 9);
          if (id != null && image != null) _bulletImages[id] = image;
        }
      });
    }
    for (final a in _kids(n, 'abstractNum')) {
      final id = _attr(a, 'abstractNumId');
      if (id == null) continue;
      _abstract[id] = {
        for (final l in _kids(a, 'lvl')) int.tryParse(_attr(l, 'ilvl') ?? '') ?? 0: _level(l),
      };
      final link = _attr(_child(a, 'numStyleLink'), 'val');
      if (link != null) links[id] = link;
    }
    for (final num in _kids(n, 'num')) {
      final id = _attr(num, 'numId');
      final abs = _attr(_child(num, 'abstractNumId'), 'val');
      if (id == null || abs == null) continue;
      _numToAbstract[id] = abs;
      for (final o in _kids(num, 'lvlOverride')) {
        final start = int.tryParse(_attr(_child(o, 'startOverride'), 'val') ?? '');
        final ilvl = int.tryParse(_attr(o, 'ilvl') ?? '') ?? 0;
        if (start != null) (_startOverride[id] ??= {})[ilvl] = start;
        if (_child(o, 'lvl') case final l?) {
          (_numLevels[id] ??= {...?_abstract[abs]})[ilvl] = _level(l);
        }
      }
    }
    // Daftar yang meminjam susunan dari gaya daftar.
    links.forEach((id, style) {
      final from = _attr(_child(_child(_styles[style]?.pPr, 'numPr'), 'numId'), 'val');
      final levels = _abstract[_numToAbstract[from]];
      if (levels != null && _abstract[id]!.isEmpty) _abstract[id] = levels;
    });
  }

  _Level _level(XmlElement l) {
    final rPr = _child(l, 'rPr'), pPr = _child(l, 'pPr');
    return _Level(
      format: _attr(_child(l, 'numFmt'), 'val') ?? 'decimal',
      picture: _attr(_child(l, 'lvlPicBulletId'), 'val'),
      text: _attr(_child(l, 'lvlText'), 'val') ?? '',
      start: int.tryParse(_attr(_child(l, 'start'), 'val') ?? '') ?? 1,
      ind: _child(pPr, 'ind'),
      tabs: _child(pPr, 'tabs'),
      rPr: rPr,
      style: _attr(_child(l, 'pStyle'), 'val'),
      align: switch (_attr(_child(l, 'lvlJc'), 'val')) {
        'right' || 'end' => DocxAlign.right,
        'center' => DocxAlign.center,
        _ => DocxAlign.left,
      },
      suffix: _attr(_child(l, 'suff'), 'val') ?? 'tab',
      legal: _on(_child(l, 'isLgl')),
      symbolFont: (_attr(_child(rPr, 'rFonts'), 'ascii') ?? '').toLowerCase(),
    );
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
    // Ruang jilid menambah margin kiri (atau atas).
    final gutter = t(mar, 'gutter', 0);
    return DocxPage(
      width: t(sz, 'w', 595.3),
      height: t(sz, 'h', 841.9),
      marginTop: t(mar, 'top', 72).abs() + (_gutterTop ? gutter : 0),
      marginRight: t(mar, 'right', 72),
      marginBottom: t(mar, 'bottom', 72).abs(),
      marginLeft: t(mar, 'left', 72) + (_gutterTop ? 0 : gutter),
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
          // Paragraf yang isinya dan tandanya tersembunyi tidak memakan baris.
          if (sect == null &&
              e.descendantElements.any((d) => d.name.local == 'vanish') &&
              paras.every((b) => b is DocxParagraph && b.inlines.isEmpty) &&
              (_paraRunBase(e, tableStyle)..apply(_child(_child(e, 'pPr'), 'rPr'), this)).hidden) {
            continue;
          }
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
        labelStyle: p.labelStyle,
        labelImage: p.labelImage,
        labelAlign: p.labelAlign,
        labelSuffix: p.labelSuffix,
        dropLines: p.dropLines,
        dropMargin: p.dropMargin,
        dropGap: p.dropGap,
        hanging: p.hanging,
        skipLineNumbers: p.skipLineNumbers,
        baseStyle: p.baseStyle,
        shadingColor: p.shadingColor,
        borderTop: p.borderTop,
        borderBottom: p.borderBottom,
        borderLeft: p.borderLeft,
        borderRight: p.borderRight,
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
    // Indentasi tingkat daftar berlaku di lapisan yang menulis nomornya:
    // menang atas gaya di bawahnya, kalah dari indentasi di lapisan itu.
    void layer(XmlElement? pr, [String? style]) {
      final num = _child(pr, 'numPr');
      if (num != null) {
        final id = _attr(_child(num, 'numId'), 'val') ?? props.numId;
        var ilvl = int.tryParse(_attr(_child(num, 'ilvl'), 'val') ?? '');
        final levels = _levelsOf(id);
        if (ilvl == null && style != null) {
          ilvl = levels?.entries.where((e) => e.value.style == style).firstOrNull?.key;
          if (ilvl != null) props.ilvl = ilvl;
        }
        final level = levels?[ilvl ?? props.ilvl];
        if (level != null) {
          props.beforeNumber ??= (props.left, props.firstLine, props.tabs);
          props.indent(level.ind);
          if (level.tabs != null) props.tabStops(level.tabs!);
        } else if (id == '0') {
          if (props.beforeNumber case (final l, final f, final t)?) {
            props
              ..left = l
              ..firstLine = f
              ..tabs = t;
          }
        }
      }
      props.apply(pr);
    }

    final styleId = _attr(_child(pPr, 'pStyle'), 'val') ?? _defParaStyle;
    for (final s in _chain(styleId)) {
      layer(s.pPr, s.id);
    }
    layer(pPr);
    return props;
  }

  Map<int, _Level>? _levelsOf(String? numId) => _numLevels[numId] ?? _abstract[_numToAbstract[numId]];

  _RunProps _paraRunBase(XmlElement p, String? tableStyle) {
    final r = _defRun.copy();
    if (_boxColor != null) r.color = _boxColor;
    for (final s in _chain(tableStyle)) {
      r.apply(s.rPr, this);
    }
    final styleId = _attr(_child(_child(p, 'pPr'), 'pStyle'), 'val') ?? _defParaStyle;
    for (final s in _chain(styleId)) {
      r.apply(s.rPr, this);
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
    DocxImage? labelImage;
    DocxRunStyle? labelStyle;
    _Level? level;
    final left = props.left;
    final numId = props.numId;
    if (numId != null && numId != '0') {
      final lvl = level = _levelsOf(numId)?[props.ilvl];
      if (lvl != null) {
        label = _label(numId, props.ilvl, lvl);
        labelImage = lvl.picture == null ? null : _bulletImages[lvl.picture];
        labelSymbol = labelImage == null && lvl.format == 'bullet' && lvl.symbolFont.contains('symbol');
        // Nomor mengikuti gaya tanda paragraf, lalu gaya tingkatnya.
        final r = base.copy()..apply(_child(_child(p, 'pPr'), 'rPr'), this);
        r
          ..underline = false
          ..hidden = false
          ..vertical = 0
          ..apply(lvl.rPr, this);
        labelStyle = r.toStyle();
      }
    }
    final first = label == null ? props.firstLine : 0.0;
    if (props.dropLines > 0) {
      // Ukurannya diatur huruf itu sendiri; naik turunnya dihitung ulang.
      for (final (k, i) in inlines.indexed) {
        if (i is DocxText) inlines[k] = DocxText(i.text.trim(), i.style.lowered());
      }
    }

    final out = <DocxBlock>[];
    if (props.pageBreakBefore) out.add(const DocxPageBreak());
    // Pecah paragraf di titik pindah halaman.
    var part = <DocxInline>[];
    var firstPart = true;
    DocxParagraph make(List<DocxInline> ins, {required bool isFirst, required bool isLast}) => DocxParagraph(
          inlines: label == null ? _soloFormula(ins) : ins,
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
          hanging: label != null ? -props.firstLine : 0,
          skipLineNumbers: props.skipLineNumbers,
          labelStyle: isFirst ? labelStyle : null,
          labelImage: isFirst ? labelImage : null,
          labelAlign: level?.align ?? DocxAlign.left,
          labelSuffix: level?.suffix ?? 'tab',
          dropLines: props.dropLines,
          dropMargin: props.dropMargin,
          dropGap: props.dropGap,
          baseStyle: base.toStyle(),
          shadingColor: props.shading,
          borderTop: isFirst ? props.borderTop : null,
          borderBottom: isLast ? props.borderBottom : null,
          borderLeft: props.borderLeft,
          borderRight: props.borderRight,
          keepNext: isLast && props.keepNext,
          keepLines: props.keepLines,
          widowControl: props.widowControl,
          frame: props.frame,
        );
    for (final i in inlines) {
      if (i is DocxInlineBreak) {
        if (part.isNotEmpty) out.add(make(part, isFirst: firstPart, isLast: false));
        out.add(DocxPageBreak(column: i.column));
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
    final levels = _levelsOf(numId)!;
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
      if (t.isEmpty) return '•';
      if (lvl.symbolFont == 'symbol') return DocxSymbol.fromSymbolFont(t.codeUnitAt(0));
      return t;
    }
    if (lvl.format == 'none') return '';
    return lvl.text.replaceAllMapped(RegExp(r'%(\d)'), (m) {
      final i = int.parse(m.group(1)!) - 1;
      final l = levels[i];
      final v = counters[i] == 0 ? (l?.start ?? 1) : counters[i];
      return _format(v, lvl.legal ? 'decimal' : l?.format ?? 'decimal');
    });
  }

  static String _format(int v, String fmt) => switch (fmt) {
        'lowerLetter' => _letters(v).toLowerCase(),
        'upperLetter' => _letters(v),
        'lowerRoman' => _roman(v).toLowerCase(),
        'upperRoman' => _roman(v),
        'decimalZero' => v < 10 ? '0$v' : '$v',
        'none' => '',
        _ => '$v',
      };

  static String _letters(int v) {
    var s = '';
    while (v > 0) {
      // Setelah Z: AA, BB, CC, bukan AA, AB, AC.
      v--;
      s = String.fromCharCode(65 + v % 26) * (v ~/ 26 + 1);
      v = 0;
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
        case 'oMath':
          out.add(_formula(e, base));
        case 'oMathPara':
          out.addAll(_formulas(e, base));
        case 'hyperlink' || 'ins' || 'moveTo' || 'smartTag' || 'fldSimple' || 'customXml' || 'dir' || 'bdo':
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

  DocxRunStyle _runStyle(XmlElement? r, _RunProps base) => _runProps(r, base).toStyle();

  _RunProps _runProps(XmlElement? r, _RunProps base) {
    final rPr = _child(r, 'rPr');
    final props = base.copy();
    final rStyle = _attr(_child(rPr, 'rStyle'), 'val');
    for (final s in _chain(rStyle)) {
      props.apply(s.rPr, this);
    }
    props.apply(rPr, this);
    return props;
  }

  void _run(XmlElement r, _RunProps base, List<DocxInline> out) {
    final props = _runProps(r, base);
    // Teks tersembunyi tidak ikut tercetak; kode field di dalamnya tetap dibaca.
    if (props.hidden && !r.childElements.any((c) => c.name.local == 'fldChar' || c.name.local == 'instrText')) return;
    final style = props.toStyle();
    final buf = StringBuffer();
    void flush() {
      if (buf.isEmpty) return;
      final text = buf.toString();
      buf.clear();
      if (!props.smallCaps || props.caps) {
        out.add(DocxText(text, style));
        return;
      }
      // Kapital kecil: huruf kecil dan spasi tampil sebagai kapital berukuran 80%.
      final small = (props.copy()..size = props.smallSize).toStyle();
      for (final m in RegExp(r'[\p{Ll} ]+|[^\p{Ll} ]+', unicode: true).allMatches(text)) {
        final part = m[0]!, up = part.toUpperCase();
        out.add(DocxText(up, up != part || part.trim().isEmpty ? small : style));
      }
    }

    void handle(XmlElement c) {
      final name = c.name.local;
      if (name == 'AlternateContent') {
        // Pilihan baru (wps/wpg) dulu; versi lama (VML) bila tidak terbaca.
        flush();
        int made() => out.length + buf.length + (_floats?.length ?? 0);
        final before = made();
        for (final e in _child(c, 'Choice')?.childElements ?? const <XmlElement>[]) {
          handle(e);
        }
        if (made() == before) {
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
          final custom = _customNote;
          if (custom != null && c.innerText.isNotEmpty) {
            _customNote = null;
            _footnoteLabels[custom] = c.innerText;
            out.add(DocxFootnoteRef(custom, style, c.innerText));
            return;
          }
          buf.write(c.innerText);
        case 'tab':
          buf.write('\t');
        case 'br':
          if (_attr(c, 'type') == 'page') {
            flush();
            out.add(const DocxInlineBreak());
          } else if (_attr(c, 'type') == 'column') {
            flush();
            out.add(const DocxInlineBreak(column: true));
          } else {
            buf.write('\n');
          }
        case 'cr':
          buf.write('\n');
        case 'noBreakHyphen':
          buf.write('-');
        case 'footnoteReference':
          final id = _attr(c, 'id');
          if (id == null) return;
          flush();
          final number = _footnoteIds.putIfAbsent(id, () => _footnoteIds.length + 1);
          final custom = _attr(c, 'customMarkFollows');
          if (custom == '1' || custom == 'true') {
            // Tandanya (misalnya "*") ada di teks sesudahnya.
            _customNote = number;
            return;
          }
          final label = _footnoteLabels[number] ??= _format(_footnoteStart + _footnoteCount++, _footnoteFormat);
          out.add(DocxFootnoteRef(number, style, label));
        case 'endnoteReference':
          final id = _attr(c, 'id');
          if (id == null) return;
          final number = _endnoteIds.putIfAbsent(id, () => _endnoteStart + _endnoteIds.length);
          if (_attr(c, 'customMarkFollows') != '1') buf.write(_format(number, _endnoteFormat));
        case 'footnoteRef' || 'endnoteRef':
          buf.write(_noteLabel ?? '');
        case 'sym':
          final code = int.tryParse(_attr(c, 'char') ?? '', radix: 16) ?? 0x2022;
          final font = _attr(c, 'font') ?? '';
          flush();
          if (font.toLowerCase() == 'symbol') {
            out.add(DocxText(DocxSymbol.fromSymbolFont(code), style));
          } else {
            out.add(DocxText(String.fromCharCode(code), (props.copy()..font = font.isEmpty ? props.font : font).toStyle()));
          }
        case 'drawing' || 'pict' || 'object':
          flush();
          final drawn = name == 'drawing' ? _drawing(c) : _vml(c);
          if (drawn == null) {
            final image = name == 'drawing' ? null : _image(c);
            if (image != null) out.add(image);
            return;
          }
          final a = drawn.anchor;
          if (a == null) {
            // Sebaris dengan teks.
            final effect = _child(_child(c, 'inline'), 'effectExtent');
            var above = (_num(effect, 't') ?? 0) / 12700, below = (_num(effect, 'b') ?? 0) / 12700;
            final before = (_num(effect, 'l') ?? 0) / 12700, after = (_num(effect, 'r') ?? 0) / 12700;
            // Untuk SmartArt, Word memakai ruang efek ini hanya sejauh melewati
            // kaki huruf di barisnya.
            if (c.descendantElements.any((d) => d.name.local == 'relIds')) {
              above = 0;
              below = math.max(0, below - 0.262 * base.size);
            }
            final i = drawn.image;
            out.add(i != null
                ? DocxImage(i.bytes, i.width, i.height,
                    spaceTop: above,
                    spaceBottom: below,
                    spaceLeft: before,
                    spaceRight: after,
                    crop: i.crop,
                    opacity: i.opacity)
                : DocxAnchor(null,
                    box: drawn.box, wrap: true, x: 0, y: 0, vFrom: 'line',
                    distTop: above,
                    distBottom: below,
                    distLeft: before,
                    distRight: after));
          } else if (_floats != null) {
            _floats!.add(_float(a));
          } else {
            out.add(a);
          }
      }
    }

    for (final c in r.childElements) {
      handle(c);
    }
    flush();
  }

  DocxImage? _image(XmlElement e, [double? w, double? h]) {
    String? relId;
    XmlElement? crop, blip;
    for (final d in e.descendantElements) {
      final n = d.name.local;
      if (n == 'extent' && w == null) {
        final cx = _num(d, 'cx'), cy = _num(d, 'cy');
        if (cx != null && cy != null) {
          w = cx / 12700;
          h = cy / 12700;
        }
      } else if (n == 'blip') {
        if (blip == null) {
          blip = d;
          relId = _attr(d, 'embed') ?? relId;
        }
      } else if (n == 'srcRect') {
        crop ??= d;
      } else if (n == 'imagedata') {
        if (blip == null) {
          blip = d;
          relId = _attr(d, 'id') ?? relId;
        }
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
    XmlElement? effect(String name) => _child(blip, name);
    String? legacy(String name) => blip?.name.local == 'imagedata' ? _attr(blip, name) : null;
    final target = relId == null ? null : _rels[relId];
    if (target == null) return null;
    final file = _zip.findFile(_resolve(target));
    if (file == null) return null;
    var bytes = Uint8List.fromList(file.content);
    final isPng = bytes.length > 4 && bytes[0] == 0x89 && bytes[1] == 0x50;
    final isJpg = bytes.length > 2 && bytes[0] == 0xFF && bytes[1] == 0xD8;
    // Bagian gambar yang dipotong di Word tidak ikut tampil.
    double side(String k) => ((_num(crop, k) ?? 0) / 100000).clamp(0.0, 0.95).toDouble();
    final cl = side('l'), ct = side('t'), cr = side('r'), cb = side('b');
    final alpha = (_num(effect('alphaModFix'), 'amt') ?? 100000) / 100000;
    if (DocxMetafileWidget.supports(bytes)) {
      if (w == null || h == null || w <= 0 || h <= 0 || cl + cr > 0.98 || ct + cb > 0.98) return null;
      return DocxImage(bytes, w, h, crop: DocxCrop(cl, ct, cr, cb), opacity: alpha);
    }
    img.Image? decoded;
    if (!isPng && !isJpg) {
      // GIF, BMP, TIFF, WebP diubah ke PNG; EMF/WMF dilewati.
      decoded = img.decodeImage(bytes);
      if (decoded == null) return null;
      bytes = Uint8List.fromList(img.encodePng(decoded));
    }
    if (cl + ct + cr + cb > 0.001 && cl + cr < 0.98 && ct + cb < 0.98) {
      decoded ??= img.decodeImage(bytes);
      if (decoded != null) {
        final part = img.copyCrop(decoded,
            x: (decoded.width * cl).round(),
            y: (decoded.height * ct).round(),
            width: math.max(1, (decoded.width * (1 - cl - cr)).round()),
            height: math.max(1, (decoded.height * (1 - ct - cb)).round()));
        decoded = part;
        bytes = Uint8List.fromList(isJpg ? img.encodeJpg(part, quality: 92) : img.encodePng(part));
      }
    }
    // Penyesuaian warna Word: abu-abu, terang, dan kontras.
    final gray = effect('grayscl') != null || legacy('grayscale') == 't' || legacy('grayscale') == 'true';
    double fixed(String? v, double def) => v == null
        ? def
        : v.endsWith('f')
            ? (double.tryParse(v.substring(0, v.length - 1)) ?? def * 65536) / 65536
            : double.tryParse(v) ?? def;
    final lum = effect('lum');
    final bright = (_num(lum, 'bright') ?? 0) / 100000, contrast = (_num(lum, 'contrast') ?? 0) / 100000;
    final gain = lum == null
        ? fixed(legacy('gain'), 1)
        : contrast >= 0.999
            ? 100.0
            : (contrast > 0 ? 1 / (1 - contrast) : 1 + contrast);
    final lift = lum == null ? fixed(legacy('blacklevel'), 0) : bright * (1 + math.min(0, contrast) / 2);
    if (gray || gain != 1 || lift != 0) {
      decoded ??= img.decodeImage(bytes);
      if (decoded != null) {
        final part = decoded.hasPalette ? decoded.convert(numChannels: decoded.numChannels) : decoded;
        num tone(num v) => ((v / 255 - 0.5) * gain + 0.5 + lift).clamp(0.0, 1.0) * 255;
        for (final p in part) {
          if (gray) p.r = p.g = p.b = 0.2126 * p.r + 0.7152 * p.g + 0.0722 * p.b;
          p
            ..r = tone(p.r)
            ..g = tone(p.g)
            ..b = tone(p.b);
        }
        decoded = part;
        bytes = Uint8List.fromList(isJpg ? img.encodeJpg(part, quality: 92) : img.encodePng(part));
      }
    }
    if (w == null || h == null || w <= 0 || h <= 0) {
      decoded ??= img.decodeImage(bytes);
      if (decoded == null) return null;
      w = decoded.width * 0.75;
      h = decoded.height * 0.75;
    }
    return DocxImage(bytes, w, h, opacity: alpha);
  }

}

class _Style {
  final String? basedOn;
  final XmlElement? pPr, rPr, tblPr;
  /// Bagian gaya tabel (baris kepala, selang-seling, ...).
  final List<XmlElement> parts;
  final String? id;
  _Style({this.id, this.basedOn, this.pPr, this.rPr, this.tblPr, this.parts = const []});
}

class _Level {
  final String format, text, symbolFont, suffix;
  final int start;
  final XmlElement? ind, tabs, rPr;
  /// Nomor gambar butirnya.
  final String? picture;
  /// Gaya paragraf yang terhubung dengan tingkat ini.
  final String? style;
  final DocxAlign align;
  /// Semua nomor tingkat di atasnya ditulis dengan angka biasa.
  final bool legal;
  _Level({
    required this.format,
    required this.text,
    required this.start,
    this.ind,
    this.tabs,
    this.rPr,
    this.style,
    this.picture,
    this.align = DocxAlign.left,
    this.suffix = 'tab',
    this.legal = false,
    required this.symbolFont,
  });
}

class _RunProps {
  bool bold = false, italic = false, underline = false, strike = false, caps = false;
  bool smallCaps = false, hidden = false, doubleUnderline = false, doubleStrike = false;
  String? underlineKind;
  DocxBorder? border;
  double raise = 0, stretch = 1;
  /// Garis luar gaya lama, efek lama, lalu garis luar dan isi gaya baru.
  bool hollow = false, filled = true;
  String? effect;
  (int, double)? outline;
  /// Warna latar (shading) teks; stabilo menang atasnya.
  int? shade;
  double size = 10;
  int? color, highlight;
  String font = 'Calibri';
  int vertical = 0;
  double spacing = 0;
  /// Ukuran huruf terkecil (pt) yang pasangan hurufnya dirapatkan; 0 = mati.
  double kern = 0;

  _RunProps copy() => _RunProps()
    ..spacing = spacing
    ..kern = kern
    ..smallCaps = smallCaps
    ..hidden = hidden
    ..doubleUnderline = doubleUnderline
    ..doubleStrike = doubleStrike
    ..underlineKind = underlineKind
    ..border = border
    ..raise = raise
    ..stretch = stretch
    ..hollow = hollow
    ..filled = filled
    ..effect = effect
    ..outline = outline
    ..shade = shade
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

  void apply(XmlElement? rPr, DocxParser parser) {
    if (rPr == null) return;
    for (final e in rPr.childElements) {
      switch (e.name.local) {
        case 'b':
          bold = DocxParser._on(e);
        case 'i':
          italic = DocxParser._on(e);
        case 'u':
          underline = DocxParser._on(e);
          final u = DocxParser._attr(e, 'val') ?? 'single';
          doubleUnderline = underline && (u == 'double' || u == 'wavyDouble');
          underlineKind = !underline
              ? null
              : u.startsWith('wav')
                  ? 'wave'
                  : u.startsWith('dotted')
                      ? 'dotted'
                      : u.startsWith('dash') || u.startsWith('dot')
                          ? 'dash'
                          : u == 'thick'
                              ? 'thick'
                              : null;
        case 'strike' || 'dstrike':
          strike = DocxParser._on(e);
          doubleStrike = strike && e.name.local == 'dstrike';
        case 'bdr':
          final v = DocxParser._attr(e, 'val') ?? 'nil';
          border = v == 'nil' || v == 'none'
              ? null
              : DocxBorder((DocxParser._num(e, 'sz') ?? 4) / 8, DocxParser._num(e, 'space') ?? 0,
                  DocxParser._color(DocxParser._attr(e, 'color')) ?? 0xFF000000);
        case 'caps':
          caps = DocxParser._on(e);
        case 'smallCaps':
          smallCaps = DocxParser._on(e);
        case 'outline':
          hollow = DocxParser._on(e);
        case 'shadow' || 'emboss' || 'imprint' when e.name.namespaceUri?.contains('2010') != true:
          final name = e.name.local;
          if (DocxParser._on(e)) {
            effect = name;
          } else if (effect == name) {
            effect = null;
          }
        case 'textOutline':
          final tone = parser._tone(DocxParser._child(e, 'solidFill'));
          outline = tone == null ? null : (tone.$1, math.max(0.14, (DocxParser._num(e, 'w') ?? 0) / 12700));
        case 'textFill':
          filled = DocxParser._child(e, 'noFill') == null;
          final tone = parser._tone(DocxParser._child(e, 'solidFill')) ??
              parser._tone(DocxParser._child(DocxParser._child(e, 'gradFill'), 'gsLst')?.childElements.firstOrNull);
          if (tone != null) color = tone.$1;
        case 'vanish':
          hidden = DocxParser._on(e);
        case 'position':
          raise = (DocxParser._num(e, 'val') ?? 0) / 2;
        case 'w':
          stretch = ((DocxParser._num(e, 'val') ?? 100) / 100).clamp(0.1, 6).toDouble();
        case 'shd':
          shade = DocxParser._color(DocxParser._attr(e, 'fill'));
        case 'sz':
          final v = DocxParser._num(e, 'val');
          if (v != null && v > 0) size = v / 2;
        case 'color':
          color = DocxParser._color(DocxParser._attr(e, 'val'));
        case 'highlight':
          highlight = _highlight(DocxParser._attr(e, 'val'));
        case 'spacing':
          spacing = (DocxParser._num(e, 'val') ?? 0) / 20;
        case 'kern':
          kern = (DocxParser._num(e, 'val') ?? 0) / 2;
        case 'vertAlign':
          final v = DocxParser._attr(e, 'val');
          vertical = v == 'superscript' ? 1 : (v == 'subscript' ? -1 : 0);
        case 'rFonts':
          final direct = DocxParser._attr(e, 'ascii') ?? DocxParser._attr(e, 'hAnsi');
          final themed = DocxParser._attr(e, 'asciiTheme') ?? DocxParser._attr(e, 'hAnsiTheme');
          if (direct != null) {
            font = direct;
          } else if (themed != null) {
            font = parser._themeFonts[themed.startsWith('major') ? 'major' : 'minor'] ?? font;
          }
      }
    }
  }

  static int? _highlight(String? v) => switch (v) {
        'yellow' => 0xFFFFFF00,
        'green' => 0xFF00FF00,
        'cyan' => 0xFF00FFFF,
        'magenta' => 0xFFFF00FF,
        'lightGray' => 0xFFC0C0C0,
        'darkGray' => 0xFF808080,
        'darkBlue' => 0xFF000080,
        'darkCyan' => 0xFF008080,
        'darkGreen' => 0xFF008000,
        'darkMagenta' => 0xFF800080,
        'darkRed' => 0xFF800000,
        'darkYellow' => 0xFF808000,
        'black' => 0xFF000000,
        'red' => 0xFFFF0000,
        'blue' => 0xFF0000FF,
        _ => null,
      };

  /// Ukuran huruf kapital kecil: 80%, dibulatkan ke setengah poin.
  double get smallSize => (size * 1.6).round() / 2;

  DocxRunStyle toStyle() {
    final f = font.toLowerCase();
    final kind = RegExp(r'courier|consolas|mono|lucida console').hasMatch(f)
        ? DocxFontKind.mono
        : !RegExp(r'sans|gothic').hasMatch(f) &&
                RegExp(r'times|cambria|georgia|garamond|book antiqua|palatino|bookman|constantia|serif|caladea|century')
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
      highlight: highlight ?? shade,
      font: kind,
      family: font,
      vertical: vertical,
      caps: caps,
      spacing: spacing,
      kerning: kern > 0 && size >= kern,
      doubleUnderline: doubleUnderline,
      doubleStrike: doubleStrike,
      underlineKind: underlineKind,
      border: border,
      raise: raise,
      stretch: stretch,
      effect: effect,
      outline: outline ?? (hollow ? (color ?? 0xFF000000, 0.35) : null),
      filled: filled && !hollow,
    );
  }
}

class _ParaProps {
  DocxAlign align = DocxAlign.left;
  double before = 0, after = 0, lineFactor = 1;
  double? lineExact;
  bool lineAtLeast = false;
  double left = 0, right = 0, firstLine = 0;
  /// Indentasi sebelum daftar bernomor mengubahnya.
  (double, double, List<DocxTabStop>)? beforeNumber;
  int dropLines = 0;
  bool skipLineNumbers = false;
  bool dropMargin = false;
  double dropGap = 0;
  bool pageBreakBefore = false, contextual = false;
  String? numId;
  int ilvl = 0;
  int? shading;
  List<DocxTabStop> tabs = const [];
  DocxBorder? borderTop, borderBottom, borderLeft, borderRight;
  bool keepNext = false, keepLines = false, widowControl = true, frame = false;

  _ParaProps copy() => _ParaProps()
    ..frame = frame
    ..borderTop = borderTop
    ..borderBottom = borderBottom
    ..borderLeft = borderLeft
    ..borderRight = borderRight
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
    ..beforeNumber = beforeNumber
    ..dropLines = dropLines
    ..skipLineNumbers = skipLineNumbers
    ..dropMargin = dropMargin
    ..dropGap = dropGap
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
          indent(e);
        case 'numPr':
          final id = DocxParser._attr(DocxParser._child(e, 'numId'), 'val');
          if (id != null) numId = id;
          ilvl = int.tryParse(DocxParser._attr(DocxParser._child(e, 'ilvl'), 'val') ?? '') ?? ilvl;
        case 'pageBreakBefore':
          pageBreakBefore = DocxParser._on(e);
        case 'framePr':
          frame = true;
          final drop = DocxParser._attr(e, 'dropCap');
          if (drop == 'drop' || drop == 'margin') {
            dropLines = (DocxParser._num(e, 'lines') ?? 3).toInt().clamp(1, 10);
            dropMargin = drop == 'margin';
            dropGap = (DocxParser._num(e, 'hSpace') ?? 0) / 20;
          }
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
          borderLeft = border('left');
          borderRight = border('right');
        case 'suppressLineNumbers':
          skipLineNumbers = DocxParser._on(e);
        case 'contextualSpacing':
          contextual = DocxParser._on(e);
        case 'shd':
          shading = _TableParser._shade(e);
        case 'tabs':
          tabStops(e);
      }
    }
  }

  void indent(XmlElement? e) {
    final l = DocxParser._num(e, 'left') ?? DocxParser._num(e, 'start');
    final r = DocxParser._num(e, 'right') ?? DocxParser._num(e, 'end');
    final f = DocxParser._num(e, 'firstLine'), h = DocxParser._num(e, 'hanging');
    if (l != null) left = l / 20;
    if (r != null) right = r / 20;
    if (f != null) firstLine = f / 20;
    if (h != null) firstLine = -h / 20;
  }

  void tabStops(XmlElement e) {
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
              switch (val) {
                'right' || 'end' => DocxTabAlign.right,
                'center' => DocxTabAlign.center,
                'decimal' => DocxTabAlign.decimal,
                _ => DocxTabAlign.left,
              },
              leader,
            ));
          }
          list.sort((a, b) => a.pos.compareTo(b.pos));
          tabs = list;
  }
}
