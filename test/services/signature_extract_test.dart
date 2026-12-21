import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:nih_kompress/services/pdf/pdf_sign_service.dart';

void main() {
  test('paper becomes transparent, ink stays, cropped tight', () {
    final im = img.Image(width: 800, height: 600);
    img.fill(im, color: img.ColorRgb8(225, 222, 210));
    img.fillRect(im, x1: 200, y1: 280, x2: 600, y2: 300, color: img.ColorRgb8(30, 30, 40));
    final png = img.decodePng(PdfSignService.extractInk(im))!;
    expect(png.width, lessThan(440));
    expect(png.height, lessThan(50));
    expect(png.getPixel(1, 1).a, 0, reason: 'kertas bening');
    expect(png.getPixel(png.width ~/ 2, png.height ~/ 2).a, greaterThan(200), reason: 'tinta pekat');
  });
}
