import 'dart:typed_data';
import 'package:pdf/pdf.dart';

/// Membaca jarak khusus antarpasangan huruf ("Ta", "AV") dari tabel GPOS font,
/// dipakai Word bila gaya teksnya menyalakan "Kerning untuk font".
class KerningReader {
  final TtfParser font;
  late final ByteData _d = font.bytes;
  late final List<List<int>> _lookups = _find();
  final Map<int, double> _cache = {};
  KerningReader(this.font);

  /// Tambahan jarak setelah [a] bila diikuti [b], dalam em (biasanya negatif).
  double pair(int a, int b) => _cache[a << 21 | b] ??= _pair(a, b);

  double _pair(int a, int b) {
    final g1 = font.charToGlyphIndexMap[a], g2 = font.charToGlyphIndexMap[b];
    if (g1 == null || g2 == null) return 0;
    var sum = 0;
    try {
      for (final tables in _lookups) {
        for (final t in tables) {
          final v = _value(t, g1, g2);
          if (v != null) {
            sum += v;
            break;
          }
        }
      }
    } on RangeError {
      return 0;
    }
    return sum / font.unitsPerEm;
  }

  /// Subtabel pasangan huruf milik fitur 'kern', per lookup.
  List<List<int>> _find() {
    final gpos = font.tableOffsets['GPOS'];
    if (gpos == null) return const [];
    try {
      final features = gpos + _d.getUint16(gpos + 6), list = gpos + _d.getUint16(gpos + 8);
      final wanted = <int>{};
      for (var i = 0; i < _d.getUint16(features); i++) {
        final r = features + 2 + i * 6;
        if (_d.getUint32(r) != 0x6B65726E) continue;
        final f = features + _d.getUint16(r + 4);
        for (var k = 0; k < _d.getUint16(f + 2); k++) {
          wanted.add(_d.getUint16(f + 4 + k * 2));
        }
      }
      final out = <List<int>>[];
      for (final i in wanted.toList()..sort()) {
        final lookup = list + _d.getUint16(list + 2 + i * 2);
        final type = _d.getUint16(lookup);
        final tables = <int>[];
        for (var k = 0; k < _d.getUint16(lookup + 4); k++) {
          var t = lookup + _d.getUint16(lookup + 6 + k * 2);
          var kind = type;
          if (type == 9) {
            kind = _d.getUint16(t + 2);
            t += _d.getUint32(t + 4);
          }
          if (kind == 2) tables.add(t);
        }
        if (tables.isNotEmpty) out.add(tables);
      }
      return out;
    } on RangeError {
      return const [];
    }
  }

  static int _size(int format) {
    var n = 0;
    for (var f = format; f > 0; f >>= 1) {
      n += f & 1;
    }
    return n * 2;
  }

  /// Letak nilai jarak maju di dalam satu catatan nilai, atau null bila tidak ada.
  static int? _advance(int format) => format & 4 == 0 ? null : _size(format & 3);

  int? _value(int t, int g1, int g2) {
    final index = _coverage(t + _d.getUint16(t + 2), g1);
    if (index < 0) return null;
    final f1 = _d.getUint16(t + 4), f2 = _d.getUint16(t + 6);
    final at = _advance(f1), size = _size(f1) + _size(f2);
    if (_d.getUint16(t) == 1) {
      final set = t + _d.getUint16(t + 10 + index * 2);
      var lo = 0, hi = _d.getUint16(set) - 1;
      while (lo <= hi) {
        final mid = (lo + hi) >> 1, r = set + 2 + mid * (2 + size), g = _d.getUint16(r);
        if (g == g2) return at == null ? 0 : _d.getInt16(r + 2 + at);
        g < g2 ? lo = mid + 1 : hi = mid - 1;
      }
      return null;
    }
    final c1 = _class(t + _d.getUint16(t + 8), g1), c2 = _class(t + _d.getUint16(t + 10), g2);
    final n2 = _d.getUint16(t + 14);
    return at == null ? 0 : _d.getInt16(t + 16 + (c1 * n2 + c2) * size + at);
  }

  int _coverage(int t, int g) {
    final ranges = _d.getUint16(t) == 2;
    var lo = 0, hi = _d.getUint16(t + 2) - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1, r = t + 4 + mid * (ranges ? 6 : 2);
      final from = _d.getUint16(r), to = ranges ? _d.getUint16(r + 2) : from;
      if (g < from) {
        hi = mid - 1;
      } else if (g > to) {
        lo = mid + 1;
      } else {
        return ranges ? _d.getUint16(r + 4) + g - from : mid;
      }
    }
    return -1;
  }

  int _class(int t, int g) {
    if (_d.getUint16(t) == 1) {
      final k = g - _d.getUint16(t + 2);
      return k >= 0 && k < _d.getUint16(t + 4) ? _d.getUint16(t + 6 + k * 2) : 0;
    }
    var lo = 0, hi = _d.getUint16(t + 2) - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1, r = t + 4 + mid * 6;
      if (g < _d.getUint16(r)) {
        hi = mid - 1;
      } else if (g > _d.getUint16(r + 2)) {
        lo = mid + 1;
      } else {
        return _d.getUint16(r + 4);
      }
    }
    return 0;
  }
}
