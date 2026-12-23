part of 'docx_parser.dart';

/// Garis yang sengaja dihilangkan (nil), berbeda dari tidak ditulis (null).
const _noBorder = DocxBorder(0, 0);

/// Membaca tabel: garis, warna, sel gabung, dan gaya tabel Word.
extension _TableParser on DocxParser {
  static const _child = DocxParser._child, _kids = DocxParser._kids, _attr = DocxParser._attr, _num = DocxParser._num;

  static DocxBorder? _edge(XmlElement? borders, String side, [String? other]) {
    final b = _child(borders, side) ?? (other == null ? null : _child(borders, other));
    if (b == null) return null;
    final v = _attr(b, 'val');
    if (v == null || v == 'nil' || v == 'none') return _noBorder;
    final sz = (_num(b, 'sz') ?? 4) / 8;
    return DocxBorder(v == 'double' ? sz * 3 : (sz < 0.25 ? 0.25 : sz), 0, DocxParser._color(_attr(b, 'color')) ?? 0xFF000000);
  }

  /// Isi sel. Paragraf kosong wajib di bawah tabel bersarang tidak memakan
  /// tempat di Word.
  List<DocxBlock> _cellBlocks(XmlElement tc, String? style) {
    final out = _blocks(tc, style);
    if (out.length > 1 && out[out.length - 2] is DocxTable) {
      final last = out.last;
      if (last is DocxParagraph && last.inlines.isEmpty && last.listLabel == null) out.removeLast();
    }
    return out;
  }

