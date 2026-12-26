import 'dart:math' as math;
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'object_outline.dart';

/// Mencari kertas dari garis tepinya, bukan dari terangnya.
///
/// Perubahan terang dihitung secara relatif (logaritma), sehingga tepi di
/// bagian yang teduh terbaca sama jelasnya dengan tepi di bagian terang.
/// Bayangan sendiri tepinya lembut, jadi jarang terbaca sebagai garis.
class PaperLineFinder {
  final int w;
  final int h;

  /// Arah tegak lurus tepi di tiap piksel; panjang 0 berarti bukan tepi.
  final Float32List _nx;
  final Float32List _ny;

  /// Terang (logaritma) dan dua selisih warna tiap piksel.
  final List<Float32List> _planes;

  /// Tepi yang cukup jelas untuk ikut menentukan letak garis.
  final Uint8List _strong;

  /// Kuat perubahan di tiap piksel.
  final Float32List _mag;

  PaperLineFinder._(this.w, this.h, this._nx, this._ny, this._strong, this._planes, this._mag);

  /// Tepi samar (sebagian dari batas jelas) tetap dihitung saat menilai sisi.
  static const double _faint = 0.5;
  static const double _floor = 0.15;
  static const double _minMean = 0.55;
  static const double _minSide = 0.3;
  static const double _minArea = 0.15;
  static const double _nearby = 0.05;
  static const double _sure = 0.75;
  static const double _margin = 0.03;
  static const int _linesPerAxis = 30;
  static const int _maxTries = 200;

  /// [small] adalah foto yang sudah diperkecil.
  factory PaperLineFinder(img.Image small) {
    final w = small.width, h = small.height;
    final soft = img.gaussianBlur(small.clone(), radius: 3);
    final planes = List.generate(3, (_) => Float32List(w * h));
    for (final p in soft) {
      final i = p.y * w + p.x;
      // Terang relatif, lalu dua selisih warna yang tidak ikut berubah saat teduh.
      final y = 0.3 * p.r + 0.59 * p.g + 0.11 * p.b;
      planes[0][i] = math.log(y + 12);
      planes[1][i] = 0.5 * (p.r - p.b) / (y + 40);
      planes[2][i] = 0.5 * (p.r - p.g) / (y + 40);
    }
    final gx = Float32List(w * h), gy = Float32List(w * h), mag = Float32List(w * h);
    for (var y = 1; y < h - 1; y++) {
      for (var x = 1; x < w - 1; x++) {
        final i = y * w + x;
        for (final c in planes) {
          final dx = c[i - w + 1] + 2 * c[i + 1] + c[i + w + 1] - c[i - w - 1] - 2 * c[i - 1] - c[i + w - 1];
          final dy = c[i + w - 1] + 2 * c[i + w] + c[i + w + 1] - c[i - w - 1] - 2 * c[i - w] - c[i - w + 1];
          final m = math.sqrt(dx * dx + dy * dy);
          if (m > mag[i]) {
            mag[i] = m;
            gx[i] = dx;
            gy[i] = dy;
          }
        }
      }
    }
    final sorted = Float32List.fromList(mag)..sort();
    final limit = math.max(0.22, sorted[(sorted.length * 0.80).floor()]);
    final faint = math.max(_floor, limit * _faint);
    final nx = Float32List(w * h), ny = Float32List(w * h), strong = Uint8List(w * h);
    for (var y = 1; y < h - 1; y++) {
      for (var x = 1; x < w - 1; x++) {
        final i = y * w + x;
        final m = mag[i];
        if (m < faint) continue;
        // Hanya puncak perubahan yang dipakai, supaya garisnya tipis.
        final ux = gx[i] / m, uy = gy[i] / m;
        final step = uy.round() * w + ux.round();
        if (mag[i + step] > m || mag[i - step] > m) continue;
        nx[i] = ux;
        ny[i] = uy;
        if (m >= limit) strong[i] = 1;
      }
    }
    return PaperLineFinder._(w, h, nx, ny, strong, planes, mag);
  }

  /// Nomor bidang rata tiap piksel: piksel bertetangga tanpa tepi di
  /// antaranya bernomor sama. 0 berarti tepi.
  late final Int32List _surfaces = _labelSurfaces();

