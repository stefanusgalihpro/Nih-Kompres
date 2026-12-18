import 'package:flutter_test/flutter_test.dart';
import 'package:nih_kompress/services/pdf/pdf_split_service.dart';

void main() {
  group('PdfSplitService.parsePageRange', () {
    test('menggabungkan rentang dan halaman tunggal, terurut unik', () {
      expect(PdfSplitService.parsePageRange('5, 1-3, 2', 10), [1, 2, 3, 5]);
    });

    test('membuang halaman di luar batas dokumen', () {
      expect(PdfSplitService.parsePageRange('0, 4-7, 9', 5), [4, 5]);
    });

    test('mengabaikan input rusak dan rentang terbalik', () {
      expect(PdfSplitService.parsePageRange('abc, 3-1, , 2', 5), [2]);
    });

    test('input kosong menghasilkan list kosong', () {
      expect(PdfSplitService.parsePageRange('', 5), isEmpty);
    });
  });
}
