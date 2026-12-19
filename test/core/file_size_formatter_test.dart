import 'package:flutter_test/flutter_test.dart';
import 'package:nih_kompress/core/utils/file_size_formatter.dart';

void main() {
  test('formatBytes memilih satuan yang tepat', () {
    expect(FileSizeFormatter.formatBytes(0), '0 B');
    expect(FileSizeFormatter.formatBytes(512), '512.0 B');
    expect(FileSizeFormatter.formatBytes(1536), '1.5 KB');
    expect(FileSizeFormatter.formatBytes(5 * 1024 * 1024), '5.0 MB');
  });

  test('persentase hemat tidak pernah negatif', () {
    expect(FileSizeFormatter.calculateReductionPercentage(1000, 250), 75.0);
    expect(FileSizeFormatter.calculateReductionPercentage(1000, 1200), 0.0);
    expect(FileSizeFormatter.formatReduction(1000, 1200), '0%');
  });
}