  DocxTable _table(XmlElement t) {
    final tblPr = _child(t, 'tblPr');
    final styleId = _attr(_child(tblPr, 'tblStyle'), 'val') ?? _defTableStyle;
    final chain = _chain(styleId);
    final grid = [
      for (final g in _kids(_child(t, 'tblGrid'), 'gridCol')) (_num(g, 'w') ?? 0) / 20,
    ];

    // Garis dan jarak isi: gaya tabel dulu, lalu tabelnya sendiri.
    const sides = ['top', 'left', 'bottom', 'right', 'insideH', 'insideV'];
    const aliases = {'left': 'start', 'right': 'end'};
    final edges = <String, DocxBorder>{};
    final pads = <String, double>{'left': 5.4, 'right': 5.4, 'top': 0, 'bottom': 0};
    void readPads(XmlElement? mar, Map<String, double> into) {
      for (final side in const ['left', 'right', 'top', 'bottom']) {
        final w = _num(_child(mar, side) ?? _child(mar, aliases[side] ?? side), 'w');
        if (w != null) into[side] = w / 20;
      }
    }

    for (final pr in [for (final s in chain) s.tblPr, tblPr]) {
      final b = _child(pr, 'tblBorders');
      for (final side in sides) {
        final e = _edge(b, side, aliases[side]);
        if (e != null) edges[side] = e;
      }
      readPads(_child(pr, 'tblCellMar'), pads);
    }

    // Bagian gaya yang aktif (baris kepala, kolom pertama, selang-seling).
    final look = _child(tblPr, 'tblLook');
    final bits = int.tryParse(_attr(look, 'val') ?? '', radix: 16) ?? 0x04A0;
    bool flag(String name, int bit, {bool invert = false}) {
      final v = _attr(look, name);
      final on = v == null ? bits & bit != 0 : (v == '1' || v == 'true');
      return invert ? !on : on;
    }

    final firstRow = flag('firstRow', 0x20), lastRow = flag('lastRow', 0x40);
    final firstCol = flag('firstColumn', 0x80), lastCol = flag('lastColumn', 0x100);
    final bandH = flag('noHBand', 0x200, invert: true), bandV = flag('noVBand', 0x400, invert: true);
    var rowBand = 1, colBand = 1;
    for (final s in chain) {
      rowBand = _num(_child(s.tblPr, 'tblStyleRowBandSize'), 'val')?.toInt() ?? rowBand;
      colBand = _num(_child(s.tblPr, 'tblStyleColBandSize'), 'val')?.toInt() ?? colBand;
    }
    final parts = <String, List<XmlElement>>{};
    for (final s in chain) {
      for (final p in s.parts) {
        (parts[_attr(p, 'type') ?? ''] ??= []).add(p);
      }
    }

    final trs = _rowsOf(t);
    var spacing = 0.0;
    for (final pr in [for (final s in chain) s.tblPr, tblPr, if (trs.isNotEmpty) _child(trs.first, 'trPr')]) {
      spacing = switch (_num(_child(pr, 'tblCellSpacing'), 'w')) { final w? => w / 20, _ => spacing };
    }
    final cols = trs.fold<int>(grid.length, (m, tr) {
      var c = _num(_child(_child(tr, 'trPr'), 'gridBefore'), 'val')?.toInt() ?? 0;
      for (final tc in _cellsOf(tr)) {
        c += _num(_child(_child(tc, 'tcPr'), 'gridSpan'), 'val')?.toInt() ?? 1;
      }
      return c > m ? c : m;
    });

    final rows = <DocxRow>[];
    // Garis tiap sel sebelum diadu dengan tetangganya, menurut kolom awalnya.
    final edgesOf = <List<(int, int, Map<String, DocxBorder?>, Set<String>)>>[];
    for (final (r, tr) in trs.indexed) {
      final trPr = _child(tr, 'trPr');
      final skip = _num(_child(trPr, 'gridBefore'), 'val')?.toInt() ?? 0;
      final cells = <DocxCell>[];
      final cellEdges = <(int, int, Map<String, DocxBorder?>, Set<String>)>[];
      var col = skip;
      for (final tc in _cellsOf(tr)) {
        final tcPr = _child(tc, 'tcPr');
        final span = _num(_child(tcPr, 'gridSpan'), 'val')?.toInt() ?? 1;
        final top = r == 0, bottom = r == trs.length - 1;
        final left = col == 0, right = col + span >= cols;
        final body = r - (firstRow ? 1 : 0), bodyCol = col - (firstCol ? 1 : 0);
        // Urutan: yang belakang menimpa yang depan.
        final active = <(String, bool)>[
          ('wholeTable', true),
          if (bandV && bodyCol >= 0) (bodyCol ~/ colBand % 2 == 0 ? 'band1Vert' : 'band2Vert', false),
          if (bandH && body >= 0) (body ~/ rowBand % 2 == 0 ? 'band1Horz' : 'band2Horz', true),
          if (firstCol && left) ('firstCol', false),
          if (lastCol && right) ('lastCol', false),
          if (firstRow && top) ('firstRow', true),
          if (lastRow && bottom) ('lastRow', true),
          if (firstRow && firstCol && top && left) ('nwCell', false),
          if (firstRow && lastCol && top && right) ('neCell', false),
          if (lastRow && firstCol && bottom && left) ('swCell', false),
          if (lastRow && lastCol && bottom && right) ('seCell', false),
        ].where((a) => parts.containsKey(a.$1)).toList();

        final box = <String, DocxBorder?>{
          // Sel yang berjarak tidak menyentuh bingkai tabel.
          'top': edges[top && spacing <= 0 ? 'top' : 'insideH'],
          'bottom': edges[bottom && spacing <= 0 ? 'bottom' : 'insideH'],
          'left': edges[left && spacing <= 0 ? 'left' : 'insideV'],
          'right': edges[right && spacing <= 0 ? 'right' : 'insideV'],
        };
        final own = <String>{};
        var fill = null as int?;
        final pad = Map.of(pads);
        var vAlign = null as String?, turn = null as String?;
        DocxBorder? slashDown, slashUp;
        void apply(XmlElement? pr, {bool? row}) {
          if (pr == null) return;
          final shd = _child(pr, 'shd');
          if (shd != null) fill = _shade(shd);
          readPads(_child(pr, 'tcMar'), pad);
          vAlign = _attr(_child(pr, 'vAlign'), 'val') ?? vAlign;
          turn = _attr(_child(pr, 'textDirection'), 'val') ?? turn;
          final b = _child(pr, 'tcBorders');
          if (b == null) return;
          slashDown = _edge(b, 'tl2br') ?? slashDown;
          slashUp = _edge(b, 'tr2bl') ?? slashUp;
          // Untuk bagian selebar tabel, garis kiri/kanannya hanya di tepi.
          final names = {
            'top': row == false && !top ? 'insideH' : 'top',
            'bottom': row == false && !bottom ? 'insideH' : 'bottom',
            'left': row == true && !left ? 'insideV' : 'left',
            'right': row == true && !right ? 'insideV' : 'right',
          };
          for (final MapEntry(key: side, value: name) in names.entries) {
            final e = _edge(b, name, aliases[name]);
            if (e == null) continue;
            box[side] = e;
            own.add(side);
          }
        }

        var cellStyle = styleId;
        for (final (name, isRow) in active) {
          for (final p in parts[name]!) {
            apply(_child(p, 'tcPr'), row: isRow);
          }
          // Huruf dan paragraf bagian ini diwariskan lewat gaya buatan.
          final id = '$cellStyle\u0001$name';
          if (!_styles.containsKey(id)) {
            String? base = cellStyle;
            for (final (k, p) in parts[name]!.indexed) {
              final step = k == parts[name]!.length - 1 ? id : '$id\u0001$k';
              _styles[step] = _Style(basedOn: base, pPr: _child(p, 'pPr'), rPr: _child(p, 'rPr'));
              base = step;
            }
          }
          cellStyle = id;
        }
        apply(tcPr);

        final vMerge = _child(tcPr, 'vMerge');
        final restart = vMerge != null && _attr(vMerge, 'val') == 'restart';
        cells.add(DocxCell(
          span: span,
          mergedContinue: vMerge != null && !restart,
          mergedStart: restart,
          blocks: _cellBlocks(tc, cellStyle),
          fill: fill,
          vAlign: switch (vAlign) {
            'center' => DocxVAlign.center,
            'bottom' => DocxVAlign.bottom,
            _ => DocxVAlign.top,
          },
          turn: switch (turn) { 'btLr' => 1, 'tbRl' || 'tbRlV' || 'tbLrV' || 'rl' || 'lr' => -1, _ => 0 },
          slashDown: _visible(slashDown),
          slashUp: _visible(slashUp),
          padLeft: pad['left']!,
          padTop: pad['top']!,
          padRight: pad['right']!,
          padBottom: pad['bottom']!,
        ));
        cellEdges.add((col, span, box, own));
        col += span;
      }
      edgesOf.add(cellEdges);
      final h = _child(trPr, 'trHeight');
      rows.add(DocxRow(
        cells,
        height: switch (_num(h, 'val')) { final v? when v > 0 => v / 20, _ => null },
        exact: _attr(h, 'hRule') == 'exact',
        header: DocxParser._on(_child(trPr, 'tblHeader')),
        cantSplit: DocxParser._on(_child(trPr, 'cantSplit')),
        skip: skip,
      ));
    }

    if (spacing <= 0) _settle(edgesOf);
    for (final (r, row) in rows.indexed) {
      for (final (c, cell) in row.cells.indexed) {
        final box = edgesOf[r][c].$3;
        row.cells[c] = cell.withBorders(
          top: _visible(box['top']),
          left: _visible(box['left']),
          bottom: _visible(box['bottom']),
          right: _visible(box['right']),
        );
      }
    }

    var g = grid;
    if (g.length < cols || g.every((w) => w <= 0)) g = List.filled(cols == 0 ? 1 : cols, 0);
    final indent = (_num(_child(tblPr, 'tblInd'), 'w') ?? 0) / 20;
    DocxTable make(DocxAnchor? float) => DocxTable(
      spacing: spacing,
      frameTop: spacing > 0 ? _visible(edges['top']) : null,
      frameLeft: spacing > 0 ? _visible(edges['left']) : null,
      frameBottom: spacing > 0 ? _visible(edges['bottom']) : null,
      frameRight: spacing > 0 ? _visible(edges['right']) : null,
      float: float,
      grid: g,
      rows: rows,
      borders: rows.any((r) => r.cells.any((c) =>
          c.borderTop != null || c.borderBottom != null || c.borderLeft != null || c.borderRight != null)),
      // Sebelum Word 2013, teks sel (bukan garisnya) yang sejajar margin.
      indent: _compat < 15 ? indent - pads['left']! : indent,
      align: switch (_attr(_child(tblPr, 'jc'), 'val')) {
        'center' => DocxAlign.center,
        'right' || 'end' => DocxAlign.right,
        _ => DocxAlign.left,
      },
    );
    final table = make(null);
    final pos = _child(tblPr, 'tblpPr');
    if (pos == null) return table;
    double at(String name) => (_num(pos, name) ?? 0) / 20;
    String area(String name, String def) =>
        switch (_attr(pos, name)) { 'text' => def, final v? => v, _ => def };
    final hAlign = _attr(pos, 'tblpXSpec'), vAlign = _attr(pos, 'tblpYSpec');
    return make(DocxAnchor(
      null,
      table: table,
      wrap: true,
      hFrom: area('horzAnchor', 'column'),
      vFrom: _attr(pos, 'vertAnchor') == null ? 'margin' : area('vertAnchor', 'paragraph'),
      hAlign: hAlign == 'inside' ? 'left' : hAlign,
      vAlign: vAlign == 'inline' || vAlign == 'inside' ? 'top' : vAlign,
      x: hAlign == null ? at('tblpX') : null,
      y: vAlign == null ? at('tblpY') : null,
      distLeft: at('leftFromText'),
      distRight: at('rightFromText'),
      distTop: at('topFromText'),
      distBottom: at('bottomFromText'),
    ));
  }

