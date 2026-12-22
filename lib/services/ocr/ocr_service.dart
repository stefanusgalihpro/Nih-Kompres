import 'dart:io';
import 'dart:ui' show Offset, Rect;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import '../image/image_header.dart';

/// Satu baris teks hasil OCR; [box] relatif terhadap ukuran gambar (0..1).
class OcrLine {
  final String text;
  final Rect box;
  /// Arah baca baris (dari awal ke akhir teks) dalam piksel gambar.
  final Offset direction;
  const OcrLine(this.text, this.box, [this.direction = Offset.zero]);
}

class OcrResult {
  final String text;
  final List<OcrLine> lines;
  const OcrResult(this.text, this.lines);
}

/// Pengenal teks (huruf Latin) yang modelnya ikut di dalam aplikasi.
/// Berjalan di HP, gambar tidak dikirim ke mana pun.
class OcrService {
  TextRecognizer? _recognizer;

  Future<OcrResult> read(String imagePath) async {
    final r = _recognizer ??= TextRecognizer(script: TextRecognitionScript.latin);
    final size = ImageHeader.orientedSize(File(imagePath).readAsBytesSync());
    final res = await r.processImage(InputImage.fromFilePath(imagePath));
    final lines = <OcrLine>[];
    if (size != null && size.width > 0 && size.height > 0) {
      for (final b in res.blocks) {
        for (final l in b.lines) {
          final bb = l.boundingBox;
          final cp = l.cornerPoints;
          final dir = cp.length >= 2
              ? Offset((cp[1].x - cp[0].x).toDouble(), (cp[1].y - cp[0].y).toDouble())
              : Offset.zero;
          lines.add(OcrLine(
            l.text,
            Rect.fromLTRB(bb.left / size.width, bb.top / size.height, bb.right / size.width,
                bb.bottom / size.height),
            dir,
          ));
        }
      }
    }
    return OcrResult(res.text, lines);
  }

  Future<void> close() async {
    await _recognizer?.close();
    _recognizer = null;
  }
}
