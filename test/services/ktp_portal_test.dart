import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:nih_kompress/data/models/portal_preset.dart';
import 'package:nih_kompress/services/image/ktp_combine_service.dart';

Uint8List _jpg(int w, int h, int gray) {
  final im = img.Image(width: w, height: h);
  img.fill(im, color: img.ColorRgb8(gray, gray, gray));
  return Uint8List.fromList(img.encodeJpg(im));
}

void main() {
  test('KTP front and back land on one white A4 page, stacked', () {
    final out = KtpCombineService.composeJpg(_jpg(856, 540, 40), _jpg(540, 856, 120));
    final page = img.decodeJpg(out)!;
    expect(page.width, KtpCombineService.pageWidth);
    expect(page.height, KtpCombineService.pageHeight);
    // Pojok kertas tetap putih.
    expect(page.getPixel(5, 5).r, greaterThan(240));
    // Kartu depan (gelap) di atas, kartu belakang (lebih terang) di bawah.
    final cx = page.width ~/ 2;
    final topCard = page.getPixel(cx, page.height ~/ 2 - 300).r;
    final bottomCard = page.getPixel(cx, page.height ~/ 2 + 300).r;
    expect(topCard, lessThan(80));
    expect(bottomCard, inInclusiveRange(90, 160));
  });

  test('unreadable photo gives a clear message', () {
    expect(
      () => KtpCombineService.composeJpg(Uint8List.fromList([1, 2, 3]), _jpg(10, 10, 0)),
      throwsA(isA<FormatException>()),
    );
  });

  test('portal presets are complete', () {
    for (final g in portalGroups) {
      expect(g.items, isNotEmpty);
      for (final i in g.items) {
        expect(i.isPdf ? i.pdfLimit != null : i.maxKb != null, isTrue, reason: i.label);
      }
    }
  });
}
