import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:nih_kompress/services/image/document_edge_detector.dart';
import 'package:nih_kompress/services/image/scan_page_processor.dart';

/// Kertas krem kekuningan dengan "tulisan" biru di tengah.
Uint8List _colorPage() {
  final im = img.Image(width: 400, height: 300);
  img.fill(im, color: img.ColorRgb8(235, 215, 170));
  img.fillRect(im, x1: 100, y1: 120, x2: 300, y2: 160, color: img.ColorRgb8(30, 60, 160));
  return Uint8List.fromList(img.encodeJpg(im, quality: 95));
}

void main() {
  test('B&W turns a colored page into white paper and black text', () {
    final out = img.decodeJpg(
        ScanPageProcessor.process(_colorPage(), DocumentCorners.full, ScanFilterMode.bwDocument))!;
    final paper = out.getPixel(20, 20);
    final ink = out.getPixel(200, 140);
    expect(paper.r, greaterThan(240));
    expect((paper.r - paper.b).abs(), lessThan(8), reason: 'tidak berwarna lagi');
    expect(ink.r, lessThan(40));
  });

  test('B&W filter also works inside an isolate', () async {
    final dir = await Directory.systemTemp.createTemp('scan_test');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/out.jpg';
    await ScanPageProcessor.processToFile(
      bytes: _colorPage(),
      corners: DocumentCorners.full,
      mode: ScanFilterMode.bwDocument,
      outputPath: path,
    );
    final out = img.decodeJpg(File(path).readAsBytesSync())!;
    final paper = out.getPixel(20, 20);
    expect(paper.b, greaterThan(240));
    expect((paper.r - paper.b).abs(), lessThan(8));
  });
}
