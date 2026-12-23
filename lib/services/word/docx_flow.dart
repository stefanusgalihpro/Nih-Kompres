import 'dart:math' as math;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Penyusun halaman ala Word: isi mengalir dari kolom ke kolom dan halaman ke
/// halaman, catatan kaki menempati bawah kolom tempat nomornya muncul (dan
/// bersambung bila tidak muat), kolom diseimbangkan sebelum bagian bersambung.
///
/// Semua diputuskan sekali jalan sambil mengisi halaman, jadi dokumen setebal
/// apa pun cukup disusun satu kali.

/// Keadaan yang dibaca widget isi saat disusun.
class FlowState {
  /// Widget yang disusun berada di awal kolom baru (jarak di atasnya hilang).
  bool atTop = false;
  /// Kolom yang sedang diisi; dipakai baris tabel untuk mengenali baris mana
  /// saja yang berada di kolom yang sama.
  int column = 0;
  /// Penampung nomor catatan kaki saat mencari letaknya, atau null.
  List<(int, double)>? marks;
  bool get probing => marks != null;
  /// Geseran mendatar halaman yang sedang digambar (margin cermin).
  double shift = 0;
  /// Penomoran baris halaman yang sedang digambar: dipanggil dengan tepi kiri
  /// kanvas dan garis atas tiap baris, atau null.
  void Function(pw.Context context, double origin, double top)? onLine;
  /// Widget yang memuat nomor catatan kaki.
  final Set<pw.Widget> withNotes = Set.identity();
}

/// Mencatat letak nomor catatan kaki di dalam widget yang memuatnya.
class FlowNoteMark extends pw.PaintObserver {
  final FlowState state;
  final int note;
  FlowNoteMark(this.state, this.note);

  @override
  void observe(pw.Context context, PdfRect box) {
    final m = context.canvas.getTransform().storage;
    final x = box.left + box.width / 2, y = box.bottom + box.height / 2;
    state.marks?.add((note, m[1] * x + m[5] * y + m[13]));
  }
}

/// Widget yang bisa dipotong antarkolom/halaman.
abstract class FlowSpan extends pw.Widget {
  bool get canSplit;
  /// Mulai dari [position] (hasil [end] sebelumnya), atau dari awal bila null.
  void begin(Object? position);
  /// Posisi setelah bagian yang muat, atau null bila sudah habis.
  Object? get end;
  /// Tidak ada bagian yang muat.
  bool get empty;
  /// Batas atas dan bawah baris yang memuat titik [y] (diukur dari atas).
  (double, double) lineAt(double y);
  /// Jarak baris di bawah baris terakhir. Boleh melewati batas bawah halaman,
  /// tetapi harus muat bila di bawahnya ada catatan kaki.
  double get hang => 0;
}

/// Spasi di bawah widget yang ikut dihitung saat menentukan muat atau tidak di
/// kolom yang bercatatan kaki.
abstract interface class FlowAfter {
  double get after;
}

/// Jarak kosong: di ujung kolom yang penuh boleh hilang, tidak pernah
/// memulai halaman baru.
abstract interface class FlowGlue {}

/// Baris tabel: baris kepala diulang di awal kolom berikutnya.
abstract interface class FlowTableRow {
  List<pw.Widget> get repeated;
  /// Dipanggil setiap kali baris ini ditempatkan di kolom.
  void placed(int column);
}

/// Pindah kolom ([column]) atau pindah halaman.
class FlowBreak extends pw.Widget {
  final bool column;
  FlowBreak({this.column = false});

  @override
  void layout(pw.Context context, pw.BoxConstraints constraints, {bool parentUsesSize = false}) {
    box = PdfRect.zero;
  }
}

/// Posisi di dalam daftar widget.
class FlowPosition {
  final int index;
  final Object? inner;
  const FlowPosition(this.index, [this.inner]);
}

/// Satu widget (atau potongannya) yang sudah ditempatkan.
class FlowPlaced {
  final pw.Widget widget;
  final Object? position;
  final pw.BoxConstraints constraints;
  final bool atTop;
  final int column;
  final double y, height;
  const FlowPlaced(this.widget, this.position, this.constraints, this.atTop, this.column, this.y, this.height);

