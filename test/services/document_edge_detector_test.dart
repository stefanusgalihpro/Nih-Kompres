import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:nih_kompress/services/image/document_edge_detector.dart';

void main() {
  test('kertas putih di meja gelap: sudutnya ketemu', () {
    final photo = img.Image(width: 800, height: 600);
    img.fill(photo, color: img.ColorRgb8(60, 50, 45));
    img.fillPolygon(photo,
        vertices: [img.Point(200, 100), img.Point(620, 140), img.Point(580, 520), img.Point(160, 480)],
        color: img.ColorRgb8(240, 240, 235));

    final corners = DocumentEdgeDetector.detectImage(photo);
    expect(corners.isFull, isFalse);
    final expected = [
      const math.Point(200 / 799, 100 / 599),
      const math.Point(620 / 799, 140 / 599),
      const math.Point(580 / 799, 520 / 599),
      const math.Point(160 / 799, 480 / 599),
    ];
    for (var i = 0; i < 4; i++) {
      expect(corners.points[i].distanceTo(expected[i]), lessThan(0.04), reason: 'sudut $i');
    }
  });

  test('foto polos tanpa kertas: pakai seluruh foto', () {
    final photo = img.Image(width: 400, height: 300);
    img.fill(photo, color: img.ColorRgb8(128, 128, 128));
    expect(DocumentEdgeDetector.detectImage(photo).isFull, isTrue);
  });

  test('straighten menghasilkan potongan seukuran kertas', () {
    final photo = img.Image(width: 400, height: 300);
    const corners = DocumentCorners([
      math.Point(0.25, 0.25),
      math.Point(0.75, 0.25),
      math.Point(0.75, 0.75),
      math.Point(0.25, 0.75),
    ]);
    final out = DocumentEdgeDetector.straighten(photo, corners);
    expect(out.width, closeTo(200, 2));
    expect(out.height, closeTo(150, 2));
  });
}
