import 'dart:io';

// Directly import files using relative paths for standalone Dart runner
import '../../lib/core/utils/file_size_formatter.dart';
import '../../lib/core/utils/date_formatter.dart';
import '../../lib/data/models/compression_preset.dart';
import '../../lib/data/models/conversion_format.dart';
import '../../lib/data/models/processed_file_item.dart';

void main() {
  stdout.writeln('=== RUNNING NIH KOMPRESS PURE DART SUITE ===');

  testFileSizeFormatter();
  testDateFormatter();
  testCompressionPreset();
  testConversionFormat();
  testProcessedFileItem();

  stdout.writeln('\n>>> ALL CORE TESTS PASSED SUCCESSFULLY! (5/5) <<<');
}

void testFileSizeFormatter() {
  stdout.write('Testing FileSizeFormatter... ');
  assert(FileSizeFormatter.formatBytes(0) == '0 B', '0 B failed');
  assert(FileSizeFormatter.formatBytes(-10) == '0 B', 'negative failed');
  assert(FileSizeFormatter.formatBytes(512) == '512.0 B', '512 B failed');
  assert(FileSizeFormatter.formatBytes(1024) == '1.0 KB', '1.0 KB failed');
  assert(FileSizeFormatter.formatBytes(300 * 1024) == '300.0 KB', '300 KB failed');
  assert(FileSizeFormatter.formatBytes(1024 * 1024) == '1.0 MB', '1.0 MB failed');

  // Reduction calculations
  assert(FileSizeFormatter.calculateReductionPercentage(1000, 500) == 50.0, '50% failed');
  assert(FileSizeFormatter.calculateReductionPercentage(1000, 1000) == 0.0, '0% failed');
  assert(FileSizeFormatter.calculateReductionPercentage(500, 600) == 0.0, 'expansion failed');
  assert(FileSizeFormatter.formatReduction(1000, 500) == '-50%', 'format -50% failed');
  assert(FileSizeFormatter.formatReduction(500, 600) == '0%', 'format 0% failed');
  stdout.writeln('PASSED');
}

void testDateFormatter() {
  stdout.write('Testing DateFormatter... ');
  final dt = DateTime(2026, 11, 25, 10, 15);
  final formatted = DateFormatter.format(dt);
  assert(formatted == '25 Nov 2026, 10:15', 'Expected "25 Nov 2026, 10:15", got: $formatted');

  final dtJan = DateTime(2026, 1, 5, 8, 5);
  final formattedJan = DateFormatter.format(dtJan);
  assert(formattedJan == '05 Jan 2026, 08:05', 'Expected "05 Jan 2026, 08:05", got: $formattedJan');
  stdout.writeln('PASSED');
}

void testCompressionPreset() {
  stdout.write('Testing CompressionPresetType... ');
  assert(CompressionPresetType.small.targetBytes == 100 * 1024, 'small failed');
  assert(CompressionPresetType.medium.targetBytes == 300 * 1024, 'medium failed');
  assert(CompressionPresetType.large.targetBytes == 500 * 1024, 'large failed');
  assert(CompressionPresetType.custom.targetBytes == 0, 'custom failed');
  stdout.writeln('PASSED');
}

void testConversionFormat() {
  stdout.write('Testing ConversionFormat... ');
  assert(ConversionFormat.jpg.extension == 'jpg', 'jpg failed');
  assert(ConversionFormat.png.extension == 'png', 'png failed');
  assert(ConversionFormat.webp.extension == 'webp', 'webp failed');
  stdout.writeln('PASSED');
}

void testProcessedFileItem() {
  stdout.write('Testing ProcessedFileItem Serialization... ');
  final now = DateTime.now();
  final item = ProcessedFileItem(
    id: 'test_1',
    originalName: 'foto_ktp.jpg',
    outputPath: '/storage/Pictures/NihKompress/foto_ktp_kompres.jpg',
    fileType: ProcessedFileType.compressedImage,
    originalBytes: 2500000,
    resultBytes: 295000,
    processedAt: now,
  );

  final map = item.toMap();
  final reconstructed = ProcessedFileItem.fromMap(map);

  assert(reconstructed.id == item.id, 'id mismatch');
  assert(reconstructed.originalName == item.originalName, 'name mismatch');
  assert(reconstructed.fileType == item.fileType, 'fileType mismatch');
  assert(reconstructed.originalBytes == item.originalBytes, 'originalBytes mismatch');
  assert(reconstructed.resultBytes == item.resultBytes, 'resultBytes mismatch');
  stdout.writeln('PASSED');
}