  /// Menggambar dengan tepi atas area di [top] (koordinat PDF).
  void paint(FlowState state, pw.Context context, double left, double top, {bool replay = true}) {
    final w = widget;
    if (replay) {
      state
        ..atTop = atTop
        ..column = column;
      if (w is FlowSpan) w.begin(position);
      w.layout(context, constraints);
      state.atTop = false;
    }
    final b = w.box!;
    w.box = PdfRect(left, top - y - b.height, b.width, b.height);
    w.paint(context);
  }
}

class FlowFill {
  final List<FlowPlaced> placed;
  final double height;
  /// Kelanjutan di kolom berikutnya, atau null bila habis.
  final FlowPosition? next;
  /// Isi berhenti karena pindah kolom/halaman yang ditulis di dokumen.
  final FlowBreak? stop;
  const FlowFill(this.placed, this.height, this.next, [this.stop]);
}

/// Isi satu catatan kaki untuk lebar tertentu.
typedef FlowNoteBuilder = List<pw.Widget> Function(int note, double width);

/// Area catatan kaki di bawah satu kolom.
class FlowNotes {
  final FlowFiller filler;
  final double x, width;
  /// Batas bawah area (diukur dari atas kertas).
  double bottom;
  double height = 0;
  final List<(double, FlowFill)> parts;
  FlowNotes(this.filler, this.x, this.width, this.bottom, [this.height = 0, List<(double, FlowFill)>? parts])
      : parts = parts ?? [];

  FlowNotes copy() => FlowNotes(filler, x, width, bottom, height, [...parts]);

  double heightWith(pw.Context context, Iterable<int> notes) {
    var h = height;
    for (final n in notes) {
      if (h == 0) h = filler.separatorHeight(context, width);
      h += filler.noteHeight(context, n, width);
    }
    return h;
  }

  void add(pw.Context context, int note) => _put(context, filler.noteFill(context, note, width));

  void _put(pw.Context context, FlowFill fill) {
    if (height == 0) height = filler.separatorHeight(context, width);
    parts.add((height, fill));
    height += fill.height;
  }
}

/// Mengisi daftar widget ke dalam ruang setinggi tertentu.
class FlowFiller {
  final FlowState state;
  final FlowNoteBuilder? noteBuilder;
  final pw.Widget Function(double width)? separator;
  FlowFiller(this.state, {this.noteBuilder, this.separator});

  static const _slack = 0.01;

  /// Sedang mencari tinggi kolom seimbang: jarak di ujung ikut dihitung.
  bool balancing = false;

  /// Kelanjutan catatan kaki yang tidak muat di kolom sebelumnya.
  List<(int, FlowPosition)> carried = [];

  final Map<(int, double), List<pw.Widget>> _notes = {};
  final Map<(int, double), FlowFill> _noteFills = {};
  final Map<double, pw.Widget> _separators = {};

  List<pw.Widget> noteWidgets(int note, double width) =>
      _notes[(note, width)] ??= noteBuilder?.call(note, width) ?? const [];

  FlowFill noteFill(pw.Context context, int note, double width) =>
      _noteFills[(note, width)] ??= fill(context, noteWidgets(note, width), const FlowPosition(0), width, double.infinity);

  double noteHeight(pw.Context context, int note, double width) => noteFill(context, note, width).height;

  pw.Widget separatorFor(pw.Context context, double width) {
    final s = _separators[width] ??= separator?.call(width) ?? pw.SizedBox(height: 12);
    if (s.box == null) s.layout(context, pw.BoxConstraints(maxWidth: width));
    return s;
  }

  double separatorHeight(pw.Context context, double width) => separatorFor(context, width).box!.height;

  /// Kelanjutan catatan kaki ditaruh lebih dulu di kolom baru.
  void placeCarried(pw.Context context, FlowNotes notes, double room) {
    final rest = <(int, FlowPosition)>[];
    for (final (note, pos) in carried) {
      final sep = notes.height == 0 ? separatorHeight(context, notes.width) : 0.0;
      final left = room - notes.height - sep;
      if (rest.isNotEmpty || left <= 0) {
        rest.add((note, pos));
        continue;
      }
      final f = fill(context, noteWidgets(note, notes.width), pos, notes.width, left, top: true, force: true);
      notes._put(context, f);
      if (f.next != null) rest.add((note, f.next!));
    }
    carried = rest;
  }

