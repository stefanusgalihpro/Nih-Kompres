import 'dart:typed_data';

/// Isi dokumen Word yang sudah dibaca, siap disusun menjadi PDF.
/// Satuan panjang: point (1/72 inci).
class DocxDocument {
  /// Bagian dokumen (section). Tiap bagian punya ukuran kertas, margin, dan
  /// header/footer sendiri, dan dimulai di halaman baru.
  final List<DocxSection> sections;
  /// Halaman genap memakai header/footer 'even'.
  final bool evenAndOdd;
  /// Jarak tab bawaan.
  final double defaultTab;
  /// Huruf yang tertanam di dokumen, kunci 'nama keluarga huruf kecil-r|b|i|bi'.
  final Map<String, Uint8List> embeddedFonts;
  /// Isi catatan kaki menurut nomornya (1, 2, ...).
  final Map<int, List<DocxBlock>> footnotes;
  /// Paragraf garis pemisah catatan kaki (gaya dan spasinya).
  final DocxParagraph? footnoteSeparator;
  const DocxDocument({
    this.footnoteSeparator,
    required this.sections,
    this.evenAndOdd = false,
    this.defaultTab = 36,
    this.embeddedFonts = const {},
    this.footnotes = const {},
  });

  /// Kertas bagian pertama.
  DocxPage get page => sections.first.page;
  /// Seluruh isi dokumen, semua bagian berurutan.
  List<DocxBlock> get blocks => [for (final s in sections) ...s.blocks];
  bool get titlePage => sections.first.titlePage;

  /// Ada footer yang memuat nomor halaman.
  bool get pageNumbers => sections.any((s) => s.footers.values.any((f) => f.hasPageField));

  /// Header/footer bagian pertama untuk halaman ke-[page] (mulai 1).
  DocxHeaderFooter? headerFor(int page) => sections.first.headerFor(page, page, evenAndOdd);
  DocxHeaderFooter? footerFor(int page) => sections.first.footerFor(page, page, evenAndOdd);
}

class DocxSection {
  final DocxPage page;
  final List<DocxBlock> blocks;
  /// Header dan footer, kunci 'default', 'first', 'even'.
  final Map<String, DocxHeaderFooter> headers, footers;
  /// Halaman pertama bagian ini memakai header/footer 'first'.
  final bool titlePage;
  /// Nomor halaman pertama bagian ini bila dimulai ulang.
  final int? pageStart;
  const DocxSection({
    required this.page,
    required this.blocks,
    this.headers = const {},
    this.footers = const {},
    this.titlePage = false,
    this.pageStart,
  });

  /// [local] halaman ke berapa di bagian ini, [number] nomor halamannya.
  DocxHeaderFooter? headerFor(int local, int number, bool evenAndOdd) => _pick(headers, local, number, evenAndOdd);
  DocxHeaderFooter? footerFor(int local, int number, bool evenAndOdd) => _pick(footers, local, number, evenAndOdd);

  DocxHeaderFooter? _pick(Map<String, DocxHeaderFooter> m, int local, int number, bool evenAndOdd) {
    // Halaman pertama khusus tanpa header 'first' berarti kosong.
    if (titlePage && local == 1) return m['first'];
    if (evenAndOdd && number.isEven) return m['even'];
    return m['default'];
  }
}

/// Isi header atau footer: blok biasa dan gambar yang posisinya tetap
/// di halaman (misalnya logo kop surat).
class DocxHeaderFooter {
  final List<DocxBlock> blocks;
  final List<DocxFloat> floats;
  const DocxHeaderFooter(this.blocks, [this.floats = const []]);

  bool get hasPageField => _hasField(blocks);

  static bool _hasField(List<DocxBlock> blocks) => blocks.any((b) => switch (b) {
        DocxParagraph() => b.inlines.any((i) => i is DocxField),
        DocxTable() => b.rows.any((r) => r.cells.any((c) => _hasField(c.blocks))),
        _ => false,
      });
}

/// Gambar atau kotak teks dengan posisi tetap dari pojok kiri atas kertas.
class DocxFloat {
  final DocxImage? image;
  final DocxTextBox? box;
  final double x, y;
  /// Di belakang teks.
  final bool behind;
  const DocxFloat(this.image, this.x, this.y, {this.behind = false, this.box});
  double get width => box?.width ?? image!.width;
  double get height => box?.height ?? image!.height;
}

