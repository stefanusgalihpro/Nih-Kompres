import 'dart:math' as math;
import 'dart:typed_data';

/// Mencari benda utuh di tengah foto dari latarnya.
///
/// Dipakai untuk kartu, label, atau kemasan yang bentuknya tidak persegi
/// sehingga keempat garis tepinya tidak lengkap. Latar ditelusuri dari
/// pinggir foto sampai bertemu tepi; yang tersisa di tengah adalah bendanya.
class ObjectOutline {
  /// Titik-titik terluar benda, berurutan mengelilinginya.
  final List<math.Point<double>> hull;

  const ObjectOutline._(this.hull);

  /// Perubahan sekecil ini masih dianggap latar yang sama.
  static const double _edge = 0.25;

  /// Jalur sisa yang lebih tipis dari dua kali ini (tepi bayangan, serat
  /// kayu, rantai) bukan bagian dari benda.
  static const int _thin = 5;

  /// Latar dengan warna sepekat ini (kayu, kain) bukan kertas.
  static const double _vivid = 0.17;

  /// [mag] adalah kuat tepi, [light] logaritma terang, dan [tint] selisih
  /// merah-biru tiap piksel.
  /// Null bila tidak ada satu benda utuh yang dikelilingi latar.
  static ObjectOutline? find(Float32List mag, Float32List light, Float32List tint, int w, int h) {
    final n = w * h;
    final back = Uint8List(n);
    final stack = <int>[];
    void visit(int i) {
      if (back[i] == 0 && mag[i] < _edge) {
        back[i] = 1;
        stack.add(i);
      }
    }

    for (var x = 1; x < w - 1; x++) {
      visit(w + x);
      visit((h - 2) * w + x);
    }
    for (var y = 1; y < h - 1; y++) {
      visit(y * w + 1);
      visit(y * w + w - 2);
    }
    while (stack.isNotEmpty) {
      final i = stack.removeLast();
      final x = i % w, y = i ~/ w;
      if (x > 0) visit(i - 1);
      if (x < w - 1) visit(i + 1);
      if (y > 0) visit(i - w);
      if (y < h - 1) visit(i + w);
    }

    // Buang jalur tipis: kikis dulu, ambil bidang terbesar, lalu kembalikan.
    final core = _shrink(back, w, h);
    final body = _largest(core, w, h);
    if (body.length < n * 0.1) return null;
    var minX = w, maxX = 0, minY = h, maxY = 0;
    final solid = Uint8List(n);
    for (final i in body) {
      solid[i] = 1;
      final x = i % w, y = i ~/ w;
      minX = math.min(minX, x);
      maxX = math.max(maxX, x);
      minY = math.min(minY, y);
      maxY = math.max(maxY, y);
    }
    const gap = _thin + 3;
    if (minX < gap || minY < gap || maxX > w - 1 - gap || maxY > h - 1 - gap) return null;

    final hull = _hull([for (final i in body) math.Point((i % w).toDouble(), (i ~/ w).toDouble())]);
    if (body.length < _area(hull) * 0.8) return null;

    // Gambar yang tercetak di halaman tidak lebih terang dari kertasnya.
    // Bila bendanya tidak punya bagian yang lebih terang dan latarnya pucat,
    // latarnya mungkin justru kertas, jadi jangan dipotong.
    var vivid = 0.0;
    final inside = <double>[], outside = <double>[];
    for (var i = 0; i < n; i += 3) {
      if (solid[i] == 1) {
        inside.add(light[i]);
      } else if (back[i] == 1) {
        outside.add(light[i]);
        vivid += tint[i].abs();
      }
    }
    if (outside.length < n * 0.02) return null;
    double high(List<double> v) => (v..sort())[(v.length * 0.9).floor()];
    if (vivid < _vivid * outside.length && high(inside) < high(outside) + 0.15) return null;
    return ObjectOutline._(hull);
  }

  /// Bagian garis luar benda yang jatuh jauh di luar [quad].
  bool isCutBy(List<math.Point<double>> quad, double slack) {
    for (final p in hull) {
      for (var i = 0; i < 4; i++) {
        final a = quad[i], b = quad[(i + 1) % 4];
        final d = ((b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x)) / math.max(a.distanceTo(b), 1);
        if (d < -slack) return true;
      }
    }
    return false;
  }

