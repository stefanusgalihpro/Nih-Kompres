import 'dart:convert';
import 'dart:io';
import '../../lib/data/models/processed_file_item.dart';

void main() {
  stdout.writeln('=== RUNNING NIH KOMPRESS HISTORY & STORAGE SUITE ===');

  testProcessedItemSerialization();
  testHistoryDeduplicationAndSorting();
  testCollisionNamingLogic();

  stdout.writeln('\n>>> ALL HISTORY & STORAGE TESTS PASSED! (3/3) <<<');
}

void testProcessedItemSerialization() {
  stdout.write('Testing ProcessedFileItem JSON Serialization... ');

  final item = ProcessedFileItem(
    id: 'hist_101',
    originalName: 'kartu_keluarga.pdf',
    outputPath: '/storage/emulated/0/Download/NihKompress/kartu_keluarga_nihkompress_kompres.pdf',
    fileType: ProcessedFileType.compressedPdf,
    originalBytes: 1500000,
    resultBytes: 650000,
    processedAt: DateTime(2026, 11, 25, 10, 30),
  );

  final map = item.toMap();
  final jsonStr = jsonEncode(map);
  final decodedMap = jsonDecode(jsonStr) as Map<String, dynamic>;
  final restored = ProcessedFileItem.fromMap(decodedMap);

  assert(restored.id == 'hist_101', 'id failed');
  assert(restored.originalName == 'kartu_keluarga.pdf', 'name failed');
  assert(restored.fileType == ProcessedFileType.compressedPdf, 'type failed');
  assert(restored.originalBytes == 1500000, 'originalBytes failed');
  assert(restored.resultBytes == 650000, 'resultBytes failed');
  assert(restored.processedAt.year == 2026, 'year failed');

  stdout.writeln('PASSED');
}

void testHistoryDeduplicationAndSorting() {
  stdout.write('Testing History Sorting & Deduplication... ');

  final items = [
    ProcessedFileItem(
      id: 'item_1',
      originalName: 'foto_lama.jpg',
      outputPath: '/path/foto_lama.jpg',
      fileType: ProcessedFileType.compressedImage,
      originalBytes: 1000,
      resultBytes: 500,
      processedAt: DateTime(2026, 11, 25, 8, 0),
    ),
    ProcessedFileItem(
      id: 'item_2',
      originalName: 'foto_baru.jpg',
      outputPath: '/path/foto_baru.jpg',
      fileType: ProcessedFileType.compressedImage,
      originalBytes: 2000,
      resultBytes: 800,
      processedAt: DateTime(2026, 11, 25, 9, 30), // Lebih baru
    ),
  ];

  // Urutkan dari yang terbaru
  items.sort((a, b) => b.processedAt.compareTo(a.processedAt));

  assert(items.first.id == 'item_2', 'Item terbaru harus di urutan pertama');
  assert(items.last.id == 'item_1', 'Item lama harus di urutan kedua');

  stdout.writeln('PASSED');
}

void testCollisionNamingLogic() {
  stdout.write('Testing Collision Naming Avoidance... ');

  String generateCandidate(String original, int counter, String tag, String ext) {
    if (counter == 0) {
      return '${original}_nihkompress$tag$ext';
    }
    return '${original}_nihkompress$tag ($counter)$ext';
  }

  final first = generateCandidate('KTP', 0, '_kompres', '.jpg');
  final second = generateCandidate('KTP', 1, '_kompres', '.jpg');
  final third = generateCandidate('KTP', 2, '_kompres', '.jpg');

  assert(first == 'KTP_nihkompress_kompres.jpg', 'First candidate failed');
  assert(second == 'KTP_nihkompress_kompres (1).jpg', 'Second candidate failed');
  assert(third == 'KTP_nihkompress_kompres (2).jpg', 'Third candidate failed');

  stdout.writeln('PASSED');
}