/// Kotak teks: isi paragraf/tabel di dalam bingkai berukuran tetap.
class DocxTextBox {
  final List<DocxBlock> blocks;
  final double width, height;
  final int? fill;
  /// Tebal bingkai (0 tanpa bingkai) dan warnanya.
  final double line;
  final int lineColor;
  /// Jarak isi dari tepi kotak.
  final double insetLeft, insetTop, insetRight, insetBottom;
  const DocxTextBox({
    required this.blocks,
    required this.width,
    required this.height,
    this.fill,
    this.line = 0,
    this.lineColor = 0xFF000000,
    this.insetLeft = 7.2,
    this.insetTop = 3.6,
    this.insetRight = 7.2,
    this.insetBottom = 3.6,
  });
}

/// Garis tepi paragraf (atas/bawah).
class DocxBorder {
  /// Tebal garis dan jaraknya dari teks, dalam point.
  final double width, space;
  final int color;
  const DocxBorder(this.width, this.space, [this.color = 0xFF000000]);
}

class DocxPage {
  final double width, height, marginTop, marginRight, marginBottom, marginLeft;
  /// Jarak header dari tepi atas dan footer dari tepi bawah kertas.
  final double header, footer;
  const DocxPage({
    this.width = 595.3,
    this.height = 841.9,
    this.marginTop = 72,
    this.header = 36,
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

/// Akhir bagian dokumen; hanya dipakai saat membaca, dipisah menjadi
/// [DocxSection].
class DocxSectionBreak extends DocxBlock {
  DocxSectionBreak();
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
  final DocxBorder? borderTop, borderBottom;
  /// Tetap satu halaman dengan paragraf berikutnya.
  final bool keepNext;
  /// Semua baris tetap di satu halaman.
  final bool keepLines;
  /// Tidak menyisakan satu baris sendirian di bawah/atas halaman.
  final bool widowControl;
  /// Paragraf berbingkai (framePr): melayang di atas paragraf berikutnya,
  /// misalnya nomor halaman di footer.
  final bool frame;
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
    this.borderTop,
    this.borderBottom,
    this.keepNext = false,
    this.keepLines = false,
    this.widowControl = true,
    this.frame = false,
  });

  bool get isEmpty => inlines.every((i) => i is DocxAnchor || (i is DocxText && i.text.trim().isEmpty));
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
  /// Jarak antarhuruf tambahan dalam point.
  final double spacing;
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
    this.spacing = 0,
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

/// Gambar mengambang di isi dokumen (di depan atau di belakang teks),
/// misalnya tanda tangan atau stempel. Tidak mendorong teks.
/// Nomor rujukan catatan kaki di teks.
class DocxFootnoteRef extends DocxInline {
  final int number;
  final DocxRunStyle style;
  const DocxFootnoteRef(this.number, this.style);
}

class DocxAnchor extends DocxInline {
  /// Gambar, atau null bila ini kotak teks ([box]).
  final DocxImage? image;
  final DocxTextBox? box;
  /// Teks mengalir di sampingnya (bungkus persegi/ketat), bukan menumpuk.
  final bool wrap;
  /// Jarak teks dari tepi gambar.
  final double distLeft, distRight, distTop, distBottom;
  /// Acuan mendatar: 'page', 'margin', 'column', 'leftMargin', 'rightMargin'.
  final String hFrom;
  /// Acuan tegak: 'page', 'margin', 'topMargin', 'paragraph', 'line'.
  final String vFrom;
  /// Jarak dari acuan dalam point, atau null bila memakai [hAlign]/[vAlign].
  final double? x, y;
  /// 'left', 'center', 'right' / 'top', 'center', 'bottom'.
  final String? hAlign, vAlign;
  final bool behind;
  const DocxAnchor(this.image,
      {this.hFrom = 'column',
      this.vFrom = 'paragraph',
      this.x,
      this.y,
      this.hAlign,
      this.vAlign,
      this.behind = false,
      this.box,
      this.wrap = false,
      this.distLeft = 0,
      this.distRight = 0,
      this.distTop = 0,
      this.distBottom = 0});
  double get width => box?.width ?? image!.width;
  double get height => box?.height ?? image!.height;
}

/// Nomor halaman (PAGE) atau jumlah halaman (NUMPAGES).
class DocxField extends DocxInline {
  final bool total;
  final DocxRunStyle style;
  /// Teks tersimpan dari Word, dipakai bila nomor halaman tidak diketahui.
  final String fallback;
  const DocxField(this.total, this.style, this.fallback);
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