  /// Letak nomor catatan kaki di [w] yang baru disusun, urut dari atas.
  List<(int, double)> _marksOf(pw.Context context, pw.Widget w) {
    if (!state.withNotes.contains(w)) return const [];
    final b = w.box!;
    w.box = PdfRect(0, 0, b.width, b.height);
    final marks = state.marks = [];
    try {
      w.paint(context.copyWith(canvas: PdfGraphics(context.page, PdfStream())));
    } finally {
      state.marks = null;
      w.box = b;
    }
    final seen = <int>{};
    return [
      for (final (n, y) in marks)
        if (seen.add(n)) (n, b.height - y),
    ];
  }

  /// Mengisi [children] mulai [start] ke ruang setinggi [limit]. [top]: ruang
  /// ini awal kolom yang dicapai karena kolom sebelumnya penuh. [force]:
  /// widget pertama tetap ditempatkan walau tidak muat, supaya selalu ada
  /// kemajuan. [notes] menampung catatan kaki kolom ini.
  FlowFill fill(
    pw.Context context,
    List<pw.Widget> children,
    FlowPosition start,
    double width,
    double limit, {
    bool top = false,
    bool force = false,
    FlowNotes? notes,
  }) {
    final placed = <FlowPlaced>[];
    final outer = state.atTop;
    final column = state.column;
    final free = pw.BoxConstraints(maxWidth: width);
    var y = 0.0;
    var used = false; // sudah ada isi yang punya tinggi
    var i = start.index;
    Object? inner = start.inner;

    void layout(pw.Widget w, pw.BoxConstraints c, [Object? at]) {
      state.atTop = top && !used;
      if (w is FlowSpan) w.begin(at);
      w.layout(context, c);
    }

    void put(pw.Widget w, pw.BoxConstraints c, Object? at) {
      final h = w.box!.height;
      placed.add(FlowPlaced(w, at, c, top && !used, column, y, h));
      if (w is FlowTableRow) (w as FlowTableRow).placed(column);
      y += h;
      if (h.abs() > 0.001) used = true;
    }

    FlowFill done(FlowPosition? next, [FlowBreak? stop]) {
      state.atTop = outer;
      return FlowFill(placed, y, next, stop);
    }

    // Baris kepala tabel diulang bila tabel bersambung ke kolom ini.
    if (top && i < children.length) {
      final w = children[i];
      if (w is FlowTableRow) {
        final heads = (w as FlowTableRow).repeated;
        if (heads.isNotEmpty && !heads.contains(w)) {
          for (final h in heads) {
            layout(h, free);
          }
          if (heads.fold(0.0, (a, h) => a + h.box!.height) < limit * 0.5) {
            for (final h in heads) {
              put(h, free, null);
            }
          }
        }
      }
    }
    final headCount = placed.length;

    while (i < children.length) {
      final w = children[i];
      if (w is FlowBreak) return done(FlowPosition(i + 1), w);
      layout(w, free, inner);
      final h = w.box!.height;
      final marks = notes == null ? const <(int, double)>[] : _marksOf(context, w);
      double noted(int count) => notes!.heightWith(context, [for (final m in marks.take(count)) m.$1]);
      final after = notes != null && (notes.height > 0 || marks.isNotEmpty) && w is FlowAfter ? (w as FlowAfter).after : 0.0;
      final whole = notes == null ? 0.0 : noted(marks.length);

      if (y + h + after + whole <= limit + _slack) {
        put(w, free, inner);
        for (final (n, _) in marks) {
          notes!.add(context, n);
        }
        i++;
        inner = null;
        continue;
      }

      if (w is FlowGlue && !balancing) {
        y = math.max(y, limit - (notes?.height ?? 0));
        i++;
        inner = null;
        continue;
      }

      final must = force && placed.length == headCount;
      final span = w is FlowSpan && w.canSplit ? w : null;
      final room = limit - y;

      // Catatan terakhir boleh dipotong: sisanya bersambung ke kolom berikutnya.
      FlowFill? part(double space, int count) {
        final before = noted(count);
        final sep = before == 0 ? separatorHeight(context, notes!.width) : 0.0;
        final left = space - before - sep;
        if (left <= 0) return null;
        final f = fill(context, noteWidgets(marks[count].$1, notes!.width), const FlowPosition(0), notes.width, left);
        return f.placed.any((p) => p.height > 0.001) && f.next != null ? f : null;
      }

      void addNotes(int count, FlowFill? cut) {
        for (final (n, _) in marks.take(count)) {
          notes!.add(context, n);
        }
        if (cut != null) {
          notes!._put(context, cut);
          carried.add((marks[count].$1, cut.next!));
        }
      }

      if (span == null) {
        // Tidak bisa dipotong: pindah ke kolom berikutnya, kecuali cukup
        // catatan kakinya yang dipotong.
        final cut = marks.isEmpty ? null : part(room - h - after, marks.length - 1);
        if (cut == null && !must) return done(FlowPosition(i, inner));
        layout(w, free, inner);
        put(w, free, inner);
        addNotes(cut == null ? marks.length : marks.length - 1, cut);
        i++;
        inner = null;
        if (cut != null || i >= children.length) return done(i < children.length ? FlowPosition(i) : null);
        continue;
      }

      // Tentukan sampai baris mana isi boleh mengisi kolom ini, baris demi
      // baris seperti Word: baris bernomor catatan harus muat bersama
      // catatannya (atau setidaknya awal catatannya).
      final existing = notes?.height ?? 0.0;
      var count = 0;
      FlowFill? cut;
      double? stopAt;
      while (count < marks.length) {
        final (lineTop, lineBottom) = span.lineAt(marks[count].$2);
        var group = count + 1;
        while (group < marks.length && marks[group].$2 < lineBottom) {
          group++;
        }
        // Jarak baris sudah termasuk di batas bawah baris; jangan dihitung dua kali.
        final below = lineBottom >= h - 0.5 ? math.max(0.0, h + after - lineBottom) : 0.0;
        if (lineBottom + below + noted(group) <= room + _slack) {
          count = group;
          continue;
        }
        cut = part(room - lineBottom - below, group - 1);
        if (cut != null) {
          count = group - 1;
          stopAt = lineBottom;
        } else {
          stopAt = lineTop;
        }
        break;
      }
      var most = room - (notes == null ? 0.0 : (count == 0 ? existing : noted(count)));
      if (count > 0 || existing > 0 || cut != null) most -= span.hang;
      if (stopAt != null) most = math.min(most, stopAt);
      // Baris terakhir muat, tetapi spasi sesudahnya tidak.
      if (stopAt == null && after > 0 && h <= most + _slack) most = h - 1;
      final bounded = pw.BoxConstraints(maxWidth: width, maxHeight: math.max(0.01, most));
      layout(span, bounded, inner);
      if (span.empty) {
        if (!must) return done(FlowPosition(i, inner));
        // Lebih tinggi dari satu kolom penuh: tempatkan apa adanya.
        layout(span, free, inner);
        put(span, free, inner);
        addNotes(marks.length, null);
        i++;
        return done(i < children.length ? FlowPosition(i) : null);
      }
      // Kontrol baris yatim bisa menarik baris bernomor ke kolom berikutnya.
      final shown = marks.isEmpty ? const <int>{} : {for (final m in _marksOf(context, span)) m.$1};
      while (count > 0 && !shown.contains(marks[count - 1].$1)) {
        count--;
        cut = null;
      }
      if (cut != null && !shown.contains(marks[count].$1)) cut = null;
      final next = span.end;
      put(span, bounded, inner);
      addNotes(count, cut);
      if (next == null) {
        i++;
        if (cut == null) {
          inner = null;
          continue;
        }
        return done(i < children.length ? FlowPosition(i) : null);
      }
      return done(FlowPosition(i, next));
    }
    return done(null);
  }
}

