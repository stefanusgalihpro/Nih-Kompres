import 'docx_math.dart';
import 'dart:typed_data';

/// Isi dokumen Word yang sudah dibaca, siap disusun menjadi PDF.
/// Satuan panjang: point (1/72 inci).
class DocxDocument {
  /// Bagian dokumen (section). Tiap bagian punya ukuran kertas, margin, dan
  /// header/footer sendiri. Dimulai di halaman baru, kecuali yang bersambung.
  final List<DocxSection> sections;
  /// Halaman genap memakai header/footer 'even'.
  final bool evenAndOdd;
  /// Jarak tab bawaan.
  final double defaultTab;
  /// Tanda desimal untuk tab desimal.
  final String decimalMark;
  /// Margin kiri dan kanan bertukar di halaman genap.
  final bool mirrorMargins;
  /// Warna latar semua halaman.
  final int? background;
  /// Huruf yang tertanam di dokumen, kunci 'nama keluarga huruf kecil-r|b|i|bi'.
  final Map<String, Uint8List> embeddedFonts;
  /// Isi catatan kaki menurut urutannya di dokumen (1, 2, ...).
  final Map<int, List<DocxBlock>> footnotes;
  /// Paragraf garis pemisah catatan kaki (gaya dan spasinya).
  final DocxParagraph? footnoteSeparator;
  const DocxDocument({
    this.footnoteSeparator,
    required this.sections,
    this.evenAndOdd = false,
    this.defaultTab = 36,
    this.decimalMark = '.',
    this.mirrorMargins = false,
    this.background,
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
  /// Lanjut di halaman yang sama dengan bagian sebelumnya.
  final bool continuous;
  /// Lebar tiap kolom koran dan jarak sesudahnya; kosong berarti satu kolom.
  final List<(double, double)> columns;
  /// Garis tegak di antara kolom.
  final bool columnRule;
  /// Mulai di halaman bernomor ganjil (true) atau genap (false).
  final bool? startOdd;
  /// Letak tegak isi halaman di antara margin.
  final DocxVAlign vAlign;
  /// Bingkai halaman dan penomoran baris.
  final DocxPageBorders? borders;
  final DocxLineNumbers? lineNumbers;
  const DocxSection({
    required this.page,
    required this.blocks,
    this.headers = const {},
    this.footers = const {},
    this.titlePage = false,
    this.pageStart,
    this.continuous = false,
    this.columns = const [],
    this.columnRule = false,
    this.startOdd,
    this.vAlign = DocxVAlign.top,
    this.borders,
    this.lineNumbers,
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

/// Bingkai di sekeliling halaman.
class DocxPageBorders {
  final DocxBorder? top, left, bottom, right;
  /// Jarak garis diukur dari tepi kertas, bukan dari teks.
  final bool fromPage;
  /// 'allPages', 'firstPage', atau 'notFirstPage'.
  final String display;
  const DocxPageBorders({this.top, this.left, this.bottom, this.right, this.fromPage = false, this.display = 'allPages'});
}

/// Nomor baris di margin kiri.
class DocxLineNumbers {
  final int every, start;
  final double distance;
  /// 'newPage', 'newSection', atau 'continuous'.
  final String restart;
  final DocxRunStyle style;
  const DocxLineNumbers({this.every = 1, this.start = 1, this.distance = 18, this.restart = 'newPage', required this.style});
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
  /// Perataan terhadap areanya, bila posisinya bukan jarak pasti.
  final String? hAlign, vAlign;
  const DocxFloat(this.image, this.x, this.y, {this.behind = false, this.box, this.hAlign, this.vAlign});
  double get width => box?.width ?? image!.width;
  double get height => box?.height ?? image!.height;
}

/// Bentuk: kotak teks, persegi, bulat, garis, WordArt, grafik, atau grup.
class DocxTextBox {
  /// Isi teks di dalam bentuk.
  final List<DocxBlock> blocks;
  final double width, height;
  final int? fill;
  /// Tebal garis tepi (0 tanpa garis) dan warnanya.
  final double line;
  final int lineColor;
  final bool dashed;
  /// Kepekatan isi dan garis, 0 sampai 1.
  final double opacity;
  /// Jarak isi dari tepi kotak.
  final double insetLeft, insetTop, insetRight, insetBottom;
  /// Bentuk dasar menurut nama DrawingML: 'rect', 'ellipse', 'line', ...
  final String shape;
  /// Pengatur bentuk (adj, adj1, ...) dalam per seratus ribu.
  final Map<String, double> adjust;
  /// Putaran searah jarum jam dalam derajat, dan pencerminan.
  final double rotation;
  final bool flipH, flipV;
  /// Mata panah di awal dan akhir garis.
  final bool arrowStart, arrowEnd;
  final DocxVAlign vAlign;
  /// Garis bentuk bebas (0 sampai 1 terhadap lebar dan tinggi): perintah
  /// 'M', 'L', 'C', 'Z' beserta titiknya.
  final List<(String, List<double>)> path;
  final DocxWordArt? art;
  final DocxChart? chart;
  /// Anggota grup beserta letaknya di dalam bentuk ini.
  final List<DocxFloat> children;
  /// Gradien atau pola isi, gambar yang dipotong mengikuti bentuknya, dan
  /// bayangannya.
  final DocxFill? paint;
  final DocxImage? picture;
  final DocxShadow? shadow;
  /// Garis tepi berada di luar bentuk (bingkai gambar).
  final bool lineOutside;
  const DocxTextBox({
    this.blocks = const [],
    required this.width,
    required this.height,
    this.fill,
    this.line = 0,
    this.lineColor = 0xFF000000,
    this.dashed = false,
    this.opacity = 1,
    this.insetLeft = 7.2,
    this.insetTop = 3.6,
    this.insetRight = 7.2,
    this.insetBottom = 3.6,
    this.shape = 'rect',
    this.adjust = const {},
    this.rotation = 0,
    this.flipH = false,
    this.flipV = false,
    this.arrowStart = false,
    this.arrowEnd = false,
    this.vAlign = DocxVAlign.top,
    this.path = const [],
    this.art,
    this.chart,
    this.children = const [],
    this.paint,
    this.picture,
    this.shadow,
    this.lineOutside = false,
  });
}

enum DocxVAlign { top, center, bottom }

/// Isi bentuk selain satu warna: gradien ([stops]) atau pola ([pattern]).
class DocxFill {
  /// Letak (0 sampai 1) dan warna tiap titik gradien.
  final List<(double, int)> stops;
  /// Arah gradien searah jarum jam dari kiri ke kanan, derajat.
  final double angle;
  /// Arahnya mengikuti perbandingan sisi bentuk.
  final bool scaled;
  final bool radial;
  /// Titik fokus gradien kotak: jarak dari kiri, atas, kanan, bawah (0 sampai 1).
  final (double, double, double, double)? focus;
  final String? pattern;
  final int front, back;
  const DocxFill(
      {this.stops = const [], this.angle = 0, this.scaled = false, this.radial = false, this.focus, this.pattern, this.front = 0, this.back = 0xFFFFFFFF});
}

class DocxShadow {
  /// Geseran ke kanan dan ke bawah.
  final double dx, dy, blur, opacity;
  final int color;
  const DocxShadow(this.dx, this.dy, this.blur, this.color, this.opacity);
}

/// Bagian gambar yang dipotong, 0 sampai 1 dari tiap sisi.
class DocxCrop {
  final double left, top, right, bottom;
  const DocxCrop([this.left = 0, this.top = 0, this.right = 0, this.bottom = 0]);
}

/// Teks WordArt/tanda air yang ditarik memenuhi bentuknya.
class DocxWordArt {
  final String text;
  final DocxRunStyle style;
  const DocxWordArt(this.text, this.style);
}

enum DocxChartKind { column, bar, line, area, pie, doughnut, scatter }

class DocxChartSeries {
  final DocxChartKind kind;
  final String name;
  final List<double?> values;
  /// Nilai mendatar (hanya grafik sebar).
  final List<double?> xs;
  final int color;
  /// Warna per titik (lingkaran, atau titik yang diwarnai sendiri).
  final Map<int, int> pointColors;
  /// Tebal garis; 0 tanpa garis.
  final double line;
  final bool marker, smooth;
  /// Label nilai / persen / nama kategori di tiap titik.
  final bool showValue, showPercent, showCategory;
  const DocxChartSeries({
    required this.kind,
    required this.name,
    required this.values,
    required this.color,
    this.xs = const [],
    this.pointColors = const {},
    this.line = 2.25,
    this.marker = false,
    this.smooth = false,
    this.showValue = false,
    this.showPercent = false,
    this.showCategory = false,
  });
}

class DocxChart {
  final List<DocxChartSeries> series;
  final List<String> categories;
  final String? title;
  final DocxRunStyle titleStyle, axisStyle, legendStyle;
  /// 'clustered', 'stacked', 'percentStacked', 'standard'.
  final String grouping;
  /// Letak legenda ('b', 't', 'l', 'r') atau null.
  final String? legend;
  final double? min, max, major;
  /// Jarak antarkelompok dan tumpang tindih batang (persen).
  final double gapWidth, overlap;
  /// Warna garis bantu, garis sumbu, latar, dan bingkai; null tidak digambar.
  final int? gridColor, axisColor, background, border;
  final bool showCategories, showValues;
  /// Judul sumbu kategori dan sumbu nilai.
  final String? categoryTitle, valueTitle;
  final String numberFormat;
  final double firstAngle, hole;
  const DocxChart({
    required this.series,
    required this.categories,
    this.title,
    this.titleStyle = const DocxRunStyle(size: 14),
    this.axisStyle = const DocxRunStyle(size: 9),
    this.legendStyle = const DocxRunStyle(size: 9),
    this.grouping = 'clustered',
    this.legend,
    this.min,
    this.max,
    this.major,
    this.gapWidth = 150,
    this.overlap = 0,
    this.gridColor,
    this.axisColor,
    this.background,
    this.border,
    this.showCategories = true,
    this.showValues = true,
    this.categoryTitle,
    this.valueTitle,
    this.numberFormat = 'General',
    this.firstAngle = 0,
    this.hole = 50,
  });
}

/// Garis tepi paragraf atau sel tabel.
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

/// Pindah halaman, atau pindah kolom bila [column].
class DocxPageBreak extends DocxBlock {
  final bool column;
  const DocxPageBreak({this.column = false});
}

/// Garis pemisah di atas catatan akhir.
class DocxNoteSeparator extends DocxBlock {
  final DocxParagraph? paragraph;
  const DocxNoteSeparator(this.paragraph);
}

/// Akhir bagian dokumen; hanya dipakai saat membaca, dipisah menjadi
/// [DocxSection].
class DocxSectionBreak extends DocxBlock {
  DocxSectionBreak();
}

enum DocxAlign { left, center, right, justify }

enum DocxTabAlign { left, center, right, decimal }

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
  /// Gaya label bila berbeda dari teksnya, perataannya terhadap titik mulai,
  /// dan pemisah sesudahnya ('tab', 'space', 'nothing').
  final DocxRunStyle? labelStyle;
  /// Butir berupa gambar.
  final DocxImage? labelImage;
  final DocxAlign labelAlign;
  final String labelSuffix;
  /// Huruf besar di awal paragraf setinggi [dropLines] baris berikutnya;
  /// [dropMargin]: di luar margin kiri. [dropGap]: jaraknya dari teks.
  final int dropLines;
  final bool dropMargin;
  final double dropGap;
  /// Jarak label ke kiri dari tepi teks; negatif bila menjorok ke dalam.
  final double hanging;
  /// Baris paragraf ini tidak ikut dinomori.
  final bool skipLineNumbers;
  /// Ukuran huruf bawaan paragraf (untuk paragraf kosong dan label daftar).
  final DocxRunStyle baseStyle;
  final double? shading;
  final int? shadingColor;
  final DocxBorder? borderTop, borderBottom, borderLeft, borderRight;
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
    this.labelStyle,
    this.labelImage,
    this.labelAlign = DocxAlign.left,
    this.labelSuffix = 'tab',
    this.dropLines = 0,
    this.dropMargin = false,
    this.dropGap = 0,
    this.hanging = 0,
    this.skipLineNumbers = false,
    this.baseStyle = const DocxRunStyle(),
    this.shading,
    this.shadingColor,
    this.borderTop,
    this.borderBottom,
    this.borderLeft,
    this.borderRight,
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
  /// Pasangan huruf seperti "Ta" dirapatkan.
  final bool kerning;
  /// Garis bawah ganda.
  final bool doubleUnderline;
  /// Garis bawah selain garis biasa: 'thick', 'dotted', 'dash', 'wave'.
  final String? underlineKind;
  /// Coret ganda, dan bingkai di sekeliling teks.
  final bool doubleStrike;
  final DocxBorder? border;
  /// Teks dinaikkan (positif) atau diturunkan dari garis dasar, pt.
  final double raise;
  /// Skala lebar huruf.
  final double stretch;
  /// Efek lama Word: 'shadow', 'emboss', atau 'imprint'.
  final String? effect;
  /// Garis luar huruf (warna, tebal), dan apakah bagian dalamnya berwarna.
  final (int, double)? outline;
  final bool filled;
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
    this.kerning = false,
    this.doubleUnderline = false,
    this.underlineKind,
    this.doubleStrike = false,
    this.border,
    this.raise = 0,
    this.stretch = 1,
    this.effect,
    this.outline,
    this.filled = true,
  });
}

extension DocxRunStyleChange on DocxRunStyle {
  /// Gaya yang sama tanpa dinaikkan atau diturunkan.
  DocxRunStyle lowered() => DocxRunStyle(
        bold: bold,
        italic: italic,
        size: size,
        color: color,
        font: font,
        family: family,
        stretch: stretch,
        effect: effect,
        outline: outline,
        filled: filled,
      );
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

/// Rumus matematika; [display] berarti berdiri sendiri di barisnya.
class DocxMath extends DocxInline {
  final MathNode node;
  final DocxRunStyle style;
  final bool display;
  /// Perataan rumus yang berdiri sendiri.
  final DocxAlign align;
  const DocxMath(this.node, this.style, {this.display = false, this.align = DocxAlign.center});
}

class DocxImage extends DocxInline {
  final Uint8List bytes;
  final double width, height;
  /// Ruang tambahan di atas dan bawah gambar sebaris (bayangan, garis tepi).
  final double spaceTop, spaceBottom, spaceLeft, spaceRight;
  /// Bagian yang dipotong; hanya untuk gambar vektor EMF/WMF.
  final DocxCrop crop;
  /// Kepekatan gambar, 0 sampai 1.
  final double opacity;
  const DocxImage(this.bytes, this.width, this.height,
      {this.spaceTop = 0,
      this.spaceBottom = 0,
      this.spaceLeft = 0,
      this.spaceRight = 0,
      this.crop = const DocxCrop(),
      this.opacity = 1});
}

/// Nomor rujukan catatan kaki di teks.
class DocxFootnoteRef extends DocxInline {
  /// Urutan catatan di dokumen, kunci di [DocxDocument.footnotes].
  final int number;
  /// Nomor atau tanda yang tampil ("1", "i", "*").
  final String label;
  final DocxRunStyle style;
  const DocxFootnoteRef(this.number, this.style, [String? label]) : label = label ?? '$number';
}

/// Gambar atau bentuk mengambang di isi dokumen (di depan, di belakang, atau
/// di samping teks), misalnya tanda tangan, stempel, atau kotak teks.

class DocxAnchor extends DocxInline {
  /// Gambar, atau null bila ini kotak teks ([box]).
  final DocxImage? image;
  final DocxTextBox? box;
  /// Tabel mengambang; tingginya diisi saat disusun.
  final DocxTable? table;
  static final _tableHeights = Expando<double>();
  /// Teks mengalir di sampingnya (bungkus persegi/ketat), bukan menumpuk.
  final bool wrap;
  /// Hanya sampai di atas dan di bawahnya, tidak di sampingnya.
  final bool topBottom;
  /// Sisi yang boleh diisi teks: 'bothSides', 'left', 'right', 'largest'.
  final String wrapSide;
  /// Batas bungkus ketat (0 sampai 1 terhadap lebar dan tinggi); kosong
  /// berarti persegi.
  final List<(double, double)> outline;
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
      this.table,
      this.wrap = false,
      this.topBottom = false,
      this.wrapSide = 'bothSides',
      this.outline = const [],
      this.distLeft = 0,
      this.distRight = 0,
      this.distTop = 0,
      this.distBottom = 0});
  double get width => table?.width ?? box?.width ?? image!.width;
  double get height => table == null ? box?.height ?? image!.height : _tableHeights[this] ?? 0;
  set tableHeight(double h) => _tableHeights[this] = h;
}

/// Nomor halaman (PAGE) atau jumlah halaman (NUMPAGES).
class DocxField extends DocxInline {
  final bool total;
  final DocxRunStyle style;
  /// Teks tersimpan dari Word, dipakai bila nomor halaman tidak diketahui.
  final String fallback;
  const DocxField(this.total, this.style, this.fallback);
}

/// Pindah halaman (atau kolom) di tengah paragraf.
class DocxInlineBreak extends DocxInline {
  final bool column;
  const DocxInlineBreak({this.column = false});
}

class DocxTable extends DocxBlock {
  /// Lebar tiap kolom grid.
  final List<double> grid;
  final List<DocxRow> rows;
  /// Tabel punya garis.
  final bool borders;
  final double indent;
  /// Letak tabel di antara margin.
  final DocxAlign align;
  /// Jarak antar-sel; tiap sel lalu punya garis sendiri dan tabelnya
  /// berbingkai [frameTop] dan seterusnya.
  final double spacing;
  final DocxBorder? frameTop, frameLeft, frameBottom, frameRight;
  /// Letak tabel yang mengambang di samping teks, atau null.
  final DocxAnchor? float;
  double get width => grid.fold(0, (a, b) => a + b);
  const DocxTable({
    required this.grid,
    required this.rows,
    this.borders = true,
    this.indent = 0,
    this.align = DocxAlign.left,
    this.spacing = 0,
    this.frameTop,
    this.frameLeft,
    this.frameBottom,
    this.frameRight,
    this.float,
  });
}

class DocxRow {
  final List<DocxCell> cells;
  /// Tinggi baris; tinggi minimal kecuali [exact].
  final double? height;
  final bool exact;
  /// Baris kepala yang diulang di tiap halaman.
  final bool header;
  /// Tidak boleh terpotong halaman.
  final bool cantSplit;
  /// Kolom grid yang dilewati sebelum sel pertama.
  final int skip;
  const DocxRow(this.cells,
      {this.height, this.exact = false, this.header = false, this.cantSplit = false, this.skip = 0});
}

class DocxCell {
  final int span;
  /// Lanjutan sel yang digabung ke atas.
  final bool mergedContinue;
  /// Awal sel yang digabung ke bawah.
  final bool mergedStart;
  final List<DocxBlock> blocks;
  final int? fill;
  final DocxVAlign vAlign;
  /// Arah teks: 0 mendatar, 1 dibaca ke atas, -1 dibaca ke bawah.
  final int turn;
  /// Garis miring dari kiri atas ([slashDown]) atau kiri bawah ([slashUp]).
  final DocxBorder? slashDown, slashUp;
  final double padLeft, padTop, padRight, padBottom;
  final DocxBorder? borderTop, borderLeft, borderBottom, borderRight;
  const DocxCell({
    required this.blocks,
    this.span = 1,
    this.mergedContinue = false,
    this.mergedStart = false,
    this.fill,
    this.vAlign = DocxVAlign.top,
    this.turn = 0,
    this.slashDown,
    this.slashUp,
    this.padLeft = 5.4,
    this.padTop = 0,
    this.padRight = 5.4,
    this.padBottom = 0,
    this.borderTop,
    this.borderLeft,
    this.borderBottom,
    this.borderRight,
  });

  DocxCell withBorders({DocxBorder? top, DocxBorder? left, DocxBorder? bottom, DocxBorder? right}) => DocxCell(
        blocks: blocks,
        span: span,
        mergedContinue: mergedContinue,
        mergedStart: mergedStart,
        fill: fill,
        vAlign: vAlign,
        turn: turn,
        slashDown: slashDown,
        slashUp: slashUp,
        padLeft: padLeft,
        padTop: padTop,
        padRight: padRight,
        padBottom: padBottom,
        borderTop: top,
        borderLeft: left,
        borderBottom: bottom,
        borderRight: right,
      );
}