  /// Persegi panjang terkecil yang memuat seluruh benda (kiri-atas,
  /// kanan-atas, kanan-bawah, kiri-bawah), termasuk pinggir yang dikikis.
  List<math.Point<double>> box() {
    var best = double.infinity;
    var corners = const <math.Point<double>>[];
    for (var i = 0; i < hull.length; i++) {
      final a = hull[i], b = hull[(i + 1) % hull.length];
      final len = a.distanceTo(b);
      if (len < 1e-6) continue;
      // Sumbu dipilih yang paling dekat mendatar supaya urutan sudutnya tetap.
      var ux = (b.x - a.x) / len, uy = (b.y - a.y) / len;
      if (ux.abs() < uy.abs()) (ux, uy) = (uy, -ux);
      if (ux < 0) (ux, uy) = (-ux, -uy);
      var u0 = double.infinity, u1 = -double.infinity, v0 = double.infinity, v1 = -double.infinity;
      for (final p in hull) {
        final u = p.x * ux + p.y * uy, v = -p.x * uy + p.y * ux;
        u0 = math.min(u0, u);
        u1 = math.max(u1, u);
        v0 = math.min(v0, v);
        v1 = math.max(v1, v);
      }
      final area = (u1 - u0) * (v1 - v0);
      if (area >= best) continue;
      best = area;
      const m = _thin + 2.0;
      math.Point<double> at(double u, double v) => math.Point(u * ux - v * uy, u * uy + v * ux);
      corners = [at(u0 - m, v0 - m), at(u1 + m, v0 - m), at(u1 + m, v1 + m), at(u0 - m, v1 + m)];
    }
    return corners;
  }

  /// 1 untuk piksel yang seluruh sekitarnya (jarak [_thin]) bukan latar.
  static Uint8List _shrink(Uint8List back, int w, int h) {
    final sum = Int32List((w + 1) * (h + 1));
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        sum[(y + 1) * (w + 1) + x + 1] =
            back[y * w + x] + sum[y * (w + 1) + x + 1] + sum[(y + 1) * (w + 1) + x] - sum[y * (w + 1) + x];
      }
    }
    final out = Uint8List(w * h);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final x0 = math.max(0, x - _thin), x1 = math.min(w, x + _thin + 1);
        final y0 = math.max(0, y - _thin), y1 = math.min(h, y + _thin + 1);
        final hits = sum[y1 * (w + 1) + x1] - sum[y0 * (w + 1) + x1] - sum[y1 * (w + 1) + x0] + sum[y0 * (w + 1) + x0];
        if (hits == 0) out[y * w + x] = 1;
      }
    }
    return out;
  }

  static List<int> _largest(Uint8List mask, int w, int h) {
    final left = Uint8List.fromList(mask);
    var best = <int>[];
    for (var s = 0; s < left.length; s++) {
      if (left[s] == 0) continue;
      left[s] = 0;
      final part = <int>[s];
      for (var k = 0; k < part.length; k++) {
        final i = part[k], x = i % w;
        void take(int j) {
          if (left[j] == 1) {
            left[j] = 0;
            part.add(j);
          }
        }

        if (x > 0) take(i - 1);
        if (x < w - 1) take(i + 1);
        if (i >= w) take(i - w);
        if (i < w * (h - 1)) take(i + w);
      }
      if (part.length > best.length) best = part;
    }
    return best;
  }

  static double _area(List<math.Point<double>> p) {
    var sum = 0.0;
    for (var i = 0; i < p.length; i++) {
      final a = p[i], b = p[(i + 1) % p.length];
      sum += a.x * b.y - b.x * a.y;
    }
    return sum.abs() / 2;
  }

  static List<math.Point<double>> _hull(List<math.Point<double>> points) {
    points.sort((a, b) => a.x == b.x ? a.y.compareTo(b.y) : a.x.compareTo(b.x));
    List<math.Point<double>> half(Iterable<math.Point<double>> from) {
      final out = <math.Point<double>>[];
      for (final p in from) {
        while (out.length > 1) {
          final a = out[out.length - 2], b = out.last;
          if ((b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x) > 0) break;
          out.removeLast();
        }
        out.add(p);
      }
      return out..removeLast();
    }

    return [...half(points), ...half(points.reversed)];
  }
}
