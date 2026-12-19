import 'package:flutter/services.dart';
import 'pdf_models.dart';

class PdfCompressorService {
  static const MethodChannel _channel = MethodChannel('com.nihkompress.app/pdf_service');

  /// Inspeksi struktur dokumen PDF (jumlah halaman, jumlah gambar, apakah ada teks)
  Future<PdfInspectionResult> inspectPdf(String filePath) async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'inspectPdf',
        {'filePath': filePath},
      );
      if (result != null) {
        return PdfInspectionResult.fromMap(result);
      }
    } on MissingPluginException {
      throw UnsupportedError('Fitur PDF butuh modul native Android dan tidak tersedia di perangkat ini.');
    } catch (e) {
      throw Exception('Gagal memeriksa dokumen PDF: $e');
    }
    throw Exception('Data inspeksi kosong');
  }

  /// Kompresi PDF selektif (hanya mengoptimasi stream gambar raster)
  /// Teks dan struktur vektor 100% utuh tanpa rasterisasi.
  Future<PdfCompressionResult> compressPdf({
    required String inputPath,
    required String outputPath,
    String preset = 'medium',
    int targetBytes = 0,
  }) async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'compressPdf',
        {
          'filePath': inputPath,
          'outputPath': outputPath,
          'preset': preset,
          'targetBytes': targetBytes,
        },
      );

      if (result != null) {
        return PdfCompressionResult.fromMap(result);
      }
    } on MissingPluginException {
      throw UnsupportedError('Fitur PDF butuh modul native Android dan tidak tersedia di perangkat ini.');
    } catch (e) {
      throw Exception('Gagal mengompres PDF: $e');
    }
    throw Exception('Hasil kompresi kosong');
  }
}
