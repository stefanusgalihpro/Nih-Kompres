import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:nih_kompress/services/image/document_stamp_service.dart';

void main() {
  test('stamp covers the document but keeps it readable', () {
    final im = img.Image(width: 856, height: 540);
    img.fill(im, color: img.ColorRgb8(240, 240, 240));
    final out = DocumentStamp.stamp(im, 'Hanya untuk CPNS 2026');
    var touched = 0;
    var darkest = 255;
    for (final p in out) {
      if (p.r < 235) touched++;
      if (p.r < darkest) darkest = p.r.toInt();
    }
    final share = touched / (856 * 540);
    expect(share, greaterThan(0.03), reason: 'tulisan tersebar');
    expect(share, lessThan(0.5), reason: 'tidak menutup semuanya');
    expect(darkest, greaterThan(100), reason: 'transparan, tidak pekat');
  });
}
