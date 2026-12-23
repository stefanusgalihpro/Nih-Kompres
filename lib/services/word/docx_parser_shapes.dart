part of 'docx_parser.dart';

/// Letak dan bungkus teks sebuah gambar/bentuk mengambang.
typedef _Drawn = ({DocxImage? image, DocxTextBox? box, DocxAnchor? anchor});

/// Membaca gambar, bentuk, WordArt, tanda air, dan grafik (DrawingML dan VML).
extension _ShapeParser on DocxParser {
  static const _child = DocxParser._child, _kids = DocxParser._kids, _attr = DocxParser._attr, _num = DocxParser._num;
  static XmlElement? _deep(XmlElement? e, String local) =>
      e?.descendantElements.where((d) => d.name.local == local).firstOrNull;
  static double _emu(XmlElement? e, String k, [double def = 0]) => (_num(e, k) ?? def) / 12700;

  // ---------- Warna ----------

  /// Warna DrawingML di dalam [parent] beserta kepekatannya.
  (int, double)? _tone(XmlElement? parent, [int? placeholder]) {
    if (parent == null) return null;
    for (final c in parent.childElements) {
      final v = _attr(c, 'val');
      int? base = switch (c.name.local) {
        'srgbClr' => DocxParser._color(v),
        'sysClr' => DocxParser._color(_attr(c, 'lastClr')) ?? (v == 'window' ? 0xFFFFFFFF : 0xFF000000),
        'schemeClr' => v == 'phClr' ? placeholder : _scheme(v ?? ''),
        'scrgbClr' => 0xFF000000 |
            (((_num(c, 'r') ?? 0) / 100000 * 255).round().clamp(0, 255) << 16) |
            (((_num(c, 'g') ?? 0) / 100000 * 255).round().clamp(0, 255) << 8) |
            ((_num(c, 'b') ?? 0) / 100000 * 255).round().clamp(0, 255),
        'prstClr' => _named[v?.toLowerCase()] ?? 0xFF000000,
        _ => null,
      };
      if (base == null) continue;
      var alpha = 1.0;
      for (final m in c.childElements) {
        final k = (_num(m, 'val') ?? 100000) / 100000;
        switch (m.name.local) {
          case 'alpha':
            alpha = k;
          case 'lumMod':
            base = _hsl(base!, (h, s, l) => (h, s, l * k));
          case 'lumOff':
            base = _hsl(base!, (h, s, l) => (h, s, l + k));
          case 'hueOff':
            base = _hsl(base!, (h, s, l) => ((h + (_num(m, 'val') ?? 0) / 3600000) % 6, s, l));
          case 'satOff':
            base = _hsl(base!, (h, s, l) => (h, s + k, l));
          case 'alphaOff':
            alpha = (alpha + k).clamp(0.0, 1.0);
          case 'satMod':
            base = _hsl(base!, (h, s, l) => (h, s * k, l));
          case 'shade':
            base = _linear(base!, (x) => x * k);
          case 'tint':
            base = _linear(base!, (x) => x * k + 1 - k);
        }
      }
      return (base!, alpha);
    }
    return null;
  }

  int? _scheme(String name) => _themeColors[const {
        'tx1': 'dk1',
        'bg1': 'lt1',
        'tx2': 'dk2',
        'bg2': 'lt2',
      }[name] ??
      name];

  static int _linear(int c, double Function(double) f) {
    int ch(int shift) {
      final v = ((c >> shift) & 0xFF) / 255;
      final lin = v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
      final o = f(lin).clamp(0.0, 1.0);
      final s = o <= 0.0031308 ? o * 12.92 : 1.055 * math.pow(o, 1 / 2.4) - 0.055;
      return (s * 255).round().clamp(0, 255) << shift;
    }

    return 0xFF000000 | ch(16) | ch(8) | ch(0);
  }

  static int _hsl(int c, (double, double, double) Function(double, double, double) f) {
    final r = ((c >> 16) & 0xFF) / 255, g = ((c >> 8) & 0xFF) / 255, b = (c & 0xFF) / 255;
    final hi = math.max(r, math.max(g, b)), lo = math.min(r, math.min(g, b)), d = hi - lo;
    var h = 0.0, l = (hi + lo) / 2;
    var s = d == 0 ? 0.0 : d / (1 - (2 * l - 1).abs());
    if (d > 0) {
      h = hi == r ? ((g - b) / d) % 6 : (hi == g ? (b - r) / d + 2 : (r - g) / d + 4);
    }
    (h, s, l) = f(h, s, l);
    s = s.clamp(0.0, 1.0);
    l = l.clamp(0.0, 1.0);
    final ch = (1 - (2 * l - 1).abs()) * s, x = ch * (1 - (h % 2 - 1).abs()), m = l - ch / 2;
    final (rr, gg, bb) = switch (h.floor()) {
      0 => (ch, x, 0.0),
      1 => (x, ch, 0.0),
      2 => (0.0, ch, x),
      3 => (0.0, x, ch),
      4 => (x, 0.0, ch),
      _ => (ch, 0.0, x),
    };
    int q(double v) => ((v + m) * 255).round().clamp(0, 255);
    return 0xFF000000 | q(rr) << 16 | q(gg) << 8 | q(bb);
  }

  static const _named = {
    'white': 0xFFFFFFFF, 'black': 0xFF000000, 'red': 0xFFFF0000, 'green': 0xFF008000, 'blue': 0xFF0000FF, //
    'yellow': 0xFFFFFF00, 'silver': 0xFFC0C0C0, 'gray': 0xFF808080, 'maroon': 0xFF800000, 'olive': 0xFF808000,
    'lime': 0xFF00FF00, 'aqua': 0xFF00FFFF, 'teal': 0xFF008080, 'navy': 0xFF000080, 'fuchsia': 0xFFFF00FF,
    'purple': 0xFF800080, 'orange': 0xFFFFA500,
  };

  /// Warna VML: nama, #rgb, atau #rrggbb, bisa diikuti indeks "[123]".
  static int? _vmlColor(String? v) {
    if (v == null) return null;
    final s = v.split(' ').first.toLowerCase();
    if (!s.startsWith('#')) return _named[s];
    var hex = s.substring(1);
    if (hex.length == 3) hex = hex.split('').map((c) => '$c$c').join();
    return DocxParser._color(hex);
  }