  /// Perubahan sekecil ini belum memisahkan dua permukaan.
  static const double _seam = 0.3;

  /// Bidang sekecil ini (terhadap foto) terlalu kecil untuk dijadikan bukti.
  static const double _minSurface = 0.02;

  /// Selisih warna yang masih wajar untuk satu lembar kertas.
  static const double _sameTint = 0.04;

  Int32List _labelSurfaces() {
    final label = Int32List(w * h);
    var next = 0;
    final stack = <int>[];
    void visit(int i) {
      if (label[i] == 0 && _mag[i] < _seam) {
        label[i] = next;
        stack.add(i);
      }
    }

    for (var y = 1; y < h - 1; y++) {
      for (var x = 1; x < w - 1; x++) {
        if (label[y * w + x] != 0 || _mag[y * w + x] >= _seam) continue;
        next++;
        visit(y * w + x);
        while (stack.isNotEmpty) {
          final i = stack.removeLast();
          final cx = i % w, cy = i ~/ w;
          if (cx > 1) visit(i - 1);
          if (cx < w - 2) visit(i + 1);
          if (cy > 1) visit(i - w);
          if (cy < h - 2) visit(i + w);
        }
      }
    }
    return label;
  }

  /// True bila kertas di dalam [q] masih menyambung ke luar tanpa terputus
  /// tepi. Contohnya garis yang jatuh di pinggir gambar pada kertas itu,
  /// padahal pinggiran putihnya masih berlanjut di samping gambar.
  bool cutsSurface(List<math.Point<double>> q) {
    final slack = math.max(w, h) * 0.02;
    final inside = <int, _Patch>{}, outside = <int, _Patch>{};
    // Cukup satu dari sembilan piksel; yang dicari bidang yang luas.
    for (var y = 1; y < h - 1; y += 3) {
      for (var x = 1; x < w - 1; x += 3) {
        final at = y * w + x;
        final id = _surfaces[at];
        if (id == 0) continue;
        var depth = double.infinity;
        for (var i = 0; i < 4; i++) {
          final a = q[i], b = q[(i + 1) % 4];
          final d = ((b.x - a.x) * (y - a.y) - (b.y - a.y) * (x - a.x)) / math.max(a.distanceTo(b), 1);
          if (d < depth) depth = d;
        }
        if (depth > slack) {
          (inside[id] ??= _Patch()).add(_planes, at);
        } else if (depth < -slack) {
          (outside[id] ??= _Patch()).add(_planes, at);
        }
      }
    }
    final enough = w * h * _minSurface / 9;
    return inside.entries.any((e) {
      final other = outside[e.key];
      return other != null && e.value.count > enough && other.count > enough && e.value.tintGap(other) < _sameTint;
    });
  }

  /// Benda utuh di tengah foto, bila latarnya terlihat di sekelilingnya.
  ObjectOutline? outline() => ObjectOutline.find(_mag, _planes[0], _planes[1], w, h);

  /// Bagian sisi a-b (0..1) yang benar-benar menempel pada garis tepi.
  double sideSupport(math.Point<double> a, math.Point<double> b) {
    final dx = b.x - a.x, dy = b.y - a.y;
    final len = math.sqrt(dx * dx + dy * dy);
    if (len < 8) return 0;
    final px = -dy / len, py = dx / len;
    final n = (len / 2).ceil();
    var hit = 0;
    for (var k = 0; k < n; k++) {
      final t = (k + 0.5) / n;
      final cx = a.x + dx * t, cy = a.y + dy * t;
      if (_touches(cx, cy, px, py)) hit++;
    }
    return hit / n;
  }

  /// True bila di sekitar titik ini ada tepi yang searah dengan garisnya.
  bool _touches(double cx, double cy, double px, double py) {
    for (final o in const [0, 1, -1, 2, -2]) {
      final x = (cx + px * o).round(), y = (cy + py * o).round();
      if (x < 0 || y < 0 || x >= w || y >= h) continue;
      final i = y * w + x;
      if ((_nx[i] * px + _ny[i] * py).abs() > 0.92) return true;
    }
    return false;
  }

