import 'package:flutter/services.dart';

/// Mengubah tiap halaman PDF jadi JPG lewat PdfRenderer bawaan Android.
class PdfToImageService {
  static const MethodChannel _channel = MethodChannel('com.nihkompress.app/pdf_service');

  /// Mengembalikan path JPG per halaman, berurutan.
  /// [from] dan [to] (0-based, [to] eksklusif) membatasi halaman yang digambar.
  Future<List<String>> render(String pdfPath, String outputDir,
      {int dpi = 150, int quality = 85, int? from, int? to}) async {
    try {
      final paths = await _channel.invokeListMethod<String>('renderPdfPages', {
        'filePath': pdfPath,
        'outputDir': outputDir,
        'dpi': dpi,
        'quality': quality,
        if (from != null) 'from': from,
        if (to != null) 'to': to,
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

  /// Jumlah halaman tanpa menggambar apa pun.
  Future<int> pageCount(String pdfPath) async {
    try {
      return await _channel.invokeMethod<int>('countPdfPages', {'filePath': pdfPath}) ?? 0;
    } on MissingPluginException {
      throw UnsupportedError('Fitur PDF butuh modul native Android. Jalankan aplikasi di HP Android.');
    } on PlatformException catch (e) {
      throw FormatException(e.code == 'PDF_LOCKED'
          ? 'PDF ini dikunci password, jadi belum bisa diubah.'
          : 'PDF tidak bisa dibaca. Pastikan berkasnya tidak rusak.');
    }
  }
}
