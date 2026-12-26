import 'dart:io';
import 'dart:math' as math;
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

  test('Ajaib removes a shadow: dark and bright paper end up equally white', () {
    final im = img.Image(width: 400, height: 300);
    for (final p in im) {
      // Kertas 230 di kanan, bayangan 120 di kiri (bertahap).
      final v = 120 + (110 * p.x / 399);
      p..r = v..g = v * 0.97..b = v * 0.9;
    }
    img.fillRect(im, x1: 40, y1: 140, x2: 360, y2: 150, color: img.ColorRgb8(20, 20, 90));
    final out = ScanPageProcessor.magicClean(im);
    expect(out.getPixel(10, 30).r, greaterThan(235), reason: 'area bayangan jadi putih');
    expect(out.getPixel(390, 30).r, greaterThan(235));
    final ink = out.getPixel(200, 145);
    expect(ink.r, lessThan(90), reason: 'tinta tetap gelap');
    expect(ink.b, greaterThan(ink.r), reason: 'warna tinta tetap biru');
  });

  test('Ajaib menjaga bidang berwarna dan meja gelap, hanya kertas yang diputihkan', () {
    final im = img.Image(width: 640, height: 800);
    img.fill(im, color: img.ColorRgb8(18, 16, 17));
    img.fillRect(im, x1: 40, y1: 40, x2: 600, y2: 640, color: img.ColorRgb8(30, 75, 45));
    img.fillRect(im, x1: 180, y1: 160, x2: 460, y2: 520, color: img.ColorRgb8(205, 200, 185));
    final out = ScanPageProcessor.magicClean(im);
    final paper = out.getPixel(320, 340);
    expect(math.min(paper.r, paper.b), greaterThan(240), reason: 'kertas putih');
    // Hijau dekat kertas dan jauh dari kertas harus sama, bukan belang.
    final near = out.getPixel(165, 340), far = out.getPixel(60, 60);
    expect((near.g - far.g).abs(), lessThan(20));
    expect(far.g, inInclusiveRange(50, 140), reason: 'tetap hijau tua');
    expect(far.g, greaterThan(far.r + 25));
    final desk = out.getPixel(320, 760);
    expect(math.max(desk.r, desk.g), lessThan(40), reason: 'meja hitam tetap gelap');
  });
}