/// Satu bagian dokumen yang siap disusun.
class FlowRegion {
  /// Ukuran kertas serta jarak header/footer dari tepi kertas.
  final double width, height, headerTop, footerBottom;
  /// Area header dan footer.
  final double left, contentWidth;
  /// Letak kiri dan lebar tiap kolom.
  final List<(double, double)> columns;
  /// Garis tegak di antara kolom.
  final bool rule;
  /// Kolom diseimbangkan (diikuti bagian bersambung).
  final bool balance;
  /// Mulai di halaman baru.
  final bool newPage;
  final int? pageStart;
  /// Mulai di halaman ganjil/genap; [paired]: penomoran selalu bergantian
  /// kiri-kanan, jadi halaman kosong disisipkan bila perlu.
  final bool? startOdd;
  final bool paired;
  /// Geseran isi halaman genap (margin cermin).
  final double mirror;
  /// Bagian sisa ruang yang ditaruh di atas isi (0 atas, 0,5 tengah, 1 bawah).
  final double vAlign;
  /// Digambar sebelum isi (latar) dan sesudahnya (bingkai halaman).
  final void Function(pw.Context context, int local, double shift, {required bool under})? frame;
  /// Nomor baris: menggambar angka [n] di kiri kolom pada garis atas [top].
  final void Function(pw.Context context, int n, double left, double top)? lineNumber;
  final int lineStart;
  final String lineRestart;
  final List<pw.Widget> children;
  final pw.Widget Function(pw.Context context, int local, int number) header, footer;
  /// Lapisan gambar tetap di belakang/depan isi, seukuran kertas.
  final pw.Widget? Function(int local, int number, bool behind) layer;
  const FlowRegion({
    required this.width,
    required this.height,
    required this.headerTop,
    required this.footerBottom,
    required this.left,
    required this.contentWidth,
    required this.columns,
    required this.children,
    required this.header,
    required this.footer,
    required this.layer,
    this.rule = false,
    this.balance = false,
    this.newPage = true,
    this.pageStart,
    this.startOdd,
    this.paired = false,
    this.mirror = 0,
    this.vAlign = 0,
    this.frame,
    this.lineNumber,
    this.lineStart = 1,
    this.lineRestart = 'newPage',
  });
}

