import 'package:flutter/services.dart';

/// Mengubah tiap halaman PDF jadi JPG lewat PdfRenderer bawaan Android.
class PdfToImageService {
  static const MethodChannel _channel = MethodChannel('com.nihkompress.app/pdf_service');

  /// Mengembalikan path JPG per halaman, berurutan.
  Future<List<String>> render(String pdfPath, String outputDir, {int dpi = 150, int quality = 85}) async {
    try {
      final paths = await _channel.invokeListMethod<String>('renderPdfPages', {
        'filePath': pdfPath,
        'outputDir': outputDir,
        'dpi': dpi,
        'quality': quality,
      });
      return paths ?? const [];
    } on MissingPluginException {
      throw UnsupportedError('Fitur PDF butuh modul native Android. Jalankan aplikasi di HP Android.');
    } on PlatformException catch (e) {
      throw FormatException(e.code == 'PDF_LOCKED'
          ? 'PDF ini dikunci password, jadi belum bisa diubah.'
          : 'PDF tidak bisa dibaca. Pastikan berkasnya tidak rusak.');
    }
  }
}
