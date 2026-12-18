import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image/image.dart' as img;

/// Memperkecil foto beresolusi sangat tinggi memakai decoder native Android
/// (BitmapFactory dengan subsampling), sebelum diproses decoder Dart.
///
/// Decoder Dart memuat seluruh piksel ke RAM: foto 48 MP butuh ~200 MB dan
/// bisa membuat aplikasi crash di HP kelas bawah. Decoder native bisa
/// memperkecil sambil membaca, jadi puncak RAM jauh lebih rendah.
class NativeImageDownscaler {
  /// Sisi terpanjang maksimum sebelum gambar dianggap "terlalu besar".
  static const int maxSide = 4096;

  const NativeImageDownscaler();

  /// Mengembalikan [bytes] apa adanya bila ukurannya wajar, atau versi yang
  /// sudah diperkecil bila sisi terpanjangnya melebihi [maxSide].
  Future<Uint8List> downscaleIfHuge(Uint8List bytes) async {
    final info = _readDimensions(bytes);
    if (info == null) return bytes;
    final longest = info.width > info.height ? info.width : info.height;
    if (longest <= maxSide) return bytes;

    final ratio = maxSide / longest;
    final format = _isPng(bytes) ? CompressFormat.png : CompressFormat.jpeg;
    try {
      // Kualitas tinggi: ini hanya tahap perantara, kompresi sebenarnya
      // dilakukan setelahnya. EXIF orientation ikut diterapkan di sini.
      return await FlutterImageCompress.compressWithList(
        bytes,
        minWidth: (info.width * ratio).round(),
        minHeight: (info.height * ratio).round(),
        quality: 95,
        format: format,
      );
    } on MissingPluginException {
      // Di luar Android (misalnya unit test) tahap ini dilewati saja:
      // hasil akhir tetap benar, hanya pemakaian RAM-nya lebih besar.
      return bytes;
    }
  }

  static ({int width, int height})? _readDimensions(Uint8List bytes) {
    final decoder = img.findDecoderForData(bytes);
    final info = decoder?.startDecode(bytes);
    if (info == null) return null;
    return (width: info.width, height: info.height);
  }

  static bool _isPng(Uint8List bytes) =>
      bytes.length > 4 && bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47;
}
