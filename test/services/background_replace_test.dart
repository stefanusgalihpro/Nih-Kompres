import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:nih_kompress/services/image/background_replace_service.dart';

void main() {
  test('person kept, background becomes the chosen colour', () {
    final photo = img.Image(width: 100, height: 100);
    img.fill(photo, color: img.ColorRgb8(200, 200, 200));
    img.fillRect(photo, x1: 30, y1: 20, x2: 70, y2: 100, color: img.ColorRgb8(90, 60, 40));
    final conf = Float32List(50 * 50);
    for (var y = 0; y < 50; y++) {
      for (var x = 0; x < 50; x++) {
        conf[y * 50 + x] = (x >= 15 && x < 35 && y >= 10) ? 1.0 : 0.0;
      }
    }
    final out = img.decodeJpg(BackgroundReplaceService.composeImage(photo, conf, 50, 50, 0xDB1514))!;
    final bg = out.getPixel(5, 5);
    expect(bg.r, greaterThan(190));
    expect(bg.g, lessThan(50));
    final person = out.getPixel(50, 60);
    expect((person.r - 90).abs(), lessThan(15));
  });
}