  // ---------- DrawingML ----------

  _Drawn? _drawing(XmlElement drawing) {
    final anchor = _child(drawing, 'anchor');
    final frame = anchor ?? _child(drawing, 'inline');
    if (frame == null) return null;
    final ext = _child(frame, 'extent');
    final w = _emu(ext, 'cx'), h = _emu(ext, 'cy');
    final data = _child(_child(frame, 'graphic'), 'graphicData');
    DocxImage? image;
    DocxTextBox? box;
    for (final e in data?.childElements ?? const <XmlElement>[]) {
      switch (e.name.local) {
        case 'pic':
          final (i, b) = _picture(e, w, h);
          image = i;
          box = b;
        case 'wsp':
          box = _shape(e, w, h);
        case 'wgp' || 'wpc':
          box = _group(e, w, h);
        case 'chart':
          box = _chart(_attr(e, 'id'), w, h);
        case 'relIds':
          box = _smartArt(_attr(e, 'dm'), w, h);
      }
    }
    if (image == null && box == null) image = _image(drawing);
    if (image == null && box == null) return null;
    return (image: image, box: box, anchor: anchor == null ? null : _anchor(anchor, image, box));
  }

  /// Gambar; yang diputar atau berbingkai dibungkus menjadi bentuk.
  (DocxImage?, DocxTextBox?) _picture(XmlElement pic, double w, double h) {
    final image = _image(pic, w, h);
    if (image == null) return (null, null);
    final spPr = _child(pic, 'spPr');
    final xfrm = _child(spPr, 'xfrm');
    final rot = (_num(xfrm, 'rot') ?? 0) / 60000;
    final ln = _child(spPr, 'ln');
    final line = _tone(_child(ln, 'solidFill'));
    final flipH = _attr(xfrm, 'flipH') == '1', flipV = _attr(xfrm, 'flipV') == '1';
    final geom = _child(spPr, 'prstGeom');
    final mask = _attr(geom, 'prst') ?? 'rect';
    final path = _customPath(_child(spPr, 'custGeom'), w * 12700, h * 12700);
    final shadow = _shadow(spPr);
    if (rot == 0 && line == null && !flipH && !flipV && mask == 'rect' && path.isEmpty && shadow == null) {
      return (image, null);
    }
    return (
      null,
      DocxTextBox(
        width: w,
        height: h,
        rotation: rot,
        flipH: flipH,
        flipV: flipV,
        line: line == null ? 0 : _emu(ln, 'w', 9525),
        lineColor: line?.$1 ?? 0xFF000000,
        lineOutside: true,
        shape: mask,
        adjust: _adjustOf(geom),
        path: path,
        shadow: shadow,
        picture: image,
      )
    );
  }

  Map<String, double> _adjustOf(XmlElement? geom) => {
        for (final gd in _kids(_child(geom, 'avLst'), 'gd'))
          if (double.tryParse((_attr(gd, 'fmla') ?? '').replaceFirst('val ', '')) case final v?) _attr(gd, 'name') ?? 'adj': v,
      };

  DocxShadow? _shadow(XmlElement? spPr) {
    final e = _child(_child(spPr, 'effectLst'), 'outerShdw');
    final tone = _tone(e);
    if (tone == null) return null;
    final dir = (_num(e, 'dir') ?? 0) / 60000 * math.pi / 180, dist = _emu(e, 'dist');
    return DocxShadow(dist * math.cos(dir), dist * math.sin(dir), _emu(e, 'blurRad'), tone.$1, tone.$2);
  }

