import 'dart:typed_data';
import 'package:image/image.dart' as img;

/// Membaca info gambar dari header saja, tanpa decode seluruh piksel.
abstract final class ImageHeader {
  /// Ukuran gambar seperti yang terlihat (EXIF orientation sudah diterapkan),
  /// atau null bila formatnya tidak dikenali.
  static ({int width, int height})? orientedSize(Uint8List bytes) {
    final info = img.findDecoderForData(bytes)?.startDecode(bytes);
    if (info == null) return null;
    final orientation = img.decodeJpgExif(bytes)?.imageIfd.orientation ?? 1;
    // Orientation 5-8 berarti foto diputar 90°: lebar dan tinggi tertukar.
    final rotated = orientation >= 5 && orientation <= 8;
    return rotated
        ? (width: info.height, height: info.width)
        : (width: info.width, height: info.height);
  }

  static bool isJpeg(Uint8List bytes) =>
      bytes.length > 3 && bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF;
}