  /// Jumlah tepi yang tersentuh sepanjang garis, dijumlah berurutan supaya
  /// dukungan potongan mana pun langsung diketahui.
  Int32List _profile(_Line l) {
    final n = l.flat ? w : h;
    final sum = Int32List(n + 1);
    for (var k = 0; k < n; k++) {
      final at = l.at(k.toDouble());
      sum[k + 1] = sum[k] + (_touches(l.flat ? k.toDouble() : at, l.flat ? at : k.toDouble(), l.c, l.s) ? 1 : 0);
    }
    return sum;
  }

  static double _part(Int32List profile, double from, double to) {
    final a = from.round().clamp(0, profile.length - 1), b = to.round().clamp(0, profile.length - 1);
    return b - a < 8 ? 0 : (profile[b] - profile[a]) / (b - a);
  }

  /// Nilai segi empat: rata-rata dan sisi terlemahnya.
  ({double mean, double min}) support(List<math.Point<double>> q) {
    var sum = 0.0, low = 1.0;
    for (var i = 0; i < 4; i++) {
      final s = sideSupport(q[i], q[(i + 1) % 4]);
      sum += s;
      if (s < low) low = s;
    }
    return (mean: sum / 4, min: low);
  }

  /// Segi empat terbaik dalam piksel (kiri-atas, kanan-atas, kanan-bawah,
  /// kiri-bawah), atau null bila tidak ada yang meyakinkan.
  List<math.Point<double>>? find() {
    final (rows, cols) = _lines();
    final rowHits = [for (final l in rows) _profile(l)], colHits = [for (final l in cols) _profile(l)];
    final found = <({double score, List<int> pick, List<math.Point<double>> quad})>[];
    for (var a = 0; a < rows.length; a++) {
      for (var b = 0; b < rows.length; b++) {
        if (rows[a].mid(w, h) >= rows[b].mid(w, h)) continue;
        for (var c = 0; c < cols.length; c++) {
          for (var d = 0; d < cols.length; d++) {
            if (cols[c].mid(w, h) >= cols[d].mid(w, h)) continue;
            final q = [
              rows[a].cross(cols[c]),
              rows[a].cross(cols[d]),
              rows[b].cross(cols[d]),
              rows[b].cross(cols[c]),
            ];
            final area = _areaIfSane(q);
            if (area < _minArea) continue;
            final weight = math.pow(area, 0.5).toDouble();
            final top = _part(rowHits[a], q[0].x, q[1].x), bottom = _part(rowHits[b], q[3].x, q[2].x);
            final left = _part(colHits[c], q[0].y, q[3].y), right = _part(colHits[d], q[1].y, q[2].y);
            final low = math.min(math.min(top, bottom), math.min(left, right));
            final mean = (top + bottom + left + right) / 4;
            if (low < _minSide || mean < _minMean) continue;
            final score = weight * (mean + low) / 2;
            found.add((score: score, pick: [a, b, c, d], quad: q));
          }
        }
      }
    }
    // Dari nilai tertinggi: yang pertama memuat kertas utuh yang dipakai.
    found.sort((a, b) => b.score.compareTo(a.score));
    final tooSmall = <List<math.Point<double>>>[];
    List<int>? best;
    for (final f in found.take(_maxTries)) {
      // Bagian dari bidang yang sudah terbukti memotong kertas pasti juga memotong.
      if (tooSmall.any((q) => _within(f.quad, q))) continue;
      if (!_enclosesPaper(f.quad)) continue;
      if (cutsSurface(f.quad)) {
        tooSmall.add(f.quad);
        continue;
      }
      best = f.pick;
      break;
    }
    if (best == null) return null;

    // Bila di luar sisi yang terpilih ada tepi lain yang hampir berimpit dan
    // sama jelasnya, pakai yang luar supaya tulisan di pinggir tidak hilang.
    int outer(List<_Line> lines, List<Int32List> hits, int pick, double from, double to, int side) {
      final span = lines[pick].flat ? h : w;
      final own = _part(hits[pick], from, to);
      var chosen = pick, reach = 0.0;
      for (var i = 0; i < lines.length; i++) {
        final start = (lines[i].at(from) - lines[pick].at(from)) * side;
        final end = (lines[i].at(to) - lines[pick].at(to)) * side;
        if (start < -1 || end < -1 || start > span * _nearby || end > span * _nearby) continue;
        if (start + end <= reach || _part(hits[i], from, to) < own * 0.85) continue;
        chosen = i;
        reach = start + end;
      }
      return chosen;
    }

    final [a, b, c, d] = best;
    final x0 = cols[c].mid(w, h), x1 = cols[d].mid(w, h), y0 = rows[a].mid(w, h), y1 = rows[b].mid(w, h);
    final top = rows[outer(rows, rowHits, a, x0, x1, -1)], bottom = rows[outer(rows, rowHits, b, x0, x1, 1)];
    final left = cols[outer(cols, colHits, c, y0, y1, -1)], right = cols[outer(cols, colHits, d, y0, y1, 1)];
    final q = [top.cross(left), top.cross(right), bottom.cross(right), bottom.cross(left)];

    // Sisi yang tepinya kurang jelas (sobek, tertutup, sangat gelap) diberi
    // jarak aman ke luar.
    double slack(int i, int span) => sideSupport(q[i], q[(i + 1) % 4]) < _sure ? span * _margin : 0;
    final up = slack(0, h), east = slack(1, w), down = slack(2, h), west = slack(3, w);
    return [
      math.Point(q[0].x - west, q[0].y - up),
      math.Point(q[1].x + east, q[1].y - up),
      math.Point(q[2].x + east, q[2].y + down),
      math.Point(q[3].x - west, q[3].y + down),
    ];
  }

