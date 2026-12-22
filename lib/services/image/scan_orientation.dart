import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' show Offset;
import 'package:image/image.dart' as img;
import '../ocr/ocr_service.dart';
import 'document_edge_detector.dart';

/// Menebak arah tulisan halaman scan, supaya dokumen mendatar yang difoto
/// dengan HP tegak tidak tersimpan miring. Semua dibaca di HP.
///
/// Pengenal teks bisa membaca tulisan miring, jadi yang dipakai bukan jumlah
/// huruf terbaca, melainkan arah baca tiap baris (dari titik sudut baris).
abstract final class ScanOrientation {
  /// Jumlah putaran 90° searah jarum jam yang membuat tulisan tegak (0 sampai 3).
  /// Mengembalikan 0 bila tidak yakin.
  static Future<int> guessTurns(Uint8List bytes, DocumentCorners corners, String workDir) async {
    final preview = await Isolate.run(() => _preview(bytes, corners));
    if (preview == null) return 0;
    final path = '$workDir/orient_${DateTime.now().microsecondsSinceEpoch}.jpg';
    await File(path).writeAsBytes(preview);
    final ocr = OcrService();
    try {
      return turnsFor((await ocr.read(path)).lines);
    } finally {
      await ocr.close();
      if (File(path).existsSync()) File(path).deleteSync();
    }
  }

  /// Arah baca dominan, ditimbang dengan panjang teks tiap baris.
  static int turnsFor(List<OcrLine> lines) {
    var right = 0.0, down = 0.0, left = 0.0, up = 0.0, chars = 0;
    for (final l in lines) {
      final n = RegExp(r'[A-Za-z0-9]').allMatches(l.text).length;
      final d = l.direction;
      if (n < 3 || d == Offset.zero) continue;
      chars += n;
      if (d.dx.abs() >= d.dy.abs()) {
        d.dx >= 0 ? right += n : left += n;
      } else {
        d.dy >= 0 ? down += n : up += n;
      }
    }
    if (chars < 20) return 0;
    final votes = {0: right, 3: down, 1: up, 2: left};
    final best = votes.entries.reduce((a, b) => b.value > a.value ? b : a);
    // Putar hanya kalau arah itu jelas dominan.
    if (best.key == 0 || best.value < chars * 0.7) return 0;
    return best.key;
  }

  /// Gambar kecil abu-abu yang sudah diluruskan.
  static Uint8List? _preview(Uint8List bytes, DocumentCorners corners) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    var im = img.bakeOrientation(decoded);
    if (!corners.isFull) im = DocumentEdgeDetector.straighten(im, corners);
    final long = im.width > im.height ? im.width : im.height;
    if (long > 1280) {
      im = img.copyResize(im,
          width: im.width >= im.height ? 1280 : null, height: im.height > im.width ? 1280 : null);
    }
    return Uint8List.fromList(img.encodeJpg(img.grayscale(im), quality: 85));
  }
}
