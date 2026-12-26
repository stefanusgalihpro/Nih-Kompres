import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'paper_line_finder.dart';

/// Empat sudut kertas dalam koordinat ternormalisasi (0..1), urutan:
/// kiri-atas, kanan-atas, kanan-bawah, kiri-bawah.
class DocumentCorners {
  final List<math.Point<double>> points;

  /// Harus berisi tepat 4 titik.
  const DocumentCorners(this.points);

  static const DocumentCorners full = DocumentCorners([
    math.Point(0, 0),
    math.Point(1, 0),
    math.Point(1, 1),
    math.Point(0, 1),
  ]);

  /// True bila sudutnya praktis seluruh foto (tidak perlu dipotong).
  bool get isFull => _area(points) > 0.97;

  /// True bila ada sudut yang menempel di pinggir foto: kertasnya
  /// kemungkinan belum masuk seluruhnya ke dalam bingkai.
  bool get touchesFrame => points.any((p) => p.x < 0.012 || p.x > 0.988 || p.y < 0.012 || p.y > 0.988);

  DocumentCorners copyWithPoint(int index, math.Point<double> p) {
    final next = [...points];
    next[index] = math.Point(p.x.clamp(0.0, 1.0), p.y.clamp(0.0, 1.0));
    return DocumentCorners(next);
  }

  static double _area(List<math.Point<double>> p) {
    var sum = 0.0;
    for (var i = 0; i < 4; i++) {
      final a = p[i];
      final b = p[(i + 1) % 4];
      sum += a.x * b.y - b.x * a.y;
    }
    return sum.abs() / 2;
  }
}

/// Deteksi tepi kertas sederhana tanpa library tambahan, tetap offline.
///
/// Cara kerja: foto diperkecil dan diubah ke abu-abu, lalu dipisahkan dengan
/// ambang Otsu (kertas biasanya lebih terang dari meja). Komponen terang
/// terbesar dianggap kertas, dan sudutnya diambil dari titik ekstrem.
/// Bidangnya harus benar-benar segi empat. Bila tidak (misalnya terbelah
/// bayangan), dicoba ambang lebih rendah supaya bagian yang teduh ikut.
/// Hasilnya hanya dipakai bila keempat sisinya tepi yang nyata; bila tidak,
/// kertas dicari dari garis tepinya ([PaperLineFinder]). Kartu atau label
/// yang bentuknya tidak persegi dicari dari latarnya. Bila tetap
/// meragukan, kembali ke seluruh foto: lebih baik tidak dipotong daripada
/// tulisan hilang, dan pengguna bisa menggeser sudutnya sendiri.
abstract final class DocumentEdgeDetector {
  /// Versi isolate yang aman dipanggil dari layar: closure hanya membawa [bytes].
  static Future<DocumentCorners> detectInBackground(Uint8List bytes) =>
      Isolate.run(() => detect(bytes));

  static const int _workSize = 320;