  /// True bila [q] seluruhnya berada di dalam [outer], dengan sedikit kelonggaran.
  static bool _within(List<math.Point<double>> q, List<math.Point<double>> outer) {
    for (var i = 0; i < 4; i++) {
      final a = outer[i], b = outer[(i + 1) % 4];
      final len = math.max(a.distanceTo(b), 1);
      if (q.any((p) => ((b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x)) / len < -3)) return false;
    }
    return true;
  }

  /// Membedakan kertas dari tabel atau gambar yang tercetak di dalamnya.
  ///
  /// Garis tabel berwarna sama di kedua sisinya, dan gambar biasanya lebih
  /// gelap dari kertas di sekelilingnya. Tepi kertas memisahkan dua permukaan.
  bool _enclosesPaper(List<math.Point<double>> q) {
    var total = 0, same = 0, darker = 0;
    for (var i = 0; i < 4; i++) {
      final a = q[i], b = q[(i + 1) % 4];
      final dx = b.x - a.x, dy = b.y - a.y;
      final len = math.sqrt(dx * dx + dy * dy);
      final px = -dy / len, py = dx / len; // mengarah ke dalam
      final n = (len / 3).ceil();
      for (var k = 0; k < n; k++) {
        final t = 0.05 + 0.9 * (k + 0.5) / n;
        final x = a.x + dx * t, y = a.y + dy * t;
        final inside = _surface(x, y, px, py), outside = _surface(x, y, -px, -py);
        if (inside < 0 || outside < 0) continue;
        total++;
        final light = _planes[0][inside] - _planes[0][outside];
        final tint = math.max((_planes[1][inside] - _planes[1][outside]).abs(), (_planes[2][inside] - _planes[2][outside]).abs());
        if (light.abs() < 0.12 && tint < 0.1) {
          same++;
        } else if (light < -0.12) {
          darker++;
        }
      }
    }
    return total > 0 && same < total * 0.45 && darker < total * 0.35;
  }

  /// Piksel paling terang di jalur pendek dari (x, y): warna permukaannya,
  /// bukan tulisan yang kebetulan ada di situ. -1 bila di luar foto.
  int _surface(double x, double y, double px, double py) {
    var best = -1;
    for (var o = 4; o <= 13; o++) {
      final i = _index(x + px * o, y + py * o);
      if (i >= 0 && (best < 0 || _planes[0][i] > _planes[0][best])) best = i;
    }
    return best;
  }

  int _index(double x, double y) {
    final px = x.round(), py = y.round();
    return px < 0 || py < 0 || px >= w || py >= h ? -1 : py * w + px;
  }

