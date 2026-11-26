import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import '../models/processed_file_item.dart';

class HistoryRepository {
  static const String _historyFileName = 'nih_kompress_history.json';

  Future<File> _getHistoryFile() async {
    final docsDir = await getApplicationDocumentsDirectory();
    final file = File('${docsDir.path}/$_historyFileName');
    if (!file.existsSync()) {
      file.writeAsStringSync('[]');
    }
    return file;
  }

  /// Membaca seluruh daftar riwayat pemrosesan (terbaru di atas)
  Future<List<ProcessedFileItem>> getAllItems() async {
    try {
      final file = await _getHistoryFile();
      final content = file.readAsStringSync();
      if (content.trim().isEmpty) return [];

      final List<dynamic> decoded = jsonDecode(content);
      final items = decoded
          .map((m) => ProcessedFileItem.fromMap(m as Map<String, dynamic>))
          .toList();

      // Urutkan dari yang paling baru diproses
      items.sort((a, b) => b.processedAt.compareTo(a.processedAt));
      return items;
    } catch (_) {
      return [];
    }
  }

  /// Menambahkan item baru ke riwayat
  Future<void> addItem(ProcessedFileItem item) async {
    final items = await getAllItems();
    // Cegah duplikasi berdasarkan id atau output path
    items.removeWhere((i) => i.id == item.id || i.outputPath == item.outputPath);
    items.insert(0, item);

    await _saveItems(items);
  }

  /// Menghapus satu item dari riwayat (opsional: hapus berkas fisik jika ada)
  Future<void> removeItem(String id, {bool deletePhysicalFile = false}) async {
    final items = await getAllItems();
    final targetIndex = items.indexWhere((i) => i.id == id);
    if (targetIndex != -1) {
      final target = items[targetIndex];
      if (deletePhysicalFile) {
        try {
          final file = File(target.outputPath);
          if (file.existsSync()) {
            file.deleteSync();
          }
        } catch (_) {}
      }
      items.removeAt(targetIndex);
      await _saveItems(items);
    }
  }

  /// Mengosongkan seluruh riwayat
  Future<void> clearAll() async {
    final file = await _getHistoryFile();
    file.writeAsStringSync('[]');
  }

  Future<void> _saveItems(List<ProcessedFileItem> items) async {
    final file = await _getHistoryFile();
    final jsonString = jsonEncode(items.map((i) => i.toMap()).toList());
    file.writeAsStringSync(jsonString);
  }
}