  /// Gradien atau pola isi bentuk. Warna tembus dicampur dengan putih.
  DocxFill? _paintOf(XmlElement? spPr, [int? placeholder]) {
    int solid((int, double) t) {
      int ch(int s) => (((t.$1 >> s) & 0xFF) * t.$2 + 255 * (1 - t.$2)).round() << s;
      return 0xFF000000 | ch(16) | ch(8) | ch(0);
    }

    if (_child(spPr, 'pattFill') case final p?) {
      return DocxFill(
        pattern: _attr(p, 'prst') ?? 'pct50',
        front: _tone(_child(p, 'fgClr'), placeholder)?.$1 ?? 0xFF000000,
        back: _tone(_child(p, 'bgClr'), placeholder)?.$1 ?? 0xFFFFFFFF,
      );
    }
    final grad = _child(spPr, 'gradFill');
    final stops = [
      for (final g in _kids(_child(grad, 'gsLst'), 'gs'))
        if (_tone(g, placeholder) case final t?) ((_num(g, 'pos') ?? 0) / 100000, solid(t)),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    if (stops.length < 2) return null;
    final lin = _child(grad, 'lin'), path = _child(grad, 'path'), to = _child(path, 'fillToRect');
    double side(String k) => (_num(to, k) ?? 0) / 100000;
    return DocxFill(
      stops: stops,
      angle: (_num(lin, 'ang') ?? 0) / 60000,
      scaled: _attr(lin, 'scaled') == '1',
      radial: path != null,
      focus: path == null || _attr(path, 'path') == 'circle' ? null : (side('l'), side('t'), side('r'), side('b')),
    );
  }

  DocxTextBox _group(XmlElement g, double w, double h) {
    final xfrm = _child(_child(g, 'grpSpPr'), 'xfrm');
    final chOff = _child(xfrm, 'chOff'), chExt = _child(xfrm, 'chExt');
    final cw = _emu(chExt, 'cx', w * 12700), ch = _emu(chExt, 'cy', h * 12700);
    final sx = cw == 0 ? 1.0 : w / cw, sy = ch == 0 ? 1.0 : h / ch;
    final ox = _emu(chOff, 'x'), oy = _emu(chOff, 'y');
    final out = <DocxFloat>[];
    for (final e in g.childElements) {
      final pr = _child(e, 'spPr') ?? _child(e, 'grpSpPr');
      final x = _child(pr, 'xfrm') ?? (e.name.local == 'graphicFrame' ? _child(e, 'xfrm') : null);
      if (x == null) continue;
      final off = _child(x, 'off'), ext = _child(x, 'ext');
      final cwd = _emu(ext, 'cx') * sx, cht = _emu(ext, 'cy') * sy;
      DocxImage? image;
      DocxTextBox? box;
      switch (e.name.local) {
        case 'pic':
          (image, box) = _picture(e, cwd, cht);
        case 'wsp' || 'cxnSp' || 'sp':
          box = _shape(e, cwd, cht);
        case 'grpSp' || 'wgp':
          box = _group(e, cwd, cht);
        case 'graphicFrame':
          box = _chart(_attr(_deep(e, 'chart'), 'id'), cwd, cht);
      }
      if (image == null && box == null) continue;
      out.add(DocxFloat(image, (_emu(off, 'x') - ox) * sx, (_emu(off, 'y') - oy) * sy, box: box));
      // Teks SmartArt punya kotaknya sendiri, terpisah dari bentuknya.
      final tx = _child(e, 'txXfrm'), txBody = _child(e, 'txBody');
      if (txBody != null) {
        final t = tx ?? x, to = _child(t, 'off'), te = _child(t, 'ext');
        final label = _drawingText(txBody, _tone(_child(_child(e, 'style'), 'fontRef'))?.$1, _emu(te, 'cx') * sx,
            _emu(te, 'cy') * sy, (_num(t, 'rot') ?? 0) / 60000);
        if (label != null) out.add(DocxFloat(null, (_emu(to, 'x') - ox) * sx, (_emu(to, 'y') - oy) * sy, box: label));
      }
    }
    return DocxTextBox(
      width: w,
      height: h,
      rotation: (_num(xfrm, 'rot') ?? 0) / 60000,
      flipH: _attr(xfrm, 'flipH') == '1',
      flipV: _attr(xfrm, 'flipV') == '1',
      children: out,
    );
  }

  /// SmartArt: Word menyimpan gambar jadinya sebagai kumpulan bentuk.
  DocxTextBox? _smartArt(String? relId, double w, double h) {
    final target = _rels[relId ?? ''];
    final data = target == null ? null : _xml(_resolve(target));
    final drawn = _rels[_attr(_deep(data, 'dataModelExt'), 'relId') ?? ''];
    final tree = _child(drawn == null ? null : _xml(_resolve(drawn)), 'spTree');
    if (tree != null) return _group(tree, w, h);
    // Berkas lama tanpa gambar jadi: tampilkan isinya sebagai daftar.
    final body = [
      for (final pt in _kids(_child(data, 'ptLst'), 'pt'))
        if (_child(pt, 't') case final t?) ..._textBlocks(t, null, 11),
    ].where((p) => !p.isEmpty).toList();
    return body.isEmpty ? null : DocxTextBox(width: w, height: h, blocks: body);
  }

  /// Kotak teks tanpa garis dan warna untuk teks DrawingML.
  DocxTextBox? _drawingText(XmlElement txBody, int? color, double w, double h, double rotation) {
    final blocks = _textBlocks(txBody, color, 18);
    if (blocks.every((p) => p.isEmpty)) return null;
    final body = _child(txBody, 'bodyPr');
    // Spasi baris di bawah 100% menurunkan baris pertama di dalam bentuk.
    final first = blocks.first, middle = _attr(body, 'anchor') == 'ctr';
    final drop = first.lineExact != null || first.lineFactor >= 1 ? 0.0 : 0.87 * (1 - first.lineFactor) * first.baseStyle.size;
    return DocxTextBox(
      blocks: blocks,
      width: w,
      height: h,
      rotation: rotation,
      insetLeft: _emu(body, 'lIns', 91440),
      insetTop: _emu(body, 'tIns', 45720) + drop,
      insetRight: _emu(body, 'rIns', 91440),
      insetBottom: _emu(body, 'bIns', 45720) - (middle ? drop : 0),
      vAlign: switch (_attr(body, 'anchor')) {
        'ctr' => DocxVAlign.center,
        'b' => DocxVAlign.bottom,
        _ => DocxVAlign.top,
      },
    );
  }

  List<DocxParagraph> _textBlocks(XmlElement body, int? color, double size) {
    final list = _child(body, 'lstStyle');
    final out = <DocxParagraph>[];
    for (final p in _kids(body, 'p')) {
      final own = _child(p, 'pPr');
      final level = (_num(own, 'lvl') ?? 0).toInt();
      final chain = [_child(list, 'defPPr'), _child(list, 'lvl${level + 1}pPr'), own].nonNulls.toList();
      T? last<T>(T? Function(XmlElement) f) {
        T? v;
        for (final c in chain) {
          v = f(c) ?? v;
        }
        return v;
      }

      final base = _RunProps()
        ..font = _themeFonts['minor'] ?? 'Calibri'
        ..size = size
        ..color = color;
      void style(_RunProps r, XmlElement? rPr) {
        if (rPr == null) return;
        if (_num(rPr, 'sz') case final v?) r.size = v / 100;
        if (_attr(rPr, 'b') case final v?) r.bold = v == '1' || v == 'true';
        if (_attr(rPr, 'i') case final v?) r.italic = v == '1' || v == 'true';
        if (_attr(rPr, 'u') case final v?) r.underline = v != 'none';
        if (_num(rPr, 'kern') case final v?) r.kern = v / 100;
        if (_tone(_child(rPr, 'solidFill')) case final c?) r.color = c.$1;
        final face = _attr(_child(rPr, 'latin'), 'typeface');
        if (face != null) {
          r.font = face.startsWith('+') ? _themeFonts[face.startsWith('+mj') ? 'major' : 'minor'] ?? r.font : face;
        }
      }

      for (final c in chain) {
        style(base, _child(c, 'defRPr'));
      }
      final inlines = <DocxInline>[];
      for (final r in p.childElements) {
        final name = r.name.local;
        if (name != 'r' && name != 'br' && name != 'fld') continue;
        final props = base.copy();
        style(props, _child(r, 'rPr'));
        final text = name == 'br' ? '\n' : _child(r, 't')?.innerText ?? '';
        if (text.isNotEmpty) inlines.add(DocxText(text, props.toStyle()));
      }
      final first = inlines.whereType<DocxText>().firstOrNull?.style.size ?? base.size;
      if (inlines.isEmpty) {
        style(base, _child(p, 'endParaRPr'));
      } else {
        base.size = first;
      }
      double space(String name) =>
          last((c) {
            final s = _child(c, name);
            final pct = _num(_child(s, 'spcPct'), 'val'), pts = _num(_child(s, 'spcPts'), 'val');
            return pct != null ? pct / 100000 * first * 1.2 : (pts == null ? null : pts / 100);
          }) ??
          0;
      final line = last((c) => _child(c, 'lnSpc'));
      final bullet = last((c) => _child(c, 'buNone') != null ? '' : _attr(_child(c, 'buChar'), 'char'));
      final left = last((c) => _num(c, 'marL')) ?? 0, indent = last((c) => _num(c, 'indent')) ?? 0;
      final label = bullet == null || bullet.isEmpty || inlines.isEmpty ? null : bullet;
      out.add(DocxParagraph(
        inlines: inlines,
        align: switch (last((c) => _attr(c, 'algn'))) {
          'ctr' => DocxAlign.center,
          'r' => DocxAlign.right,
          'just' || 'dist' => DocxAlign.justify,
          _ => DocxAlign.left,
        },
        // Jarak sebelum paragraf pertama tidak dipakai di dalam bentuk.
        spaceBefore: out.isEmpty ? 0 : space('spcBef'),
        spaceAfter: space('spcAft'),
        lineFactor: (_num(_child(line, 'spcPct'), 'val') ?? 100000) / 100000,
        lineExact: switch (_num(_child(line, 'spcPts'), 'val')) { final v? => v / 100, _ => null },
        indentLeft: left / 12700,
        firstLine: label == null ? indent / 12700 : 0,
        listLabel: label,
        hanging: label == null ? 0 : -indent / 12700,
        baseStyle: base.toStyle(),
      ));
    }
    return out;
  }

  DocxTextBox _shape(XmlElement wsp, double w, double h) {
    final spPr = _child(wsp, 'spPr');
    final style = _child(wsp, 'style');
    final xfrm = _child(spPr, 'xfrm');
    final geom = _child(spPr, 'prstGeom');
    XmlElement? ref(String name) {
      final r = _child(style, name);
      return r == null || (_num(r, 'idx') ?? 0) <= 0 ? null : r;
    }

    // Isi bentuk: warna langsung, atau dari gaya bentuk.
    (int, double)? fill;
    final grad = _child(spPr, 'gradFill');
    if (_child(spPr, 'solidFill') case final f?) {
      fill = _tone(f);
    } else if (grad != null) {
      final stops = [for (final g in _kids(_child(grad, 'gsLst'), 'gs')) _tone(g)].nonNulls.toList();
      if (stops.isNotEmpty) fill = stops[stops.length ~/ 2];
    } else if (_child(spPr, 'noFill') == null && _child(spPr, 'blipFill') == null && _child(spPr, 'pattFill') == null) {
      fill = _tone(ref('fillRef'));
    }
    final ln = _child(spPr, 'ln');
    final lnRef = ref('lnRef');
    (int, double)? line;
    if (_child(ln, 'noFill') == null) line = _tone(_child(ln, 'solidFill')) ?? _tone(lnRef);
    final base = switch (_num(lnRef, 'idx')?.toInt()) { 2 => 12700.0, 3 => 19050.0, 1 => 6350.0, _ => 9525.0 };
    if (line == null && ln != null && _child(ln, 'noFill') == null && _num(ln, 'w') != null) line = (0xFF000000, 1);

    final body = _child(wsp, 'bodyPr');
    final adjust = _adjustOf(geom);
    final dash = _attr(_child(ln, 'prstDash'), 'val');
    bool arrow(String end) => (_attr(_child(ln, end), 'type') ?? 'none') != 'none';
    final picture = _child(spPr, 'blipFill') == null ? null : _image(_child(spPr, 'blipFill')!, w, h);
    return DocxTextBox(
      blocks: _boxBlocks(_child(_child(wsp, 'txbx'), 'txbxContent'), _tone(_child(style, 'fontRef'))?.$1),
      width: w,
      height: h,
      fill: fill?.$1,
      opacity: fill?.$2 ?? line?.$2 ?? 1,
      line: line == null ? 0 : _emu(ln, 'w', base),
      lineColor: line?.$1 ?? 0xFF000000,
      dashed: dash != null && dash != 'solid',
      insetLeft: _emu(body, 'lIns', 91440),
      insetTop: _emu(body, 'tIns', 45720),
      insetRight: _emu(body, 'rIns', 91440),
      insetBottom: _emu(body, 'bIns', 45720),
      shape: _attr(geom, 'prst') ?? 'rect',
      adjust: adjust,
      rotation: (_num(xfrm, 'rot') ?? 0) / 60000,
      flipH: _attr(xfrm, 'flipH') == '1',
      flipV: _attr(xfrm, 'flipV') == '1',
      arrowStart: arrow('headEnd'),
      arrowEnd: arrow('tailEnd'),
      vAlign: switch (_attr(body, 'anchor')) {
        'ctr' => DocxVAlign.center,
        'b' => DocxVAlign.bottom,
        _ => DocxVAlign.top,
      },
      path: _customPath(_child(spPr, 'custGeom'), w * 12700, h * 12700),
      paint: _paintOf(spPr),
      picture: picture,
      shadow: _shadow(spPr),
    );
  }

  /// Bentuk bebas: titik diubah menjadi 0..1 terhadap ukuran bentuk.
  List<(String, List<double>)> _customPath(XmlElement? geom, double width, double height) {
    final out = <(String, List<double>)>[];
    for (final path in _kids(_child(geom, 'pathLst'), 'path')) {
      // Tanpa ukuran sendiri, titiknya memakai ukuran bentuk.
      final pw = _num(path, 'w') ?? 0, ph = _num(path, 'h') ?? 0;
      final w = pw > 0 ? pw : math.max(1.0, width), h = ph > 0 ? ph : math.max(1.0, height);
      var px = 0.0, py = 0.0;
      for (final c in path.childElements) {
        final pts = <double>[];
        for (final p in _kids(c, 'pt')) {
          pts
            ..add((_num(p, 'x') ?? 0) / w)
            ..add((_num(p, 'y') ?? 0) / h);
        }
        switch (c.name.local) {
          case 'moveTo' when pts.length == 2:
            out.add(('M', pts));
          case 'lnTo' when pts.length == 2:
            out.add(('L', pts));
          case 'cubicBezTo' when pts.length == 6:
            out.add(('C', pts));
          case 'quadBezTo' when pts.length == 4:
            out.add(('Q', pts));
          case 'arcTo':
            // Busur elips dipecah menjadi lengkung per seperempat putaran.
            final rx = _num(c, 'wR') ?? 0, ry = _num(c, 'hR') ?? 0;
            final from = (_num(c, 'stAng') ?? 0) / 60000 * math.pi / 180;
            final sweep = (_num(c, 'swAng') ?? 0) / 60000 * math.pi / 180;
            final n = math.max(1, (sweep.abs() / (math.pi / 2)).ceil()), step = sweep / n;
            final k = 4 / 3 * math.tan(step / 4);
            final cx = px * w - rx * math.cos(from), cy = py * h - ry * math.sin(from);
            for (var i = 0; i < n; i++) {
              final a = from + i * step, b = a + step;
              final ex = cx + rx * math.cos(b), ey = cy + ry * math.sin(b);
              pts
                ..clear()
                ..addAll([
                  (cx + rx * (math.cos(a) - k * math.sin(a))) / w, (cy + ry * (math.sin(a) + k * math.cos(a))) / h, //
                  (ex + rx * k * math.sin(b)) / w, (ey - ry * k * math.cos(b)) / h, ex / w, ey / h,
                ]);
              out.add(('C', [...pts]));
            }
          case 'close':
            out.add(('Z', const []));
        }
        if (pts.length >= 2) {
          px = pts[pts.length - 2];
          py = pts.last;
        }
      }
    }
    return out;
  }

  /// Isi teks bentuk. Status field paragraf luar disimpan dan dikembalikan.
  List<DocxBlock> _boxBlocks(XmlElement? content, int? color) {
    if (content == null) return const [];
    final depth = _fldDepth, state = _fldState, style = _fldStyle, outer = _boxColor;
    final instr = _fldInstr.toString(), result = _fldResult.toString();
    _boxColor = color;
    try {
      return _blocks(content, null);
    } finally {
      _boxColor = outer;
      _fldDepth = depth;
      _fldState = state;
      _fldStyle = style;
      _fldInstr
        ..clear()
        ..write(instr);
      _fldResult
        ..clear()
        ..write(result);
    }
  }

  DocxAnchor _anchor(XmlElement anchor, DocxImage? image, DocxTextBox? box) {
    final ph = _child(anchor, 'positionH'), pv = _child(anchor, 'positionV');
    double? off(XmlElement? p) {
      final v = double.tryParse(_child(p, 'posOffset')?.innerText.trim() ?? '');
      return v == null ? null : v / 12700;
    }

    final tight = _child(anchor, 'wrapTight') ?? _child(anchor, 'wrapThrough');
    final square = _child(anchor, 'wrapSquare');
    final topBottom = _child(anchor, 'wrapTopAndBottom') != null;
    final poly = _child(tight, 'wrapPolygon');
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
      wrap: tight != null || square != null || topBottom,
      topBottom: topBottom,
      wrapSide: _attr(tight ?? square, 'wrapText') ?? 'bothSides',
      outline: [
        for (final p in poly?.childElements ?? const <XmlElement>[])
          ((_num(p, 'x') ?? 0) / 21600, (_num(p, 'y') ?? 0) / 21600),
      ],
      distLeft: _emu(anchor, 'distL'),
      distRight: _emu(anchor, 'distR'),
      distTop: _emu(anchor, 'distT'),
      distBottom: _emu(anchor, 'distB'),
    );
  }