  /// Luas terhadap foto, atau 0 bila bentuknya mustahil untuk selembar kertas.
  double _areaIfSane(List<math.Point<double>> q) {
    for (final p in q) {
      if (p.x < -2 || p.y < -2 || p.x > w + 1 || p.y > h + 1) return 0;
    }
    var area = 0.0;
    for (var i = 0; i < 4; i++) {
      final a = q[i], b = q[(i + 1) % 4], c = q[(i + 2) % 4];
      area += a.x * b.y - b.x * a.y;
      final ux = a.x - b.x, uy = a.y - b.y, vx = c.x - b.x, vy = c.y - b.y;
      final cos = (ux * vx + uy * vy) / math.sqrt((ux * ux + uy * uy) * (vx * vx + vy * vy) + 1e-9);
      if (cos.abs() > 0.5) return 0; // sudut di luar 60..120 derajat
    }
    return area / 2 / (w * h);
  }

  /// Garis terkuat, dipisah menjadi yang mendatar dan yang tegak.
  (List<_Line>, List<_Line>) _lines() {
    const steps = 180;
    final cos = Float64List(steps), sin = Float64List(steps);
    for (var t = 0; t < steps; t++) {
      cos[t] = math.cos(t * math.pi / steps);
      sin[t] = math.sin(t * math.pi / steps);
    }
    final reach = math.sqrt(w * w + h * h).ceil() + 2;
    final bins = 2 * reach + 1;
    final votes = Int32List(steps * bins);
    for (var i = 0; i < _nx.length; i++) {
      final ux = _nx[i], uy = _ny[i];
      if (_strong[i] == 0) continue;
      final x = i % w, y = i ~/ w;
      final angle = (math.atan2(uy, ux) * steps / math.pi).round();
      for (var k = -6; k <= 6; k++) {
        final t = (angle + k) % steps;
        votes[t * bins + (x * cos[t] + y * sin[t]).round() + reach]++;
      }
    }

    List<_Line> strongest(bool Function(int t) wanted) {
      final found = <_Line>[];
      final cells = [
        for (var t = 0; t < steps; t++)
          if (wanted(t))
            for (var r = t * bins; r < (t + 1) * bins; r++)
              if (votes[r] >= 18) r
      ]..sort((a, b) => votes[b].compareTo(votes[a]));
      for (final cell in cells) {
        final t = cell ~/ bins;
        final line = _Line(cos[t], sin[t], (cell % bins - reach).toDouble());
        if (found.any((f) => f.near(line, w, h))) continue;
        found.add(line);
        if (found.length == _linesPerAxis) break;
      }
      return found;
    }

    return (strongest((t) => t > 50 && t < 130), strongest((t) => t < 40 || t > 140));
  }
}

/// Sebagian dari satu permukaan: jumlah piksel dan warna rata-ratanya.
class _Patch {
  int count = 0;
  double _a = 0;
  double _b = 0;

  void add(List<Float32List> planes, int i) {
    count++;
    _a += planes[1][i];
    _b += planes[2][i];
  }

  double tintGap(_Patch o) =>
      math.max((_a / count - o._a / o.count).abs(), (_b / count - o._b / o.count).abs());
}

/// Garis x*c + y*s = r.
class _Line {
  final double c;
  final double s;
  final double r;
  const _Line(this.c, this.s, this.r);

  bool get flat => s.abs() > c.abs();

  /// Letak garis di posisi [at]: tinggi untuk garis datar, x untuk garis tegak.
  double at(double at) => flat ? (r - at * c) / s : (r - at * s) / c;

  double mid(int w, int h) => at(flat ? w / 2 : h / 2);

  bool near(_Line o, int w, int h) {
    final span = flat ? w : h;
    return (at(span * 0.1) - o.at(span * 0.1)).abs() < 4 && (at(span * 0.9) - o.at(span * 0.9)).abs() < 4;
  }

  math.Point<double> cross(_Line o) {
    final det = c * o.s - o.c * s;
    if (det.abs() < 1e-6) return const math.Point(-1e6, -1e6);
    return math.Point((r * o.s - o.r * s) / det, (c * o.r - o.c * r) / det);
  }
}
