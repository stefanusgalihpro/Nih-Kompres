import 'dart:io';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';

class FileSharingService {
  /// Membuka berkas menggunakan aplikasi default bawaan perangkat pengguna
  static Future<bool> openFile(String filePath) async {
    final file = File(filePath);
    if (!file.existsSync()) {
      return false;
    }

    try {
      final result = await OpenFilex.open(filePath);
      return result.type == ResultType.done;
    } catch (_) {
      return false;
    }
  }

  /// Membagikan berkas ke aplikasi lain (WhatsApp, Drive, Email, dll.)
  static Future<bool> shareFile(String filePath, {String? text}) async {
    final file = File(filePath);
    if (!file.existsSync()) {
      return false;
    }

    try {
      final xFile = XFile(filePath);
      final result = await SharePlus.instance.share(
        ShareParams(
          files: [xFile],
          text: text ?? 'Dibagikan melalui Nih Kompress',
        ),
      );
      return result.status == ShareResultStatus.success;
    } catch (_) {
      return false;
    }
  }

  /// Membagikan beberapa berkas sekaligus.
  static Future<bool> shareFiles(List<String> filePaths, {String? text}) async {
    final files = [for (final p in filePaths) if (File(p).existsSync()) XFile(p)];
    if (files.isEmpty) return false;
    try {
      final result = await SharePlus.instance.share(
        ShareParams(files: files, text: text ?? 'Dibagikan melalui Nih Kompress'),
      );
      return result.status == ShareResultStatus.success;
    } catch (_) {
      return false;
    }
  }
}