  /// Posisi tetap di kertas untuk gambar mengambang header/footer.
  DocxFloat _float(DocxAnchor a) {
    final pg = _pageInfo;
    double place(double? off, String? align, (double, double) area, double extent) {
      final (start, size) = area;
      if (off != null) return start + off;
      return switch (align) {
        'center' => start + (size - extent) / 2,
        'right' || 'bottom' || 'outside' => start + size - extent,
        _ => start,
      };
    }

    final x = place(
        a.x,
        a.hAlign,
        switch (a.hFrom) {
          'page' => (0.0, pg.width),
          'leftMargin' || 'insideMargin' => (0.0, pg.marginLeft),
          'rightMargin' || 'outsideMargin' => (pg.width - pg.marginRight, pg.marginRight),
          _ => (pg.marginLeft, pg.contentWidth),
        },
        a.width);
    final y = place(
        a.y,
        a.vAlign,
        switch (a.vFrom) {
          'page' => (0.0, pg.height),
          'margin' => (pg.marginTop, pg.height - pg.marginTop - pg.marginBottom),
          'topMargin' => (0.0, pg.marginTop),
          'bottomMargin' => (pg.height - pg.marginBottom, pg.marginBottom),
          // Relatif ke paragraf: perkiraan awal area header/footer.
          _ => _inHeader ? (pg.header, 0.0) : (pg.height - pg.footer - a.height, 0.0),
        },
        a.height);
    return DocxFloat(a.image, x, y,
        behind: a.behind,
        box: a.box,
        hAlign: a.x == null ? a.hAlign : null,
        vAlign: a.y == null ? a.vAlign : null);
  }

