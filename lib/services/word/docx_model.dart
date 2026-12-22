import 'dart:typed_data';

/// Isi dokumen Word yang sudah dibaca, siap disusun menjadi PDF.
/// Satuan panjang: point (1/72 inci).
class DocxDocument {
  final DocxPage page;
  final List<DocxBlock> blocks;
  /// Footer berisi nomor halaman (field PAGE).
  final bool pageNumbers;
  /// Jarak tab bawaan.
  final double defaultTab;
  /// Huruf yang tertanam di dokumen, kunci 'nama keluarga huruf kecil-r|b|i|bi'.
  final Map<String, Uint8List> embeddedFonts;
  const DocxDocument({
    required this.page,
    required this.blocks,
    this.pageNumbers = false,
    this.defaultTab = 36,
    this.embeddedFonts = const {},
  });
}

class DocxPage {
  final double width, height, marginTop, marginRight, marginBottom, marginLeft;
  /// Jarak footer dari tepi bawah kertas.
  final double footer;
  const DocxPage({
    this.width = 595.3,
    this.height = 841.9,
    this.marginTop = 72,
    this.footer = 36,
    this.marginRight = 72,
    this.marginBottom = 72,
    this.marginLeft = 72,
  });
  double get contentWidth => width - marginLeft - marginRight;
}

sealed class DocxBlock {
  const DocxBlock();
}

class DocxPageBreak extends DocxBlock {
  const DocxPageBreak();
}

enum DocxAlign { left, center, right, justify }

enum DocxTabAlign { left, center, right }

class DocxTabStop {
  final double pos;
  final DocxTabAlign align;
  /// Karakter pengisi ('.', '-', '_') atau null.
  final String? leader;
  const DocxTabStop(this.pos, this.align, [this.leader]);
}

class DocxParagraph extends DocxBlock {
  final List<DocxInline> inlines;
  final DocxAlign align;
  final double spaceBefore, spaceAfter;
  /// Pengali spasi baris (1 = tunggal) bila [lineExact] null.
  final double lineFactor;
  /// Tinggi baris tetap/minimal dalam point.
  final double? lineExact;
  /// [lineExact] adalah tinggi minimal, bukan tinggi pasti.
  final bool lineAtLeast;
  final double indentLeft, indentRight, firstLine;
  final List<DocxTabStop> tabs;
  /// Label daftar ("1.", "•") dan lebar gantungnya.
  final String? listLabel;
  /// Label daftar memakai huruf Symbol (butir bawaan Word).
  final bool labelSymbol;
  final double hanging;
  /// Ukuran huruf bawaan paragraf (untuk paragraf kosong dan label daftar).
  final DocxRunStyle baseStyle;
  final double? shading;
  final int? shadingColor;
  const DocxParagraph({
    required this.inlines,
    this.align = DocxAlign.left,
    this.spaceBefore = 0,
    this.spaceAfter = 0,
    this.lineFactor = 1,
    this.lineExact,
    this.lineAtLeast = false,
    this.indentLeft = 0,
    this.indentRight = 0,
    this.firstLine = 0,
    this.tabs = const [],
    this.listLabel,
    this.labelSymbol = false,
    this.hanging = 0,
    this.baseStyle = const DocxRunStyle(),
    this.shading,
    this.shadingColor,
  });

  bool get isEmpty => inlines.every((i) => i is DocxText && i.text.trim().isEmpty);
}

enum DocxFontKind { sans, serif, mono }

class DocxRunStyle {
  final bool bold, italic, underline, strike;
  final double size;
  final int? color;
  final int? highlight;
  final DocxFontKind font;
  /// Nama huruf di dokumen, misalnya 'Calibri'.
  final String family;
  /// -1 subskrip, 0 normal, 1 superskrip.
  final int vertical;
  final bool caps;
  const DocxRunStyle({
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.strike = false,
    this.size = 11,
    this.color,
    this.highlight,
    this.font = DocxFontKind.sans,
    this.family = 'Calibri',
    this.vertical = 0,
    this.caps = false,
  });
}

sealed class DocxInline {
  const DocxInline();
}

class DocxText extends DocxInline {
  /// Bisa berisi '\t' (tab) dan '\n' (ganti baris).
  final String text;
  final DocxRunStyle style;
  const DocxText(this.text, this.style);
}

class DocxImage extends DocxInline {
  final Uint8List bytes;
  final double width, height;
  const DocxImage(this.bytes, this.width, this.height);
}

/// Pindah halaman di tengah paragraf.
class DocxInlineBreak extends DocxInline {
  const DocxInlineBreak();
}

class DocxTable extends DocxBlock {
  /// Lebar tiap kolom grid.
  final List<double> grid;
  final List<DocxRow> rows;
  final bool borders;
  final double indent;
  const DocxTable({required this.grid, required this.rows, this.borders = true, this.indent = 0});
}

class DocxRow {
  final List<DocxCell> cells;
  const DocxRow(this.cells);
}

class DocxCell {
  final int span;
  /// Lanjutan sel yang digabung ke atas: digambar kosong.
  final bool mergedContinue;
  final List<DocxBlock> blocks;
  final int? fill;
  const DocxCell({required this.blocks, this.span = 1, this.mergedContinue = false, this.fill});
}
