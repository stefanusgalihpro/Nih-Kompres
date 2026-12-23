import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:nih_kompress/services/word/docx_model.dart';
import 'package:nih_kompress/services/word/docx_parser.dart';
import 'package:nih_kompress/services/word/docx_font_fit.dart';
import 'package:nih_kompress/services/word/docx_font_shape.dart';
import 'package:nih_kompress/services/word/docx_math.dart';
import 'package:nih_kompress/services/word/docx_metafile.dart';
import 'package:nih_kompress/services/word/docx_presets.dart';
import 'package:nih_kompress/services/word/docx_to_pdf_service.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

const _ns = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
    'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
    'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
    'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"';

/// Membuat .docx kecil dari isi <w:body>.
Uint8List _docx(String body, {String? numbering, String? styles, Map<String, List<int>> media = const {}}) {
  final a = Archive();
  void add(String name, String text) {
    final b = utf8.encode(text);
    a.addFile(ArchiveFile(name, b.length, b));
  }

  add('[Content_Types].xml', '<?xml version="1.0"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"/>');
  add('word/document.xml', '<?xml version="1.0"?><w:document $_ns><w:body>$body</w:body></w:document>');
  if (numbering != null) add('word/numbering.xml', '<?xml version="1.0"?><w:numbering $_ns>$numbering</w:numbering>');
  if (styles != null) add('word/styles.xml', '<?xml version="1.0"?><w:styles $_ns>$styles</w:styles>');
  final rels = StringBuffer('<?xml version="1.0"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">');
  var i = 1;
  for (final name in media.keys) {
    rels.write('<Relationship Id="rId$i" Type="image" Target="media/$name"/>');
    a.addFile(ArchiveFile('word/media/$name', media[name]!.length, media[name]!));
    i++;
  }
  rels.write('</Relationships>');
  add('word/_rels/document.xml.rels', rels.toString());
  return Uint8List.fromList(ZipEncoder().encode(a));
}

String _p(String runs, {String pPr = ''}) => '<w:p><w:pPr>$pPr</w:pPr>$runs</w:p>';
String _r(String text, {String rPr = ''}) => '<w:r><w:rPr>$rPr</w:rPr><w:t xml:space="preserve">$text</w:t></w:r>';

List<DocxParagraph> _paras(DocxDocument d) => d.blocks.whereType<DocxParagraph>().toList();
String _text(DocxParagraph p) => p.inlines.whereType<DocxText>().map((t) => t.text).join();