  // ---------- VML (WordArt lama, tanda air, dokumen Word 2007) ----------

  static const _vmlShapes = {'shape', 'rect', 'oval', 'roundrect', 'line', 'group'};

  _Drawn? _vml(XmlElement pict) {
    final e = pict.childElements.where((c) => _vmlShapes.contains(c.name.local)).firstOrNull;
    if (e == null) return null;
    final style = <String, String>{};
    for (final part in (_attr(e, 'style') ?? '').split(';')) {
      final k = part.indexOf(':');
      if (k > 0) style[part.substring(0, k).trim().toLowerCase()] = part.substring(k + 1).trim();
    }
    final (image, box) = _vmlBody(e, style, _length(style['width']) ?? 0, _length(style['height']) ?? 0);
    if (image == null && box == null) return null;
    if (style['position'] != 'absolute') return (image: image, box: box, anchor: null);

    final wrapEl = _child(e, 'wrap');
    final wrap = _attr(wrapEl, 'type');
    String from(String key, String text) => switch (style[key]) {
          'page' => 'page',
          'margin' => 'margin',
          'left-margin-area' => 'leftMargin',
          'right-margin-area' => 'rightMargin',
          'top-margin-area' => 'topMargin',
          'bottom-margin-area' => 'bottomMargin',
          _ => text,
        };
    String? align(String key) {
      final v = style[key];
      return v == null || v == 'absolute' ? null : v;
    }

    final h = align('mso-position-horizontal'), v = align('mso-position-vertical');
    double dist(String side, double def) => _length(style['mso-wrap-distance-$side']) ?? def;
    final anchor = DocxAnchor(
      image,
      box: box,
      hFrom: from('mso-position-horizontal-relative', 'column'),
      vFrom: from('mso-position-vertical-relative', 'paragraph'),
      x: h == null ? _length(style['margin-left']) ?? _length(style['left']) ?? 0 : null,
      y: v == null ? _length(style['margin-top']) ?? _length(style['top']) ?? 0 : null,
      hAlign: h,
      vAlign: v,
      behind: (style['z-index'] ?? '').startsWith('-'),
      wrap: wrap == 'square' || wrap == 'tight' || wrap == 'through' || wrap == 'topAndBottom',
      topBottom: wrap == 'topAndBottom',
      wrapSide: switch (_attr(wrapEl, 'side')) { null || 'both' => 'bothSides', final s => s },
      distLeft: dist('left', 9),
      distRight: dist('right', 9),
      distTop: dist('top', 0),
      // Garis tepi bentuk lama ikut mendorong teks di bawahnya.
      distBottom: dist('bottom', 0) + (box?.line ?? 0),
    );
    return (image: image, box: box, anchor: anchor);
  }

