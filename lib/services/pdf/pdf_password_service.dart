import 'package:flutter/services.dart';

class WrongPasswordException implements Exception {
  const WrongPasswordException();
}

/// Kunci / buka password PDF, diproses di HP (PdfBox).
/// Membuka hanya bisa bila pengguna tahu password-nya; ini bukan pembobol.
class PdfPasswordService {
  static const MethodChannel _channel = MethodChannel('com.nihkompress.app/pdf_service');

  Future<bool> isLocked(String path) async {
    try {
      return await _channel.invokeMethod<bool>('isPdfLocked', {'filePath': path}) ?? false;
    } on MissingPluginException {
      throw UnsupportedError('Fitur PDF butuh HP Android.');
    }
  }

  Future<void> lock(String input, String output, String password) =>
      _run('lockPdf', input, output, password);

  Future<void> unlock(String input, String output, String password) =>
      _run('unlockPdf', input, output, password);

  Future<void> _run(String method, String input, String output, String password) async {
    try {
      await _channel.invokeMethod(method, {
        'filePath': input,
        'outputPath': output,
        'password': password,
      });
    } on MissingPluginException {
      throw UnsupportedError('Fitur PDF butuh HP Android.');
    } on PlatformException catch (e) {
      if (e.code == 'WRONG_PASSWORD') throw const WrongPasswordException();
      rethrow;
    }
  }
}
