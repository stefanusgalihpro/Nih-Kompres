part of 'docx_parser.dart';

/// Membaca rumus matematika (OMML).
extension _MathParser on DocxParser {
  static const _child = DocxParser._child, _kids = DocxParser._kids, _attr = DocxParser._attr;

  /// Rumus di dalam baris teks.
  DocxMath _formula(XmlElement e, _RunProps base, {bool display = false, DocxAlign align = DocxAlign.center}) {
    final run = e.descendantElements.where((d) => d.name.local == 'r').firstOrNull;
    final props = base.copy();
    final rPr = _kids(run, 'rPr').where((p) => p.name.prefix != 'm').firstOrNull;
    props.apply(rPr, _themeFonts);
    props.font = 'Cambria Math';
    return DocxMath(_mathRow(e), props.toStyle(), display: display, align: align);
  }

  /// Rumus yang berdiri sendiri: satu entri per persamaan.
  List<DocxMath> _formulas(XmlElement para, _RunProps base) {
    final align = switch (_attr(_child(_child(para, 'oMathParaPr'), 'jc'), 'val')) {
      'left' => DocxAlign.left,
      'right' => DocxAlign.right,
      _ => DocxAlign.center,
    };
    return [for (final m in _kids(para, 'oMath')) _formula(m, base, display: true, align: align)];
  }

  /// Rumus sebaris yang sendirian di paragrafnya disusun Word seperti rumus yang
  /// berdiri sendiri.
  List<DocxInline> _soloFormula(List<DocxInline> inlines) {
    if (!inlines.any((i) => i is DocxMath)) return inlines;
    if (!inlines.every((i) => i is DocxMath || i is DocxAnchor || (i is DocxText && i.text.trim().isEmpty))) return inlines;
    return [
      for (final i in inlines)
        if (i is DocxMath) DocxMath(i.node, i.style, display: true, align: i.align) else i,
    ];
  }

  MathNode _mathRow(XmlElement? e) {
    final out = <MathNode>[...?e?.childElements.map(_mathNode).nonNulls];
    return out.length == 1 ? out.first : MathRow(out);
  }

  static bool _mOn(XmlElement? pr, String name) {
    final c = _child(pr, name);
    return c != null && !const {'0', 'off', 'false'}.contains(_attr(c, 'val'));
  }

  MathNode? _mathNode(XmlElement e) {
    final name = e.name.local;
    final pr = _child(e, '${name}Pr');
    String? val(String k) => _attr(_child(pr, k), 'val');
    int sign(String? s, int def) => s == null || s.isEmpty ? def : s.runes.first;
    MathNode part(String k) => _mathRow(_child(e, k));
    MathNode? visible(String k, String hide) => _mOn(pr, hide) ? null : part(k);
    switch (name) {
      case 'r':
        final text = _kids(e, 't').map((t) => t.innerText).join();
        if (text.isEmpty) return null;
        final m = _kids(e, 'rPr').where((p) => p.name.prefix == 'm').firstOrNull;
        final sty = _attr(_child(m, 'sty'), 'val') ?? 'i', script = _attr(_child(m, 'scr'), 'val');
        final normal = _mOn(m, 'nor');
        return MathText(text,
            italic: !normal && script != 'double-struck' && (sty == 'i' || sty == 'bi'),
            bold: sty == 'b' || sty == 'bi' || script == 'double-struck',
            normal: normal);
      case 'f':
        return MathFraction(part('num'), part('den'), val('type') ?? 'bar');
      case 'sSup':
        return MathScript(part('e'), sup: part('sup'));
      case 'sSub':
        return MathScript(part('e'), sub: part('sub'));
      case 'sSubSup' || 'sPre':
        return MathScript(part('e'), sub: part('sub'), sup: part('sup'), before: name == 'sPre');
      case 'rad':
        return MathRadical(part('e'), visible('deg', 'degHide'));
      case 'nary':
        final limits = val('limLoc');
        return MathNary(sign(val('chr'), 0x222B), part('e'),
            sub: visible('sub', 'subHide'), sup: visible('sup', 'supHide'), stacked: limits == null ? null : limits == 'undOvr');
      case 'd':
        return MathDelimiter([for (final x in _kids(e, 'e')) _mathRow(x)],
            begin: val('begChr') ?? '(', end: val('endChr') ?? ')', separator: val('sepChr') ?? '|');
      case 'm':
        final align = <String>[];
        for (final c in _kids(_child(pr, 'mcs'), 'mc')) {
          final p = _child(c, 'mcPr');
          final n = int.tryParse(_attr(_child(p, 'count'), 'val') ?? '') ?? 1;
          align.addAll(List.filled(n.clamp(1, 64), _attr(_child(p, 'mcJc'), 'val') ?? 'center'));
        }
        return MathMatrix([
          for (final r in _kids(e, 'mr')) [for (final c in _kids(r, 'e')) _mathRow(c)],
        ], align: align);
      case 'eqArr':
        return MathMatrix([for (final r in _kids(e, 'e')) _splitAt(_mathRow(r), '&')], equations: true);
      case 'limLow' || 'limUpp':
        return MathLimit(part('e'), part('lim'), upper: name == 'limUpp');
      case 'func':
        return MathFunction(part('fName'), part('e'));
      case 'bar':
        return MathAccent(part('e'), 0, below: val('pos') != 'top');
      case 'acc':
        return MathAccent(part('e'), sign(val('chr'), 0x302));
      case 'groupChr':
        return MathAccent(part('e'), sign(val('chr'), 0x23DF), below: val('pos') != 'top', stretch: true);
      case 'borderBox':
        return MathBoxed(part('e'));
      case 'phant':
        return _mOn(pr, 'show') || _child(pr, 'show') == null ? part('e') : null;
      case final n when n.endsWith('Pr') || n == 'del' || n == 'moveFrom' || n.startsWith('bookmark'):
        return null;
      default:
        return e.childElements.isEmpty ? null : _mathRow(e);
    }
  }

  /// Memecah baris persamaan di tanda perataan "&".
  static List<MathNode> _splitAt(MathNode row, String mark) {
    final out = <List<MathNode>>[[]];
    for (final n in row is MathRow ? row.items : [row]) {
      if (n is! MathText || !n.text.contains(mark)) {
        out.last.add(n);
        continue;
      }
      for (final (i, s) in n.text.split(mark).indexed) {
        if (i > 0) out.add([]);
        if (s.isNotEmpty) out.last.add(MathText(s, italic: n.italic, bold: n.bold, normal: n.normal));
      }
    }
    return [for (final o in out) o.length == 1 ? o.first : MathRow(o)];
  }
}
