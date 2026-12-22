import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:nih_kompress/services/image/scan_orientation.dart';
import 'package:nih_kompress/services/ocr/ocr_service.dart';

OcrLine _line(Offset dir, [String text = 'Laporan kegiatan']) => OcrLine(text, Rect.zero, dir);

void main() {
  test('tulisan tegak tidak diputar', () {
    expect(ScanOrientation.turnsFor(List.filled(4, _line(const Offset(100, 2)))), 0);
  });
  test('tulisan mengalir ke bawah diputar 270 derajat', () {
    expect(ScanOrientation.turnsFor(List.filled(4, _line(const Offset(3, 120)))), 3);
  });
  test('tulisan mengalir ke atas diputar 90 derajat', () {
    expect(ScanOrientation.turnsFor(List.filled(4, _line(const Offset(-2, -120)))), 1);
  });
  test('tulisan terbalik diputar 180 derajat', () {
    expect(ScanOrientation.turnsFor(List.filled(4, _line(const Offset(-120, 0)))), 2);
  });
  test('teks terlalu sedikit atau campur aduk: tidak diputar', () {
    expect(ScanOrientation.turnsFor([_line(const Offset(0, 100), 'ab1')]), 0);
    expect(ScanOrientation.turnsFor([
      ...List.filled(2, _line(const Offset(0, 100))),
      ...List.filled(2, _line(const Offset(100, 0))),
    ]), 0);
  });
}
