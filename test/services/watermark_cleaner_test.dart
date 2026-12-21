import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:nih_kompress/services/image/watermark_cleaner_service.dart';

img.Image _page({bool mark = true}) {
  final im = img.Image(width: 600, height: 800);
  img.fill(im, color: img.ColorRgb8(245, 243, 238));
  // Isi dokumen
  img.fillRect(im, x1: 60, y1: 100, x2: 540, y2: 110, color: img.ColorRgb8(20, 20, 20));
  img.fillRect(im, x1: 60, y1: 700, x2: 200, y2: 710, color: img.ColorRgb8(20, 20, 20));
  if (mark) img.fillRect(im, x1: 380, y1: 760, x2: 580, y2: 785, color: img.ColorRgb8(60, 70, 160));
  return im;
}

void main() {
  test('removes the bottom-right mark and keeps the document', () {
    final out = WatermarkCleaner.clean(_page())!;
    final p = out.getPixel(480, 772);
    expect(p.r, greaterThan(230), reason: 'tanda hilang');
    expect(out.getPixel(300, 105).r, lessThan(40), reason: 'isi atas utuh');
    expect(out.getPixel(100, 705).r, lessThan(40), reason: 'isi bawah-kiri utuh');
  });

  test('returns null when there is no mark', () {
    expect(WatermarkCleaner.clean(_page(mark: false)), isNull);
  });
}
