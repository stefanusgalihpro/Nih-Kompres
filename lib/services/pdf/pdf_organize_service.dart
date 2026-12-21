import 'package:flutter/services.dart';

/// Atur ulang halaman PDF: urutan, putaran, hapus (dengan tidak
/// menyertakannya), dan nomor halaman. Isi PDF tetap asli (teks tetap teks).
class PdfOrganizeService {
  static const MethodChannel _channel = MethodChannel('com.nihkompress.app/pdf_service');

  /// [order] berisi nomor halaman asli (mulai 1) sesuai urutan baru;
  /// [rotations] putaran tambahan (derajat) untuk tiap entri [order].
  Future<void> organize({
    required String input,
    required String output,
    required List<int> order,
    required List<int> rotations,
    bool pageNumbers = false,
  }) async {
    try {
      await _channel.invokeMethod('organizePdf', {
        'filePath': input,
        'outputPath': output,
        'order': order,
        'rotations': rotations,
        'pageNumbers': pageNumbers,
      });
    } on MissingPluginException {
      throw UnsupportedError('Fitur PDF butuh HP Android.');
    }
  }
}