  static double? _length(String? v) {
    final m = RegExp(r'^(-?[0-9.]+)(pt|in|px|cm|mm)?').firstMatch(v ?? '');
    final n = double.tryParse(m?.group(1) ?? '');
    if (n == null) return null;
    return switch (m!.group(2)) { 'in' => n * 72, 'px' => n * 0.75, 'cm' => n * 28.3465, 'mm' => n * 2.83465, _ => n };
  }

  (DocxImage?, DocxTextBox?) _vmlBody(XmlElement e, Map<String, String> style, double w, double h) {
    if (e.name.local == 'group') return (null, _vmlGroup(e, w, h));
    final rot = _vmlAngle(style['rotation']);
    if (_child(e, 'imagedata') != null) {
      final image = _image(e, w > 0 ? w : null, h > 0 ? h : null);
      if (image == null || rot == 0) return (image, null);
      return (null, DocxTextBox(width: w, height: h, rotation: rot, children: [DocxFloat(image, 0, 0)]));
    }
    final fillEl = _child(e, 'fill'), strokeEl = _child(e, 'stroke');
    bool off(String? v) => v == 'f' || v == 'false' || v == '0';
    final filled = !off(_attr(e, 'filled')) && !off(_attr(fillEl, 'on'));
    final stroked = !off(_attr(e, 'stroked')) && !off(_attr(strokeEl, 'on'));
    final o = _attr(fillEl, 'opacity') ?? '1';
    final opacity = o.endsWith('f')
        ? (double.tryParse(o.substring(0, o.length - 1)) ?? 65536) / 65536
        : (o.endsWith('%') ? (double.tryParse(o.substring(0, o.length - 1)) ?? 100) / 100 : double.tryParse(o) ?? 1);

    DocxWordArt? art;
    final tp = _child(e, 'textpath');
    final text = _attr(tp, 'string');
    if (text != null && text.isNotEmpty) {
      final css = (_attr(tp, 'style') ?? '').toLowerCase();
      final family = RegExp(r'font-family:\s*"?([^";]+)').firstMatch(_attr(tp, 'style') ?? '')?.group(1);
      final r = _defRun.copy()
        ..font = family ?? 'Arial'
        ..bold = css.contains('font-weight:bold')
        ..italic = css.contains('font-style:italic');
      art = DocxWordArt(text, r.toStyle());
    }
    final textbox = _child(e, 'textbox');
    final inset = (_attr(textbox, 'inset') ?? '').split(',');
    double ins(int k, double def) => (k < inset.length ? _length(inset[k].trim()) : null) ?? def;
    var shape = switch (e.name.local) { 'oval' => 'ellipse', 'roundrect' => 'roundRect', 'line' => 'line', _ => 'rect' };
    if (e.name.local == 'shape') {
      shape = switch (RegExp(r't(\d+)$').firstMatch(_attr(e, 'type') ?? '')?.group(1)) {
        '3' => 'ellipse',
        '2' => 'roundRect',
        '5' => 'triangle',
        '4' => 'diamond',
        '13' => 'rightArrow',
        '32' || '20' => 'line',
        '6' => 'rtTriangle',
        '7' => 'parallelogram',
        '8' => 'trapezoid',
        '9' => 'hexagon',
        '10' => 'octagon',
        '11' => 'plus',
        '12' => 'star5',
        '15' => 'homePlate',
        '16' => 'cube',
        '22' => 'can',
        '55' => 'chevron',
        '56' => 'pentagon',
        '61' => 'wedgeRectCallout',
        '62' => 'wedgeRoundRectCallout',
        '63' => 'wedgeEllipseCallout',
        '66' => 'leftArrow',
        '67' => 'downArrow',
        '68' => 'upArrow',
        '69' => 'leftRightArrow',
        '70' => 'upDownArrow',
        '74' => 'heart',
        '85' => 'leftBracket',
        '86' => 'rightBracket',
        '87' => 'leftBrace',
        '88' => 'rightBrace',
        '110' => 'flowChartDecision',
        '111' => 'flowChartInputOutput',
        '112' => 'flowChartPredefinedProcess',
        '113' => 'flowChartInternalStorage',
        '114' => 'flowChartDocument',
        '116' => 'flowChartTerminator',
        '117' => 'flowChartPreparation',
        '118' => 'flowChartManualInput',
        '119' => 'flowChartManualOperation',
        '120' => 'flowChartConnector',
        '132' => 'flowChartMagneticDisk',
        _ => 'rect',
      };
    }
    return (
      null,
      DocxTextBox(
        blocks: _boxBlocks(_child(textbox, 'txbxContent'), null),
        width: w,
        height: h,
        fill: filled && shape != 'line' ? _vmlColor(_attr(e, 'fillcolor') ?? _attr(fillEl, 'color')) ?? 0xFFFFFFFF : null,
        opacity: opacity,
        line: stroked ? _length(_attr(e, 'strokeweight') ?? _attr(strokeEl, 'weight')) ?? 0.75 : 0,
        lineColor: _vmlColor(_attr(e, 'strokecolor') ?? _attr(strokeEl, 'color')) ?? 0xFF000000,
        dashed: (_attr(strokeEl, 'dashstyle') ?? 'solid') != 'solid',
        insetLeft: ins(0, 7.2),
        insetTop: ins(1, 3.6),
        insetRight: ins(2, 7.2),
        insetBottom: ins(3, 3.6),
        shape: shape,
        rotation: rot,
        flipH: (style['flip'] ?? '').contains('x'),
        flipV: (style['flip'] ?? '').contains('y'),
        vAlign: switch (style['v-text-anchor']) {
          'middle' || 'middle-center' => DocxVAlign.center,
          'bottom' || 'bottom-center' => DocxVAlign.bottom,
          _ => DocxVAlign.top,
        },
        art: art,
      )
    );
  }

