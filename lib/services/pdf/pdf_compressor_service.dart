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
      // Fallback untuk testing / simulasi di luar Android fisik
      return _simulateInspection(filePath);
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
  }) async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'compressPdf',
        {
          'filePath': inputPath,
          'outputPath': outputPath,
          'preset': preset,
        },
      );

      if (result != null) {
        return PdfCompressionResult.fromMap(result);
      }
    } on MissingPluginException {
      return _simulateCompression(inputPath, outputPath, preset);
    } catch (e) {
      throw Exception('Gagal mengompres PDF: $e');
    }
    throw Exception('Hasil kompresi kosong');
  }

  PdfInspectionResult _simulateInspection(String filePath) {
    return PdfInspectionResult(
      filePath: filePath,
      fileSizeBytes: 1024 * 500,
      pageCount: 1,
      embeddedImageCount: 1,
      hasSearchableText: true,
      isEncrypted: false,
    );
  }

  PdfCompressionResult _simulateCompression(
    String inputPath,
    String outputPath,
    String preset,
  ) {
    return PdfCompressionResult(
      originalPath: inputPath,
      outputPath: outputPath,
      originalBytes: 1000000,
      resultBytes: 450000,
      reductionPercentage: 55.0,
      pageCount: 1,
      hasSearchableText: true,
      alreadyOptimal: false,
      message: 'Simulasi kompresi selesai.',
    );
  }
}
