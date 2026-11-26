import 'package:flutter_test/flutter_test.dart';
import 'package:nih_kompress/core/utils/file_size_formatter.dart';

void main() {
  group('FileSizeFormatter Tests', () {
    test('Format bytes accurately', () {
      expect(FileSizeFormatter.formatBytes(0), equals('0 B'));
      expect(FileSizeFormatter.formatBytes(-50), equals('0 B'));
      expect(FileSizeFormatter.formatBytes(512), equals('512.0 B'));
      expect(FileSizeFormatter.formatBytes(1024), equals('1.0 KB'));
      expect(FileSizeFormatter.formatBytes(300 * 1024), equals('300.0 KB'));
      expect(FileSizeFormatter.formatBytes(1024 * 1024), equals('1.0 MB'));
      expect(FileSizeFormatter.formatBytes((2.5 * 1024 * 1024).round()), equals('2.5 MB'));
    });

    test('Calculate reduction percentage accurately', () {
      // 1000 bytes down to 500 bytes -> 50%
      expect(
        FileSizeFormatter.calculateReductionPercentage(1000, 500),
        equals(50.0),
      );

      // 1 MB down to 250 KB -> 75%
      expect(
        FileSizeFormatter.calculateReductionPercentage(1024 * 1024, 256 * 1024),
        equals(75.0),
      );

      // If result is larger than or equal to original, reduction is 0.0%
      expect(
        FileSizeFormatter.calculateReductionPercentage(500, 600),
        equals(0.0),
      );
      expect(
        FileSizeFormatter.calculateReductionPercentage(500, 500),
        equals(0.0),
      );
    });

    test('Format reduction string', () {
      expect(FileSizeFormatter.formatReduction(1000, 500), equals('-50%'));
      expect(FileSizeFormatter.formatReduction(500, 600), equals('0%'));
    });
  });
}