class _FlowPage {
  final pw.Context context;
  final FlowRegion region;
  final int local, number;
  double top = 0, bottom = 0;
  final List<(double, double, FlowPlaced)> items = [];
  final List<FlowNotes> notes = [];
  final List<(double, double, double)> rules = [];
  /// Halaman kosong penyeimbang ganjil/genap.
  bool blank = false;
  _FlowPage(this.context, this.region, this.local, this.number);
}

/// Seluruh dokumen sebagai satu "halaman" paket pdf yang membuat halaman
/// sebanyak yang diperlukan.
class FlowDocument extends pw.Page {
  final FlowState state;
  final FlowFiller filler;
  final List<FlowRegion> regions;
  final pw.ThemeData baseTheme;
  final List<_FlowPage> _pages = [];
  static const _maxPages = 5000;

  FlowDocument({required this.state, required this.filler, required this.regions, required this.baseTheme})
      : super(build: (_) => pw.SizedBox());

  late pw.Context _base;
  int _column = 0;
  int _regionFirst = 0;
  /// Nomor halaman yang dimulai ulang oleh bagian bersambung.
  int? _restart;

  _FlowPage _newPage(pw.Document document, FlowRegion r, {required bool first}) {
    if (_pages.length >= _maxPages) throw Exception('Dokumen melebihi $_maxPages halaman.');
    final page = PdfPage(document.document, pageFormat: PdfPageFormat(r.width, r.height));
    final canvas = page.getGraphics()..reset();
    final ctx = _base.copyWith(page: page, canvas: canvas);
    if (first) _regionFirst = _pages.length;
    final local = _pages.length - _regionFirst + 1;
    final before = _restart ?? (_pages.isEmpty ? 0 : _pages.last.number);
    _restart = null;
    var number = first && r.pageStart != null ? r.pageStart! : before + 1;
    if (first && r.startOdd != null && number.isOdd != r.startOdd) number++;
    if (first && _pages.isNotEmpty && number.isOdd == before.isOdd && (r.paired || r.startOdd != null)) {
      // Nomor ganjil selalu di lembar kanan: sisipkan halaman kosong.
      _pages.add(_FlowPage(ctx, r, 0, before + 1)..blank = true);
      return _newPage(document, r, first: true);
    }
    final p = _FlowPage(ctx, r, local, number);
    state.atTop = false;
    final c = pw.BoxConstraints(maxWidth: r.contentWidth);
    final header = r.header(ctx, p.local, p.number)..layout(ctx, c);
    final footer = r.footer(ctx, p.local, p.number)..layout(ctx, c);
    p
      ..top = r.headerTop + header.box!.height
      ..bottom = r.height - r.footerBottom - footer.box!.height;
    _pages.add(p);
    return p;
  }