  static double _vmlAngle(String? v) {
    if (v == null) return 0;
    if (v.endsWith('fd')) return (double.tryParse(v.substring(0, v.length - 2)) ?? 0) / 65536;
    return double.tryParse(v) ?? 0;
  }

  DocxTextBox _vmlGroup(XmlElement g, double w, double h) {
    List<double> pair(String key, double a, double b) {
      final v = [for (final s in (_attr(g, key) ?? '').split(',')) double.tryParse(s.trim())];
      return [v.isNotEmpty ? v[0] ?? a : a, v.length > 1 ? v[1] ?? b : b];
    }

    final org = pair('coordorigin', 0, 0), size = pair('coordsize', 1000, 1000);
    final sx = w / size[0], sy = h / size[1];
    final out = <DocxFloat>[];
    for (final e in g.childElements.where((c) => _vmlShapes.contains(c.name.local))) {
      final st = <String, String>{};
      for (final part in (_attr(e, 'style') ?? '').split(';')) {
        final k = part.indexOf(':');
        if (k > 0) st[part.substring(0, k).trim().toLowerCase()] = part.substring(k + 1).trim();
      }
      double n(String k) => double.tryParse(st[k] ?? '') ?? 0;
      final (image, box) = _vmlBody(e, st, n('width') * sx, n('height') * sy);
      if (image == null && box == null) continue;
      out.add(DocxFloat(image, (n('left') - org[0]) * sx, (n('top') - org[1]) * sy, box: box));
    }
    return DocxTextBox(width: w, height: h, children: out);
  }

  // ---------- Grafik ----------

