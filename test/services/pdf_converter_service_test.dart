import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:nih_kompress/services/pdf/pdf_converter_service.dart';

void main() {
  test('orientasi otomatis mengikuti rasio foto', () {
    final wide = img.encodeJpg(img.Image(width: 300, height: 200));
    final tall = img.encodeJpg(img.Image(width: 200, height: 300));
    expect(PdfConverterService.isLandscapeImage(wide), isTrue);
    expect(PdfConverterService.isLandscapeImage(tall), isFalse);
  });

  test('foto landscape dengan EXIF rotasi 90° dianggap portrait', () {
    final image = img.Image(width: 300, height: 200);
    image.exif.imageIfd.orientation = 6;
    expect(PdfConverterService.isLandscapeImage(img.encodeJpg(image)), isFalse);
  });
}