  /// Dua sel bertetangga berbagi satu garis. Garis yang ditulis di selnya
  /// menang atas garis umum tabel; bila setara, yang lebih tebal menang.
  static void _settle(List<List<(int, int, Map<String, DocxBorder?>, Set<String>)>> rows) {
    DocxBorder? pick(DocxBorder? a, bool ownA, DocxBorder? b, bool ownB) {
      if (ownA != ownB) return ownA ? a : b;
      return (b?.width ?? 0) > (a?.width ?? 0) ? b : a;
    }

    for (final (r, row) in rows.indexed) {
      for (var c = 1; c < row.length; c++) {
        final a = row[c - 1], b = row[c];
        a.$3['right'] = b.$3['left'] = pick(a.$3['right'], a.$4.contains('right'), b.$3['left'], b.$4.contains('left'));
      }
      if (r == 0) continue;
      final settled = <(Map<String, DocxBorder?>, DocxBorder?)>[];
      for (final cell in row) {
        for (final up in rows[r - 1]) {
          if (up.$1 > cell.$1 || up.$1 + up.$2 <= cell.$1) continue;
          final e = pick(up.$3['bottom'], up.$4.contains('bottom'), cell.$3['top'], cell.$4.contains('top'));
          settled.add((up.$3, e));
          cell.$3['top'] = e;
        }
      }
      for (final (box, e) in settled) {
        box['bottom'] = e;
      }
    }
  }