  /// Area catatan kaki untuk kolom di [x]; kolom yang sama berbagi area.
  FlowNotes _notesFor(_FlowPage page, double x, double width) {
    for (final n in page.notes) {
      if ((n.x - x).abs() < 0.5 && (n.width - width).abs() < 0.5) return n;
    }
    var bottom = page.bottom;
    for (final n in page.notes) {
      if (n.height > 0 && n.x < x + width && x < n.x + n.width) bottom = math.min(bottom, n.bottom - n.height);
    }
    final notes = FlowNotes(filler, x, width, bottom);
    page.notes.add(notes);
    if (filler.carried.isNotEmpty) {
      // Sisakan ruang untuk setidaknya dua baris isi.
      filler.placeCarried(page.context, notes, bottom - page.top - 28);
    }
    return notes;
  }

  @override
  void generate(pw.Document document, {bool insert = true, int? index}) {
    _base = pw.Context(document: document.document).inheritFromAll([baseTheme]);
    var y = 0.0;
    for (final r in regions) {
      var page = _pages.isEmpty || r.newPage ? null : _pages.last;
      if (page == null) {
        page = _newPage(document, r, first: true);
        y = page.top;
      } else {
        _regionFirst = _pages.length - 1;
        _restart = r.pageStart;
      }
      var pos = const FlowPosition(0);
      while (true) {
        final fresh = (y - page!.top).abs() < 0.01;
        final result = _fillPage(page, r, pos, y, fresh);
        if (result.$1 == null) {
          y = result.$2;
          break;
        }
        pos = result.$1!;
        page = _newPage(document, r, first: false);
        y = page.top;
      }
    }
    // Sisa catatan kaki setelah isi habis.
    while (filler.carried.isNotEmpty && regions.isNotEmpty) {
      final r = regions.last;
      final page = _newPage(document, r, first: false);
      _notesFor(page, r.columns.first.$1, r.columns.first.$2);
    }
  }

  /// Mengisi sisa halaman mulai [y] dengan isi bagian [r] dari [pos].
  /// Mengembalikan kelanjutannya (null bila habis) dan batas bawah isinya.
  (FlowPosition?, double) _fillPage(_FlowPage page, FlowRegion r, FlowPosition pos, double y, bool fresh) {
    final ctx = page.context;
    final n = r.columns.length;
    final areas = [for (final (x, w) in r.columns) _notesFor(page, x, w)];

    List<FlowFill> columns(double height, List<FlowNotes> notes, {required bool trial}) {
      final out = <FlowFill>[];
      FlowPosition? at = pos;
      for (var c = 0; c < n && at != null; c++) {
        state.column = trial ? -1 : ++_column;
        final limit = math.min(height, notes[c].bottom - y);
        final f = filler.fill(ctx, r.children, at, r.columns[c].$2, limit,
            // Awal kolom karena kolom/halaman sebelumnya penuh.
            top: c > 0 || (fresh && _pages.length > 1),
            force: !trial && (c > 0 || fresh),
            notes: notes[c]);
        out.add(f);
        at = f.next;
        if (f.stop != null && !f.stop!.column) break;
      }
      return out;
    }

    var height = double.infinity;
    if (r.balance && n > 1) {
      // Tinggi terkecil yang masih memuat semua sisa isi. Percobaan tidak
      // boleh meninggalkan catatan kaki di area sungguhan.
      bool fits(double h) {
        final saved = filler.carried;
        filler.carried = [...saved];
        filler.balancing = true;
        final got = columns(h, [for (final a in areas) a.copy()], trial: true);
        filler.balancing = false;
        final split = filler.carried.length > saved.length;
        filler.carried = saved;
        return got.isNotEmpty && got.last.next == null && !split;
      }

      final most = page.bottom - y;
      if (most > 0 && fits(most)) {
        var low = 0.0, high = most;
        while (high - low > 0.25) {
          final mid = (low + high) / 2;
          fits(mid) ? high = mid : low = mid;
        }
        height = high;
      }
    }

    final got = columns(height, areas, trial: false);
    var used = 0.0;
    for (final (c, f) in got.indexed) {
      for (final p in f.placed) {
        page.items.add((r.columns[c].$1, y, p));
      }
      used = math.max(used, f.height);
    }
    if (r.rule && used > 0) {
      for (var c = 1; c < got.length; c++) {
        if (got[c].placed.isEmpty) continue;
        final (x0, w0) = r.columns[c - 1];
        page.rules.add(((x0 + w0 + r.columns[c].$1) / 2, y, y + used));
      }
    }
    return (got.last.next, y + used);
  }