  static DocumentCorners detect(Uint8List bytes) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return DocumentCorners.full;
    return detectImage(img.bakeOrientation(decoded));
  }

  static DocumentCorners detectImage(img.Image source) {
    final scale = _workSize / math.max(source.width, source.height);
    final small = scale < 1
        ? img.copyResize(source,
            width: (source.width * scale).round(), height: (source.height * scale).round())
        : source;
    // img.grayscale mengubah gambarnya langsung; [small] tetap berwarna untuk pencari garis.
    final gray = img.gaussianBlur(img.grayscale(small.clone()), radius: 2);
    final w = gray.width;
    final h = gray.height;

    final lum = Uint8List(w * h);
    for (final p in gray) {
      lum[p.y * w + p.x] = p.r.toInt().clamp(0, 255);
    }
    final bright = _otsu(lum);
    final shaded = _otsu(Uint8List.fromList([for (final v in lum) if (v <= bright) v]));
    final lit = _paperAt(lum, w, h, bright);
    final whole = shaded < bright ? _paperAt(lum, w, h, shaded) : null;
    final byLight = lit != null && whole != null && _isLitPartOf(lit, whole) ? whole : lit ?? whole;

    // Bidang terang hanya dipercaya bila keempat sisinya memang tepi yang nyata.
    final finder = PaperLineFinder(small);
    if (byLight != null) {
      final q = [for (final p in byLight.points) math.Point(p.x * (w - 1), p.y * (h - 1))];
      final s = finder.support(q);
      if (s.min >= 0.6 && s.mean >= 0.75 && !finder.cutsSurface(q)) return byLight;
    }
    final byLines = finder.find();
    final outline = finder.outline();
    // Garis lemah yang memotong bendanya berarti bentuknya bukan segi empat.
    bool wrong(List<math.Point<double>> q) =>
        finder.support(q).mean < 0.6 && outline!.isCutBy(q, math.max(w, h) * 0.02);
    final quad = outline != null && (byLines == null || wrong(byLines))
        ? outline.box()
        : byLines;
    if (quad == null) return DocumentCorners.full;
    return DocumentCorners([
      for (final p in quad) math.Point((p.x / (w - 1)).clamp(0.0, 1.0), (p.y / (h - 1)).clamp(0.0, 1.0)),
    ]);
  }

  /// True bila [lit] hanya bagian terang dari kertas [whole] yang terkena
  /// bayangan: keduanya berbagi sedikitnya dua sudut, dan [whole] terlihat
  /// utuh di dalam foto (jadi bukan meja yang terpotong bingkai).
  static bool _isLitPartOf(DocumentCorners lit, DocumentCorners whole) {
    if (whole.touchesFrame) return false;
    var shared = 0;
    for (var i = 0; i < 4; i++) {
      if (lit.points[i].distanceTo(whole.points[i]) < 0.04) shared++;
    }
    return shared >= 2;
  }

  /// Seberapa penuh bidang terang mengisi segi empatnya agar dianggap kertas.
  static const double _minFit = 0.9;

  /// Kertas pada ambang [threshold], atau null bila bentuknya bukan segi empat.
  static DocumentCorners? _paperAt(Uint8List lum, int w, int h, int threshold) {
    final mask = Uint8List(w * h);
    for (var i = 0; i < lum.length; i++) {
      mask[i] = lum[i] > threshold ? 1 : 0;
    }

    final region = _fillHoles(_largestComponent(mask, w, h), w, h);
    final fraction = region.length / (w * h);
    // Terlalu kecil = bukan kertas; hampir semua = kertas memenuhi foto / latar terang.
    if (fraction < 0.15 || fraction > 0.97) return null;

    var tl = region.first, tr = region.first, br = region.first, bl = region.first;
    for (final idx in region) {
      final x = idx % w, y = idx ~/ w;
      if (x + y < tl % w + tl ~/ w) tl = idx;
      if (x + y > br % w + br ~/ w) br = idx;
      if (x - y > tr % w - tr ~/ w) tr = idx;
      if (x - y < bl % w - bl ~/ w) bl = idx;
    }
    if (_fit(region, [tl, tr, br, bl], w) < _minFit) return null;
    math.Point<double> norm(int idx) =>
        math.Point((idx % w) / (w - 1), (idx ~/ w) / (h - 1));
    return DocumentCorners([norm(tl), norm(tr), norm(br), norm(bl)]);
  }

  /// Tulisan dan gambar gelap di dalam kertas dihitung sebagai kertas.
  static List<int> _fillHoles(List<int> region, int w, int h) {
    final state = Uint8List(w * h); // 1 = kertas, 2 = luar kertas
    for (final i in region) {
      state[i] = 1;
    }
    final stack = <int>[];
    void visit(int i) {
      if (state[i] == 0) {
        state[i] = 2;
        stack.add(i);
      }
    }

    for (var x = 0; x < w; x++) {
      visit(x);
      visit((h - 1) * w + x);
    }
    for (var y = 0; y < h; y++) {
      visit(y * w);
      visit(y * w + w - 1);
    }
    while (stack.isNotEmpty) {
      final i = stack.removeLast();
      final x = i % w, y = i ~/ w;
      if (x > 0) visit(i - 1);
      if (x < w - 1) visit(i + 1);
      if (y > 0) visit(i - w);
      if (y < h - 1) visit(i + w);
    }
    return [for (var i = 0; i < state.length; i++) if (state[i] != 2) i];
  }

  /// Kecocokan bidang dengan segi empatnya: irisan dibagi gabungan (0..1).
  static double _fit(List<int> region, List<int> quad, int w) {
    final p = [for (final i in quad) math.Point(i % w, i ~/ w)];
    var area = 0.0;
    for (var k = 0; k < 4; k++) {
      final a = p[k], b = p[(k + 1) % 4];
      area += a.x * b.y - b.x * a.y;
    }
    area = area.abs() / 2;
    var inside = 0;
    for (final i in region) {
      final x = i % w, y = i ~/ w;
      var ok = true;
      for (var k = 0; k < 4 && ok; k++) {
        final a = p[k], b = p[(k + 1) % 4];
        ok = (b.x - a.x) * (y - a.y) - (b.y - a.y) * (x - a.x) >= 0;
      }
      if (ok) inside++;
    }
    final union = math.max(area, inside.toDouble()) + region.length - inside;
    return union <= 0 ? 0 : inside / union;
  }

  /// Memotong dan meluruskan kertas berdasarkan [corners].
  static img.Image straighten(img.Image source, DocumentCorners corners) {
    final w = source.width - 1;
    final h = source.height - 1;
    final p = [for (final c in corners.points) img.Point(c.x * w, c.y * h)];
    double dist(img.Point a, img.Point b) => math.sqrt(math.pow(a.x - b.x, 2) + math.pow(a.y - b.y, 2));
    final outW = math.max(dist(p[0], p[1]), dist(p[3], p[2])).round().clamp(1, 10000);
    final outH = math.max(dist(p[0], p[3]), dist(p[1], p[2])).round().clamp(1, 10000);
    return img.copyRectify(
      source,
      topLeft: p[0],
      topRight: p[1],
      bottomRight: p[2],
      bottomLeft: p[3],
      interpolation: img.Interpolation.linear,
      toImage: img.Image(width: outW, height: outH, numChannels: source.numChannels),
    );
  }

  static int _otsu(Uint8List lum) {
    final hist = List<int>.filled(256, 0);
    for (final v in lum) {
      hist[v]++;
    }
    final total = lum.length;
    if (total == 0) return 0;
    var sum = 0.0;
    for (var i = 0; i < 256; i++) {
      sum += i * hist[i];
    }
    var sumB = 0.0, wB = 0, best = 0.0, threshold = 127;
    for (var t = 0; t < 256; t++) {
      wB += hist[t];
      if (wB == 0) continue;
      final wF = total - wB;
      if (wF == 0) break;
      sumB += t * hist[t];
      final mB = sumB / wB;
      final mF = (sum - sumB) / wF;
      final between = wB * wF * (mB - mF) * (mB - mF);
      if (between > best) {
        best = between;
        threshold = t;
      }
    }
    return threshold;
  }

  static List<int> _largestComponent(Uint8List mask, int w, int h) {
    final seen = Uint8List(w * h);
    var best = <int>[];
    for (var start = 0; start < mask.length; start++) {
      if (mask[start] == 0 || seen[start] == 1) continue;
      final component = <int>[];
      final stack = <int>[start];
      seen[start] = 1;
      while (stack.isNotEmpty) {
        final idx = stack.removeLast();
        component.add(idx);
        final x = idx % w, y = idx ~/ w;
        for (final n in [
          if (x > 0) idx - 1,
          if (x < w - 1) idx + 1,
          if (y > 0) idx - w,
          if (y < h - 1) idx + w,
        ]) {
          if (mask[n] == 1 && seen[n] == 0) {
            seen[n] = 1;
            stack.add(n);
          }
        }
      }
      if (component.length > best.length) best = component;
    }
    return best;
  }
}
