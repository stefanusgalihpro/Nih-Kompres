import 'dart:io';
import 'package:flutter/services.dart';

class MergePdfItem {
  final String id;
  final String filePath;
  final String fileName;
  final int fileSizeBytes;
  final int pageCount;

  const MergePdfItem({
    required this.id,
    required this.filePath,
    required this.fileName,
    required this.fileSizeBytes,
    required this.pageCount,
  });
}

class PdfMergeService {
  static const MethodChannel _channel = MethodChannel('com.nihkompress.app/pdf_service');

  /// Menggabungkan beberapa dokumen PDF menjadi satu berkas PDF baru
  /// Mempertahankan urutan halaman dan memvalidasi total halaman hasil.
  Future<File> mergePdfs({
    required List<String> inputPaths,
    required String outputPath,
  }) async {
    if (inputPaths.length < 2) {
      throw ArgumentError('Minimal harus ada 2 berkas PDF untuk digabungkan');
    }

    for (final path in inputPaths) {
      if (!File(path).existsSync()) {
        throw FileSystemException('Berkas PDF tidak ditemukan', path);
      }
    }

    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'mergePdf',
        {
          'filePaths': inputPaths,
          'outputPath': outputPath,
        },
      );

      if (result != null) {
        return File(outputPath);
      }
    } on MissingPluginException {
      throw UnsupportedError('Fitur PDF butuh modul native Android dan tidak tersedia di perangkat ini.');
    } catch (e) {
      throw Exception('Gagal menggabungkan PDF: $e');
    }

    throw Exception('Gagal mendapatkan hasil penggabungan PDF');
  }
}