  DocxTextBox? _chart(String? relId, double w, double h) {
    final target = _rels[relId ?? ''];
    final space = target == null ? null : _xml(_resolve(target));
    final chart = _child(space, 'chart');
    final plot = _child(chart, 'plotArea');
    if (plot == null) return null;

    DocxRunStyle text(XmlElement? holder, double size, {bool bold = false}) {
      final r = _defRun.copy()
        ..font = _themeFonts['minor'] ?? 'Calibri'
        ..size = size
        ..bold = bold;
      for (final from in [_child(space, 'txPr'), _child(holder, 'txPr'), _deep(_child(holder, 'tx'), 'rich')]) {
        final d = _deep(from, 'defRPr');
        final run = _deep(from, 'rPr');
        for (final pr in [d, run]) {
          if (pr == null) continue;
          final sz = _num(pr, 'sz');
          if (sz != null) r.size = sz / 100;
          if (_attr(pr, 'b') != null) r.bold = _attr(pr, 'b') == '1';
          if (_attr(pr, 'i') != null) r.italic = _attr(pr, 'i') == '1';
          r.color = _tone(_child(pr, 'solidFill'))?.$1 ?? r.color;
          final face = _attr(_child(pr, 'latin'), 'typeface');
          if (face != null) r.font = face.startsWith('+mj') ? _themeFonts['major'] ?? r.font : (face.startsWith('+') ? _themeFonts['minor'] ?? r.font : face);
        }
      }
      return r.toStyle();
    }

    List<String?> strings(XmlElement? holder) {
      final cache = _deep(holder, 'strCache') ?? _deep(holder, 'numCache') ?? _deep(holder, 'strLit') ?? _deep(holder, 'numLit') ??
          _deep(holder, 'lvl');
      final count = _num(_child(cache, 'ptCount'), 'val')?.toInt() ?? _kids(cache, 'pt').length;
      final out = List<String?>.filled(count.clamp(0, 5000), null, growable: true);
      for (final pt in _kids(cache, 'pt')) {
        final k = int.tryParse(_attr(pt, 'idx') ?? '') ?? 0;
        while (out.length <= k && k < 5000) {
          out.add(null);
        }
        if (k < out.length) out[k] = _child(pt, 'v')?.innerText;
      }
      return out;
    }

    List<double?> numbers(XmlElement? holder) => [for (final s in strings(holder)) double.tryParse(s ?? '')];
    int accent(int k) => _themeColors['accent${k % 6 + 1}'] ?? 0xFF5B9BD5;

    final series = <DocxChartSeries>[];
    var categories = <String>[];
    var grouping = 'clustered', gap = 150.0, overlap = 0.0, angle = 0.0, hole = 50.0;
    var format = 'General';
    for (final group in plot.childElements) {
      final kind = switch (group.name.local) {
        'barChart' || 'bar3DChart' =>
          _attr(_child(group, 'barDir'), 'val') == 'bar' ? DocxChartKind.bar : DocxChartKind.column,
        'lineChart' || 'line3DChart' || 'stockChart' || 'radarChart' => DocxChartKind.line,
        'areaChart' || 'area3DChart' => DocxChartKind.area,
        'pieChart' || 'pie3DChart' || 'ofPieChart' => DocxChartKind.pie,
        'doughnutChart' => DocxChartKind.doughnut,
        'scatterChart' || 'bubbleChart' => DocxChartKind.scatter,
        _ => null,
      };
      if (kind == null) continue;
      if (series.isEmpty || kind == DocxChartKind.column || kind == DocxChartKind.bar) {
        grouping = _attr(_child(group, 'grouping'), 'val') ?? grouping;
      }
      gap = _num(_child(group, 'gapWidth'), 'val') ?? gap;
      overlap = _num(_child(group, 'overlap'), 'val') ?? overlap;
      angle = _num(_child(group, 'firstSliceAng'), 'val') ?? angle;
      hole = _num(_child(group, 'holeSize'), 'val') ?? hole;
      final groupMarker = DocxParser._on(_child(group, 'marker'));
      for (final ser in _kids(group, 'ser')) {
        final idx = _num(_child(ser, 'idx'), 'val')?.toInt() ?? series.length;
        final spPr = _child(ser, 'spPr');
        final ln = _child(spPr, 'ln');
        final strokes = kind == DocxChartKind.line || kind == DocxChartKind.scatter;
        final color = (strokes ? _tone(_child(ln, 'solidFill')) : _tone(_child(spPr, 'solidFill')))?.$1 ??
            _tone(_child(_child(_child(ser, 'marker'), 'spPr'), 'solidFill'))?.$1 ??
            accent(idx);
        final points = <int, int>{};
        for (final d in _kids(ser, 'dPt')) {
          final c = _tone(_child(_child(d, 'spPr'), 'solidFill'))?.$1;
          final k = _num(_child(d, 'idx'), 'val')?.toInt();
          if (c != null && k != null) points[k] = c;
        }
        final cats = strings(_child(ser, 'cat'));
        if (cats.length > categories.length) categories = [for (final c in cats) c ?? ''];
        final labels = _child(ser, 'dLbls') ?? _child(group, 'dLbls');
        bool label(String k) => DocxParser._on(_child(labels, k));
        final symbol = _attr(_child(_child(ser, 'marker'), 'symbol'), 'val');
        final fmt = _deep(_child(ser, 'val'), 'formatCode')?.innerText;
        if (fmt != null) format = fmt;
        final values = numbers(_child(ser, 'val') ?? _child(ser, 'yVal'));
        series.add(DocxChartSeries(
          kind: kind,
          name: strings(_child(ser, 'tx')).firstOrNull ?? _deep(_child(ser, 'tx'), 'v')?.innerText ?? 'Series ${idx + 1}',
          values: values,
          xs: kind == DocxChartKind.scatter ? numbers(_child(ser, 'xVal')) : const [],
          color: color,
          pointColors: kind == DocxChartKind.pie || kind == DocxChartKind.doughnut
              ? {for (var k = 0; k < values.length; k++) k: points[k] ?? accent(k)}
              : points,
          line: !strokes || _child(ln, 'noFill') != null ? 0 : _emu(ln, 'w', 28575),
          marker: strokes && (symbol == null ? groupMarker || kind == DocxChartKind.scatter : symbol != 'none'),
          smooth: DocxParser._on(_child(ser, 'smooth')),
          showValue: label('showVal'),
          showPercent: label('showPercent'),
          showCategory: label('showCatName'),
        ));
      }
    }
    if (series.isEmpty) return null;

    String? titleOf(XmlElement? holder) {
      final t = _child(holder, 'title');
      if (t == null) return null;
      final rich = _deep(_child(t, 'tx'), 'rich');
      if (rich == null) return '';
      return [
        for (final p in _kids(rich, 'p'))
          p.descendantElements.where((d) => d.name.local == 't').map((d) => d.innerText).join(),
      ].join('\n');
    }

    // Judul otomatis: nama seri bila hanya satu seri.
    var title = DocxParser._on(_child(chart, 'autoTitleDeleted')) ? null : titleOf(chart);
    if (title == '') title = series.length == 1 ? series.first.name : 'Chart Title';
    final cat = _child(plot, 'catAx') ?? _child(plot, 'dateAx') ?? _kids(plot, 'valAx').firstOrNull;
    final val = _kids(plot, 'valAx').lastOrNull;
    final scale = _child(val, 'scaling');
    bool shown(XmlElement? ax) =>
        ax != null && !DocxParser._on(_child(ax, 'delete')) && _attr(_child(ax, 'tickLblPos'), 'val') != 'none';
    int? stroke(XmlElement? pr, int? otherwise) {
      final ln = _child(pr, 'ln');
      if (_child(ln, 'noFill') != null) return null;
      return _tone(_child(ln, 'solidFill'))?.$1 ?? otherwise;
    }

    final numFmt = _child(val, 'numFmt');
    if (_attr(numFmt, 'sourceLinked') == '0') format = _attr(numFmt, 'formatCode') ?? format;
    final grid = _child(val, 'majorGridlines');
    final legend = _child(chart, 'legend');
    final outer = _child(space, 'spPr');
    final catTitle = titleOf(cat), valTitle = titleOf(val);
    return DocxTextBox(
      width: w,
      height: h,
      chart: DocxChart(
        series: series,
        categories: categories,
        title: title,
        titleStyle: text(_child(chart, 'title'), 18, bold: _child(_child(chart, 'title'), 'txPr') == null),
        axisStyle: text(cat, 10),
        legendStyle: text(legend, 10),
        grouping: grouping,
        legend: legend == null ? null : _attr(_child(legend, 'legendPos'), 'val') ?? 'r',
        min: _num(_child(scale, 'min'), 'val'),
        max: _num(_child(scale, 'max'), 'val'),
        major: _num(_child(val, 'majorUnit'), 'val'),
        gapWidth: gap,
        overlap: overlap,
        gridColor: grid == null ? null : stroke(_child(grid, 'spPr'), 0xFF868686),
        axisColor: DocxParser._on(_child(cat, 'delete')) ? null : stroke(_child(cat, 'spPr'), 0xFF868686),
        background: _child(outer, 'noFill') != null ? null : _tone(_child(outer, 'solidFill'))?.$1 ?? 0xFFFFFFFF,
        border: stroke(outer, 0xFF868686),
        showCategories: shown(cat),
        showValues: shown(val),
        categoryTitle: catTitle == '' ? 'Axis Title' : catTitle,
        valueTitle: valTitle == '' ? 'Axis Title' : valTitle,
        numberFormat: format,
        firstAngle: angle,
        hole: hole,
      ),
    );
  }
}