void main() {
  test('paragraf, tebal, miring, ukuran, dan perataan terbaca', () {
    final d = DocxParser.parse(_docx(
      _p(_r('Judul', rPr: '<w:b/><w:sz w:val="32"/>'), pPr: '<w:jc w:val="center"/>') +
          _p(_r('Biasa ') + _r('miring', rPr: '<w:i/><w:color w:val="FF0000"/>'), pPr: '<w:jc w:val="both"/>'),
    ));
    final ps = _paras(d);
    expect(ps, hasLength(2));
    expect(ps[0].align, DocxAlign.center);
    final title = ps[0].inlines.first as DocxText;
    expect(title.style.bold, isTrue);
    expect(title.style.size, 16);
    expect(ps[1].align, DocxAlign.justify);
    final it = ps[1].inlines[1] as DocxText;
    expect(it.style.italic, isTrue);
    expect(it.style.color, 0xFFFF0000);
  });

  test('daftar bernomor dan berbutir diberi label, angka berlanjut', () {
    const numbering = '<w:abstractNum w:abstractNumId="0"><w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="decimal"/>'
        '<w:lvlText w:val="%1."/><w:pPr><w:ind w:left="720" w:hanging="360"/></w:pPr></w:lvl>'
        '<w:lvl w:ilvl="1"><w:start w:val="1"/><w:numFmt w:val="lowerLetter"/><w:lvlText w:val="%2)"/></w:lvl></w:abstractNum>'
        '<w:abstractNum w:abstractNumId="1"><w:lvl w:ilvl="0"><w:numFmt w:val="bullet"/><w:lvlText w:val="\uF0B7"/>'
        '<w:rPr><w:rFonts w:ascii="Symbol"/></w:rPr></w:lvl></w:abstractNum>'
        '<w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num><w:num w:numId="2"><w:abstractNumId w:val="1"/></w:num>';
    String item(String t, int num, [int lvl = 0]) =>
        _p(_r(t), pPr: '<w:numPr><w:ilvl w:val="$lvl"/><w:numId w:val="$num"/></w:numPr>');
    final d = DocxParser.parse(_docx(
      item('Satu', 1) + item('Sub', 1, 1) + item('Dua', 1) + item('Butir', 2),
      numbering: numbering,
    ));
    final labels = _paras(d).map((p) => p.listLabel).toList();
    expect(labels, ['1.', 'a)', '2.', '•']);
    expect(_paras(d).first.indentLeft, 36);
    expect(_paras(d).first.hanging, 18);
  });

  test('gaya dokumen (basedOn) dan tab diwariskan', () {
    const styles = '<w:docDefaults><w:rPrDefault><w:rPr><w:sz w:val="24"/><w:rFonts w:ascii="Times New Roman"/></w:rPr></w:rPrDefault></w:docDefaults>'
        '<w:style w:type="paragraph" w:styleId="Base"><w:pPr><w:spacing w:after="240"/></w:pPr><w:rPr><w:b/></w:rPr></w:style>'
        '<w:style w:type="paragraph" w:styleId="Child"><w:basedOn w:val="Base"/><w:pPr><w:tabs><w:tab w:val="right" w:pos="9000" w:leader="dot"/></w:tabs></w:pPr></w:style>';
    final d = DocxParser.parse(_docx(
      _p('${_r('Bab 1')}<w:r><w:tab/></w:r>${_r('5')}', pPr: '<w:pStyle w:val="Child"/>'),
      styles: styles,
    ));
    final p = _paras(d).single;
    expect(p.spaceAfter, 12);
    expect(p.baseStyle.bold, isTrue);
    expect(p.baseStyle.font, DocxFontKind.serif);
    expect(p.baseStyle.size, 12);
    expect(p.tabs.single.align, DocxTabAlign.right);
    expect(p.tabs.single.leader, '.');
    expect(_text(p), 'Bab 1\t5');
  });

  test('tabel dengan sel gabung dan pindah halaman', () {
    final d = DocxParser.parse(_docx(
      '<w:tbl><w:tblPr><w:tblBorders><w:top w:val="single"/></w:tblBorders></w:tblPr>'
              '<w:tblGrid><w:gridCol w:w="2000"/><w:gridCol w:w="4000"/></w:tblGrid>'
              '<w:tr><w:tc><w:tcPr><w:gridSpan w:val="2"/><w:shd w:fill="D9D9D9"/></w:tcPr>${_p(_r('Kepala'))}</w:tc></w:tr>'
              '<w:tr><w:tc>${_p(_r('A'))}</w:tc><w:tc>${_p(_r('B'))}</w:tc></w:tr></w:tbl>' +
          _p('<w:r><w:br w:type="page"/></w:r>${_r('Halaman 2')}'),
    ));
    final t = d.blocks.first as DocxTable;
    expect(t.grid, [100, 200]);
    expect(t.borders, isTrue);
    expect(t.rows.first.cells.single.span, 2);
    expect(t.rows.first.cells.single.fill, 0xFFD9D9D9);
    expect(t.rows[1].cells, hasLength(2));
    expect(d.blocks.whereType<DocxPageBreak>(), hasLength(1));
  });

  test('gambar disisipkan dengan ukuran dari dokumen', () {
    final png = img.encodePng(img.Image(width: 20, height: 10));
    final d = DocxParser.parse(_docx(
      _p('<w:r><w:drawing><wp:inline><wp:extent cx="1270000" cy="635000"/><a:graphic><a:graphicData>'
          '<pic:pic><pic:blipFill><a:blip r:embed="rId1"/></pic:blipFill></pic:pic></a:graphicData></a:graphic>'
          '</wp:inline></w:drawing></w:r>'),
      media: {'image1.png': png},
    ));
    final image = _paras(d).single.inlines.single as DocxImage;
    expect(image.width, 100);
    expect(image.height, 50);
  });

  test('berkas .doc lama dan berkas rusak ditolak dengan jelas', () {
    expect(() => DocxParser.parse(Uint8List.fromList([0xD0, 0xCF, 0x11, 0xE0, 0, 0, 0, 0])),
        throwsA(isA<DocxFormatException>().having((e) => e.legacyDoc, 'legacyDoc', isTrue)));
    expect(() => DocxParser.parse(Uint8List.fromList(utf8.encode('bukan dokumen'))),
        throwsA(isA<DocxFormatException>().having((e) => e.legacyDoc, 'legacyDoc', isFalse)));
  });

  test('menghasilkan PDF valid untuk dokumen buatan kode', () async {
    final (pdf, pages) = await DocxToPdfService.convertBytes(
      _docx(List.generate(80, (i) => _p(_r('Baris ke-$i dengan teks yang cukup panjang untuk mengisi halaman.'))).join()),
      const {},
    );
    expect(utf8.decode(pdf.sublist(0, 5)), '%PDF-');
    expect(pages, greaterThan(1));
  });

  test('huruf aplikasi lengkap dan dipilih menurut nama huruf dokumen', () {
    final fonts = DocxToPdfService.loadBundledFrom('assets/fonts/docx');
    expect(fonts, hasLength(20));
  });

  test('huruf tertanam di .docx dibuka dari samarannya', () {
    final font = File('assets/fonts/docx/carlito-r.ttf').readAsBytesSync();
    const key = '{01234567-89AB-CDEF-0123-456789ABCDEF}';
    final hex = key.replaceAll(RegExp(r'[{}-]'), '');
    final k = [for (var i = 0; i < 16; i++) int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16)];
    final odttf = Uint8List.fromList(font);
    for (var i = 0; i < 32; i++) {
      odttf[i] ^= k[15 - i % 16];
    }
    final a = Archive();
    void add(String n, List<int> b) => a.addFile(ArchiveFile(n, b.length, b));
    add('word/document.xml', utf8.encode('<?xml version="1.0"?><w:document $_ns><w:body>${_p(_r('Halo'))}</w:body></w:document>'));
    add('word/fontTable.xml', utf8.encode('<?xml version="1.0"?><w:fonts $_ns><w:font w:name="Fonta"><w:embedRegular r:id="rId1" w:fontKey="$key"/></w:font></w:fonts>'));
    add('word/_rels/fontTable.xml.rels', utf8.encode('<?xml version="1.0"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="font" Target="fonts/font1.odttf"/></Relationships>'));
    add('word/fonts/font1.odttf', odttf);
    final d = DocxParser.parse(Uint8List.fromList(ZipEncoder().encode(a)));
    expect(d.embeddedFonts['fonta-r'], font);
  });

  test('contoh dari Microsoft Word terkonversi (surat dan tabel mendatar)', () async {
    final surat = DocxParser.parse(File('test/fixtures/surat_lamaran.docx').readAsBytesSync());
    final ps = _paras(surat);
    expect(ps.any((p) => p.align == DocxAlign.right && _text(p).startsWith('Jakarta')), isTrue);
    expect(ps.where((p) => p.listLabel == '•'), hasLength(3));
    expect(ps.where((p) => p.listLabel != null && RegExp(r'^\d\.$').hasMatch(p.listLabel!)), hasLength(3));
    expect(surat.pageNumbers, isTrue);
    expect(ps.first.inlines.whereType<DocxImage>(), isNotEmpty);

    final hadir = DocxParser.parse(File('test/fixtures/daftar_hadir.docx').readAsBytesSync());
    expect(hadir.page.width, greaterThan(hadir.page.height));
    expect(hadir.blocks.whereType<DocxTable>().single.rows, hasLength(12));

    // Dengan huruf aplikasi (lebar sama dengan huruf Microsoft) jumlah
    // halaman harus sama dengan PDF yang diekspor Word.
    final fonts = DocxToPdfService.loadBundledFrom('assets/fonts/docx');
    for (final (n, wordPages) in [
      ('surat_lamaran', 3),
      ('daftar_hadir', 1),
      ('probe', 3),
      ('kop_surat', 2),
      ('laporan', 6),
      ('tanda_tangan', 1),
      ('multi_bagian', 3),
      ('bungkus', 2),
      ('catatan_kaki', 3),
      ('kaki_campur', 1),
      ('kaki_panjang', 2),
      ('catatan_akhir', 1),
      ('kolom', 1),
      ('kolom_panjang', 3),
      ('tanda_air', 2),
      ('wordart', 1),
      ('lekuk', 1),
      ('grafik', 1),
      ('tabel_rapi', 1),
      ('tabel_panjang', 3),
      ('tabel_gaya', 1),
      ('tabel_bersarang', 1),
      ('skripsi', 19),
      ('dua_sisi', 1),
      ('bentuk_grup', 1),
      ('spasi', 3),
      ('kerning', 2),
      ('aneka_font', 5),
      ('rumus', 1),
      ('rumus_lain', 1),
      ('smartart', 2),
      ('gaya_teks', 1),
      ('gambar', 1),
      ('isian', 1),
      ('bentuk', 1),
      ('bentuk2', 1),
      ('gradien', 1),
      ('metafile', 1),
      ('simbol', 2),
      ('daftar', 1),
      ('naskah', 1),
      ('paragraf', 1),
      ('halaman', 5),
      ('hal_biasa', 2),
      ('hal_beda', 3),
      ('hal_ganjil', 3),
      ('tabel_khusus', 3),
      ('tabel_apung', 1),
      ('tabel_batas', 10),
    ]) {
      final (pdf, pages) = await DocxToPdfService.convertBytes(File('test/fixtures/$n.docx').readAsBytesSync(), fonts);
      expect(pdf.length, greaterThan(1000));
      expect(pages, wordPages, reason: n);
    }
  });

  test('header dan footer: kop surat, nomor halaman, logo mengambang', () {
    final kop = DocxParser.parse(File('test/fixtures/kop_surat.docx').readAsBytesSync());
    final header = kop.headerFor(1)!;
    final table = header.blocks.whereType<DocxTable>().single;
    expect(table.rows.single.cells.first.blocks.whereType<DocxParagraph>().first.inlines.whereType<DocxImage>(), isNotEmpty);
    // Garis tebal di bawah kop.
    expect(header.blocks.whereType<DocxParagraph>().last.borderBottom?.width, closeTo(2.25, 0.01));
    final footer = kop.footerFor(2)!.blocks.whereType<DocxParagraph>().first.inlines;
    expect(footer.whereType<DocxField>().map((f) => f.total), [false, true]);
    expect(kop.pageNumbers, isTrue);

    final lap = DocxParser.parse(File('test/fixtures/laporan.docx').readAsBytesSync());
    expect(lap.titlePage, isTrue);
    // Halaman pertama khusus: header kosong; halaman berikutnya ada logo.
    expect(lap.headerFor(1)?.floats ?? const [], isEmpty);
    final logo = lap.headerFor(2)!.floats.single;
    expect(logo.x, closeTo(72 + 440, 1));
    expect(logo.y, closeTo(22, 1));
    final headings = _paras(lap).where((p) => _text(p).startsWith('Bab '));
    expect(headings, isNotEmpty);
    expect(headings.every((p) => p.keepNext && p.keepLines), isTrue);
  });

  test('tanda tangan/stempel mengambang dan dokumen beberapa bagian', () {
    final tt = DocxParser.parse(File('test/fixtures/tanda_tangan.docx').readAsBytesSync());
    final anchors = tt.blocks.whereType<DocxParagraph>().expand((p) => p.inlines.whereType<DocxAnchor>()).toList();
    expect(anchors, hasLength(2));
    final sig = anchors.firstWhere((a) => !a.behind);
    expect(sig.vFrom, 'paragraph');
    expect(sig.x, closeTo(310, 1));
    final stamp = anchors.firstWhere((a) => a.behind);
    expect((stamp.hFrom, stamp.vFrom), ('page', 'page'));
    // Gambar mengambang tidak dihitung sebagai gambar sebaris.
    expect(tt.blocks.whereType<DocxParagraph>().expand((p) => p.inlines.whereType<DocxImage>()), isEmpty);

    final mb = DocxParser.parse(File('test/fixtures/multi_bagian.docx').readAsBytesSync());
    // Bagian bersambung digabung; tersisa tegak, mendatar, tegak.
    expect(mb.sections, hasLength(3));
    expect(mb.sections[1].page.width, greaterThan(mb.sections[1].page.height));
    expect(mb.sections[2].page.width, lessThan(mb.sections[2].page.height));
    String headerText(DocxSection s) =>
        s.headerFor(1, 1, false)!.blocks.whereType<DocxParagraph>().map(_text).join();
    expect(headerText(mb.sections[1]), 'Header bagian 3');
    expect(headerText(mb.sections[2]), 'Header bagian 4');
    // Footer nomor halaman diwarisi dari bagian pertama.
    expect(mb.sections.every((s) => s.footerFor(1, 1, false)?.hasPageField ?? false), isTrue);
  });

  test('kotak teks, teks mengalir di samping gambar, dan catatan kaki', () {
    final bk = DocxParser.parse(File('test/fixtures/bungkus.docx').readAsBytesSync());
    final anchors = bk.blocks.whereType<DocxParagraph>().expand((p) => p.inlines.whereType<DocxAnchor>()).toList();
    expect(anchors, hasLength(3));
    final boxes = anchors.where((a) => a.box != null).toList();
    expect(boxes, hasLength(2));
    // Kotak "Catatan" berbungkus persegi, kotak "PENTING" di depan teks.
    final note = boxes.firstWhere((a) => a.wrap);
    expect(note.width, closeTo(150, 0.5));
    expect(_text(note.box!.blocks.whereType<DocxParagraph>().first), startsWith('Catatan'));
    final important = boxes.firstWhere((a) => !a.wrap);
    expect(important.box!.fill, isNotNull);
    final picture = anchors.firstWhere((a) => a.image != null);
    expect(picture.wrap, isTrue);
    expect(picture.distLeft, closeTo(9, 0.1));

    final fn = DocxParser.parse(File('test/fixtures/catatan_kaki.docx').readAsBytesSync());
    final refs = fn.blocks.whereType<DocxParagraph>().expand((p) => p.inlines.whereType<DocxFootnoteRef>()).toList();
    expect(refs.map((r) => r.number), List.generate(16, (i) => i + 1));
    expect(fn.footnotes, hasLength(16));
    expect(_text(fn.footnotes[3]!.whereType<DocxParagraph>().first), startsWith('3 Sumber 3:'));
    expect(fn.footnoteSeparator, isNotNull);
  });

  test('Efek huruf Word: garis luar, bayangan, timbul, dan warna isi', () {
    final styles = {
      for (final p in DocxParser.parse(File('test/fixtures/efek.docx').readAsBytesSync()).blocks.whereType<DocxParagraph>())
        for (final t in p.inlines.whereType<DocxText>()) t.text.trim(): t.style,
    };
    expect(styles['outline']!.filled, isFalse);
    expect(styles['outline']!.outline, isNotNull);
    expect(styles['shadow']!.effect, 'shadow');
    expect(styles['emboss']!.effect, 'emboss');
    expect(styles['imprint']!.effect, 'imprint');
    expect(styles['garis tipis']!.outline, (0xFFFF0000, 0.75));
    expect(styles['garis tipis']!.filled, isTrue);
    expect(styles['tanpa isi']!.filled, isFalse);
    expect(styles['isi saja']!.color, 0xFFFFC000);
    expect(styles['biasa']!.effect, isNull);
    expect(styles['biasa']!.outline, isNull);
  });

  DocxDocument fixture(String name) => DocxParser.parse(File('test/fixtures/$name.docx').readAsBytesSync());
  List<DocxAnchor> anchorsOf(DocxDocument d) =>
      _paras(d).expand((p) => p.inlines.whereType<DocxAnchor>()).toList();

  test('kolom koran, tanda air, dan bungkus mengikuti lekuk gambar', () {
    expect(fixture('kolom').sections.any((s) => s.columns.length > 1), isTrue);

    final water = fixture('tanda_air');
    final marks = water.sections.expand((s) => s.headers.values).expand((h) => h.floats);
    expect(marks, isNotEmpty);
    expect(marks.any((f) => f.behind), isTrue);

    final curved = anchorsOf(fixture('lekuk')).where((a) => a.outline.length > 4);
    expect(curved, isNotEmpty);
    expect(curved.every((a) => a.wrap), isTrue);
  });

  test('kapital kecil, teks tersembunyi, dan gaya teks lain', () {
    final d = DocxParser.parse(_docx(
      _p(_r('Pak Budi 7', rPr: '<w:smallCaps/><w:sz w:val="22"/>')) +
          _p(_r('Rahasia', rPr: '<w:vanish/>'), pPr: '<w:rPr><w:vanish/></w:rPr>') +
          _p(_r('Tampil') +
              _r('rahasia', rPr: '<w:vanish/>') +
              _r('latar', rPr: '<w:shd w:val="clear" w:fill="FFF2CC"/>') +
              _r('naik', rPr: '<w:position w:val="6"/><w:u w:val="double"/><w:w w:val="150"/>')),
    ));
    final ps = _paras(d);
    expect(ps, hasLength(2));
    expect(_text(ps[0]), 'PAK BUDI 7');
    expect(ps[0].inlines.whereType<DocxText>().map((t) => (t.text, t.style.size)), [
      ('P', 11), ('AK ', 9), ('B', 11), ('UDI ', 9), ('7', 11),
    ]);
    expect(_text(ps[1]), 'Tampillatarnaik');
    final runs = ps[1].inlines.whereType<DocxText>().toList();
    expect(runs[1].style.highlight, 0xFFFFF2CC);
    expect((runs[2].style.raise, runs[2].style.doubleUnderline, runs[2].style.stretch), (3, true, 1.5));
  });

  group('rumus matematika', () {
    const m = 'xmlns:m="http://schemas.openxmlformats.org/officeDocument/2006/math"';
    String t(String s) => '<m:r><m:t>$s</m:t></m:r>';
    final fraction = '<m:f><m:num>${t('a+b')}</m:num><m:den>${t('c')}</m:den></m:f>';
    MathTypesetter setter([double size = 10]) => MathTypesetter(size, PdfColors.black, (a, b, c) => null);
    double height(MathNode n, {bool display = true}) =>
        setter().pieces(n, display: display).fold(0.0, (h, p) => math.max(h, p.ascent + p.descent));

    test('susunan terbaca sebagai pohon', () {
      final d = DocxParser.parse(_docx(_p('${_r('Nilai ')}<m:oMath $m>${t('x=')}$fraction${t('+')}'
          '<m:rad><m:radPr><m:degHide m:val="1"/></m:radPr><m:deg/><m:e>${t('y')}</m:e></m:rad>'
          '<m:sSup><m:e>${t('z')}</m:e><m:sup>${t('2')}</m:sup></m:sSup></m:oMath>')));
      final f = _paras(d).single.inlines.whereType<DocxMath>().single;
      expect(f.display, isFalse);
      final items = (f.node as MathRow).items;
      expect(items[1], isA<MathFraction>());
      expect((items[3] as MathRadical).degree, isNull);
      expect((items[4] as MathScript).sup, isA<MathText>());
    });

    test('rumus yang sendirian di paragrafnya berdiri sendiri dan rata tengah', () {
      final d = DocxParser.parse(_docx('${_p('<m:oMath $m>$fraction</m:oMath>')}'
          '${_p('<m:oMathPara $m><m:oMathParaPr><m:jc m:val="left"/></m:oMathParaPr><m:oMath>${t('x')}</m:oMath></m:oMathPara>')}'));
      final all = [for (final p in _paras(d)) p.inlines.whereType<DocxMath>().single];
      expect(all.map((f) => (f.display, f.align)), [(true, DocxAlign.center), (true, DocxAlign.left)]);
    });

    test('pecahan bertingkat, mengecil di dalam kalimat', () {
      const one = MathText('1'), frac = MathFraction(one, MathText('2'));
      expect(height(frac), greaterThan(height(one) * 2.5));
      expect(height(frac, display: false), lessThan(height(frac) * 0.85));
      // Akar dan kurung mengikuti tinggi isinya.
      expect(height(const MathRadical(frac)), greaterThan(height(frac)));
      expect(height(const MathDelimiter([frac])), greaterThan(height(frac) * 0.85));
    });

    test('rumus panjang bisa dipecah sebelum tanda operasi', () {
      List<MathLayout> pieces(String t) => setter().pieces(MathText(t), display: true);
      double width(String t) => pieces(t).fold(0.0, (w, p) => w + p.width);
      expect(pieces('a+b=c'), hasLength(3));
      // Tanda minus di depan suku bukan operasi: tidak dipisah dan tanpa jarak.
      expect(pieces('x=-b'), hasLength(2));
      expect(width('-b'), closeTo(width('-') + width('b'), 0.001));
      expect(width('a-b'), greaterThan(width('a') + width('-') + width('b') + 3));
    });

    test('rumus rusak atau kosong tidak menggagalkan konversi', () async {
      final bytes = _docx(_p('<m:oMath $m><m:f/><m:nary><m:e/></m:nary><m:d/><m:m/><m:acc/><m:aneh>${t('x')}</m:aneh></m:oMath>') +
          _p('<m:oMathPara $m/>') +
          _p(_r('Penutup')));
      final (_, pages) = await DocxToPdfService.convertBytes(bytes, DocxToPdfService.loadBundledFrom('assets/fonts/docx'));
      expect(pages, 1);
    });
  });

  test('gambar: metafile, potongan bentuk, bayangan, dan efek warna', () {
    final d = fixture('gambar');
    final images = [
      for (final p in _paras(d)) ...p.inlines.whereType<DocxImage>(),
      for (final a in anchorsOf(d)) ...[if (a.image != null) a.image!, if (a.box?.picture != null) a.box!.picture!],
    ];
    expect(images.any((i) => DocxMetafileWidget.supports(i.bytes)), isTrue);
    final boxes = [for (final a in anchorsOf(d)) if (a.box != null) a.box!];
    expect(boxes.any((b) => b.picture != null && b.shape == 'ellipse'), isTrue);
    expect(boxes.any((b) => b.picture != null && b.flipH), isTrue);
    expect(boxes.any((b) => b.shadow != null && b.paint?.pattern != null), isTrue);
    expect(boxes.any((b) => (b.paint?.stops.length ?? 0) == 2), isTrue);
  });

  test('metafile rusak tidak menggagalkan konversi', () async {
    final media = ZipDecoder().decodeBytes(File('test/fixtures/metafile.docx').readAsBytesSync());
    final files = media.files.where((f) => f.name.startsWith('word/media/')).toList();
    expect(files, hasLength(2));
    for (final f in files) {
      final bytes = f.content;
      expect(DocxMetafileWidget.supports(bytes), isTrue, reason: f.name);
      for (final cut in [bytes.length, bytes.length ~/ 2, 120]) {
        final doc = pw.Document();
        doc.addPage(pw.Page(
          build: (_) => DocxMetafileWidget(Uint8List.sublistView(bytes, 0, cut), 200, 120, (
            font: (_) => pw.Font.helvetica(),
            width: (t, s) => t.length * s.size / 2,
            ascent: (_) => 0.9,
            height: (_) => 1.15,
            has: (_, rune) => rune < 0x7F,
          )),
        ));
        expect((await doc.save()).length, greaterThan(500));
      }
    }
  });

  test('semua bentuk bawaan dikenal dan ukurannya wajar', () {
    for (final name in ['bentuk', 'bentuk2']) {
      final shapes = {for (final a in anchorsOf(fixture(name))) if (a.box != null) a.box!.shape};
      expect(shapes.length, greaterThan(40));
      for (final s in shapes) {
        final path = docxPresetPath(s, 100, 80, const {});
        if (path == null) continue;
        final v = [for (final (_, p) in path) ...p];
        expect(v.every((n) => n.isFinite && n > -120 && n < 260), isTrue, reason: s);
      }
    }
  });

  test('daftar: butir bergambar dan nomor bertingkat', () {
    final ps = _paras(fixture('daftar'));
    expect(ps.where((p) => p.labelImage != null), isNotEmpty);
    expect(ps.where((p) => p.labelImage != null && p.labelSymbol), isEmpty);
  });

  test('tabel yang bersambung ditutup garis bawah di ujung halaman', () async {
    final fonts = DocxToPdfService.loadBundledFrom('assets/fonts/docx');
    final (pdf, _) = await DocxToPdfService.convertBytes(File('test/fixtures/tabel_batas.docx').readAsBytesSync(), fonts);
    final raw = latin1.decode(pdf);
    var checked = 0;
    for (final m in RegExp(r'stream\r?\n').allMatches(raw)) {
      final end = raw.indexOf('endstream', m.end);
      String text;
      try {
        text = latin1.decode(zlib.decode(pdf.sublist(m.end, end)));
      } catch (_) {
        continue;
      }
      final rects = [
        for (final r in RegExp(r'(-?[\d.]+) (-?[\d.]+) (-?[\d.]+) (-?[\d.]+) re').allMatches(text))
          [for (var i = 1; i <= 4; i++) double.parse(r[i]!)],
      ];
      final upright = rects.where((r) => r[2] < 1 && r[3] > 5), flat = rects.where((r) => r[3] < 1 && r[2] > 50);
      if (upright.isEmpty || flat.isEmpty) continue;
      final foot = upright.map((r) => r[1]).reduce(math.min), line = flat.map((r) => r[1]).reduce(math.min);
      expect(line, closeTo(foot, 1));
      checked++;
    }
    expect(checked, 10);
  });

  test('SmartArt tampil dengan bentuk dan tulisannya', () {
    final boxes = [
      for (final p in fixture('smartart').blocks.whereType<DocxParagraph>())
        for (final a in p.inlines.whereType<DocxAnchor>())
            if (a.box != null) a.box!,
    ];
    expect(boxes, hasLength(4));
    String text(DocxTextBox b) => [
          for (final p in b.blocks.whereType<DocxParagraph>()) _text(p),
          for (final c in b.children)
            if (c.box != null) text(c.box!),
        ].where((s) => s.isNotEmpty).join('|');
    expect(text(boxes.first), 'Persiapan|Pelaksanaan|Evaluasi|Laporan|Arsip');
    expect(boxes.first.children.where((c) => c.box?.fill != null), hasLength(5));
  });

  group('bentuk font pengganti', () {
    TtfParser font(String n) => TtfParser(File('assets/fonts/docx/$n.ttf').readAsBytesSync().buffer.asByteData());

    test('ukuran huruf mengikuti font asli', () {
      final base = font('caladea-r');
      final fit = DocxFontFit.of('georgia', 'r', base)!;
      final shaped = TtfParser(DocxFontShape.build(base, 'georgia', 'r', fit.advance)!);
      PdfFontMetrics at(TtfParser f, String c) => f.glyphInfoMap[f.charToGlyphIndexMap[c.codeUnitAt(0)]!]!;
      // Paket pdf memberi nama atas dan bawah terbalik.
      double low(TtfParser f, String c) => math.min(at(f, c).top, at(f, c).bottom);
      double high(TtfParser f, String c) => math.max(at(f, c).top, at(f, c).bottom);
      // Angka Georgia bergaya lama: 3 turun ke bawah garis, 1 setinggi huruf x.
      expect(low(base, '3'), greaterThan(-0.05));
      expect(low(shaped, '3'), lessThan(-0.15));
      expect(high(shaped, '1'), closeTo(high(shaped, 'x'), 0.08));
      expect(at(shaped, 'n').advanceWidth, closeTo(fit.advance(0x6E)!, 0.001));
      // Huruf beraksen mengikuti huruf dasarnya.
      expect(at(shaped, 'é').advanceWidth, closeTo(at(shaped, 'e').advanceWidth, 0.002));
      expect(DocxFontShape.build(base, 'font tak dikenal', 'r', (_) => null), isNull);
    });

    test('gaya yang tidak dimiliki font dibuat dari gaya biasanya', () {
      expect(DocxFontShape.style('tahoma', 'i'), 'r');
      expect(DocxFontShape.style('tahoma', 'bi'), 'b');
      expect(DocxFontShape.style('georgia', 'bi'), 'bi');
      expect(DocxFontShape.style('arial', 'b'), 'b');
      final base = font('carlito-r');
      final slanted = TtfParser(DocxFontShape.restyle(base, slant: true));
      final g = base.charToGlyphIndexMap[0x6C]!;
      expect(slanted.glyphInfoMap[g]!.right, greaterThan(base.glyphInfoMap[g]!.right + 0.1));
    });
  });

  test('paragraf wajib di bawah tabel bersarang tidak memakan baris', () {
    final outer = fixture('tabel_bersarang').blocks.whereType<DocxTable>().single;
    expect(outer.rows[2].cells[1].blocks.single, isA<DocxTable>());
  });

  test('font pengganti memakai lebar dan tinggi baris font asli', () {
    final base = TtfParser(File('assets/fonts/docx/caladea-r.ttf').readAsBytesSync().buffer.asByteData());
    final cambria = DocxFontFit.of('cambria', 'r', base)!;
    expect(cambria.height, closeTo(2401 / 2048, 0.001));
    // Caladea sedikit lebih sempit dari Cambria, jadi dilebarkan.
    expect(cambria.scale, closeTo(1.044, 0.005));
    expect(cambria.advance(0x20), closeTo(0.22, 0.01));
    expect(DocxFontFit.of('font tak dikenal', 'r', base), isNull);
  });

  test('kata dengan gaya campuran tidak patah atau renggang di tengah', () async {
    pw.RichText.justifyCompression = true;
    addTearDown(() => pw.RichText.justifyCompression = false);
    final doc = pw.Document(compress: false);
    final bold = pw.TextStyle(font: pw.Font.helveticaBold(), fontSize: 10);
    final plain = pw.TextStyle(font: pw.Font.helvetica(), fontSize: 10);
    doc.addPage(pw.Page(
      build: (_) => pw.SizedBox(
        width: 100,
        child: pw.RichText(
          textAlign: pw.TextAlign.justify,
          text: pw.TextSpan(children: [
            pw.TextSpan(text: 'satu dua tiga meng', style: plain),
            pw.TextSpan(text: 'hasilkan', style: bold),
            pw.TextSpan(text: ' lagi dan seterusnya', style: plain),
          ]),
        ),
      ),
    ));
    final out = latin1.decode(await doc.save());
    (double, double) at(String word) {
      final m = RegExp('([\\d.-]+) ([\\d.-]+) Td \\[\\($word\\)').firstMatch(out)!;
      return (double.parse(m[1]!), double.parse(m[2]!));
    }

    expect(at('meng').$2, at('hasilkan').$2);
    expect(at('meng').$2, lessThan(at('tiga').$2));
    // Lebar "meng" pada Helvetica 10 pt: 25,01 pt.
    expect(at('hasilkan').$1 - at('meng').$1, closeTo(25.01, 0.3));
  });
}