  static DocxBorder? _visible(DocxBorder? b) => b == null || b.width <= 0 ? null : b;

  /// Warna latar, termasuk pola arsiran (pct25 dan sejenisnya).
  static int? _shade(XmlElement shd) {
    final fill = DocxParser._color(_attr(shd, 'fill'));
    final v = _attr(shd, 'val') ?? '';
    final ink = DocxParser._color(_attr(shd, 'color')) ?? 0xFF000000;
    if (v == 'solid') return ink;
    final pct = v.startsWith('pct') ? double.tryParse(v.substring(3)) : null;
    if (pct == null) return fill;
    final back = fill ?? 0xFFFFFFFF;
    int mix(int shift) =>
        (((ink >> shift) & 0xFF) * pct / 100 + ((back >> shift) & 0xFF) * (1 - pct / 100)).round() << shift;
    return 0xFF000000 | mix(16) | mix(8) | mix(0);
  }

  /// Baris tabel, termasuk yang dibungkus kontrol isi (w:sdt).
  static List<XmlElement> _rowsOf(XmlElement t) => _unwrap(t, 'tr');
  static List<XmlElement> _cellsOf(XmlElement tr) => _unwrap(tr, 'tc');
  static List<XmlElement> _unwrap(XmlElement e, String name) => [
        for (final c in e.childElements)
          if (c.name.local == name)
            c
          else if (c.name.local == 'sdt')
            ...?switch (_child(c, 'sdtContent')) { final s? => _unwrap(s, name), _ => null }
          else if (c.name.local == 'customXml' || c.name.local == 'ins')
            ..._unwrap(c, name),
      ];
}