  @override
  void postProcess(pw.Document document) {
    var line = 0;
    FlowRegion? numbered;
    for (final p in _pages) {
      if (p.blank) continue;
      final ctx = p.context, r = p.region, h = r.height;
      state.atTop = false;
      final shift = state.shift = p.number.isEven ? r.mirror : 0.0;
      r.frame?.call(ctx, p.local, shift, under: true);
      void layer(bool behind) {
        final w = r.layer(p.local, p.number, behind);
        if (w == null) return;
        w.layout(ctx, pw.BoxConstraints.tight(PdfPoint(r.width, h)));
        w.box = PdfRect(0, 0, r.width, h);
        w.paint(ctx);
      }

      void area(pw.Widget w, double Function(double height) bottom) {
        w.layout(ctx, pw.BoxConstraints(maxWidth: r.contentWidth));
        w.box = PdfRect(r.left + shift, bottom(w.box!.height), w.box!.width, w.box!.height);
        w.paint(ctx);
      }

      layer(true);
      area(r.header(ctx, p.local, p.number), (k) => h - r.headerTop - k);
      area(r.footer(ctx, p.local, p.number), (_) => r.footerBottom);
      var spare = 0.0;
      if (r.vAlign > 0 && p.items.isNotEmpty) {
        final end = p.items.fold(0.0, (m, i) => math.max(m, i.$2 + i.$3.y + i.$3.height));
        spare = math.max(0, p.bottom - end) * r.vAlign;
      }
      if (r.lineNumber != null) {
        if (r.lineRestart == 'newPage' || (r.lineRestart == 'newSection' && !identical(numbered, r)) || numbered == null) {
          line = r.lineStart - 1;
        }
        numbered = r;
      }
      for (final (x, y, item) in p.items) {
        if (r.lineNumber case final draw?) state.onLine = (c, origin, top) => draw(c, ++line, x + shift - origin, top);
        item.paint(state, ctx, x + shift, h - y - spare);
      }
      state.onLine = null;
      for (final (x, y0, y1) in p.rules) {
        ctx.canvas
          ..setStrokeColor(PdfColors.black)
          ..setLineWidth(0.75)
          ..drawLine(x + shift, h - y0, x + shift, h - y1)
          ..strokePath();
      }
      for (final n in p.notes) {
        if (n.height == 0) continue;
        final top = h - n.bottom + n.height;
        final sep = filler.separatorFor(ctx, n.width);
        sep.box = PdfRect(n.x + shift, top - sep.box!.height, sep.box!.width, sep.box!.height);
        sep.paint(ctx);
        for (final (dy, fill) in n.parts) {
          for (final item in fill.placed) {
            item.paint(state, ctx, n.x + shift, top - dy);
          }
        }
      }
      layer(false);
      r.frame?.call(ctx, p.local, shift, under: false);
      state.shift = 0;
    }
  }
}
