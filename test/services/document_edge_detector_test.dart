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

  test('bayangan miring di atas kertas: seluruh kertas tetap terambil', () {
    final photo = img.Image(width: 800, height: 600);
    img.fill(photo, color: img.ColorRgb8(45, 40, 38));
    img.fillPolygon(photo,
        vertices: [img.Point(120, 60), img.Point(680, 60), img.Point(680, 540), img.Point(120, 540)],
        color: img.ColorRgb8(238, 238, 235));
    img.fillPolygon(photo,
        vertices: [img.Point(120, 300), img.Point(680, 430), img.Point(680, 540), img.Point(120, 540)],
        color: img.ColorRgb8(118, 118, 116));

    final corners = DocumentEdgeDetector.detectImage(photo);
    const expected = [
      math.Point(120 / 799, 60 / 599),
      math.Point(680 / 799, 60 / 599),
      math.Point(680 / 799, 540 / 599),
      math.Point(120 / 799, 540 / 599),
    ];
    for (var i = 0; i < 4; i++) {
      expect(corners.points[i].distanceTo(expected[i]), lessThan(0.04), reason: 'sudut $i');
    }
  });

  test('kertas memenuhi foto dan terkena bayangan: tidak ada yang dipotong', () {
    final photo = img.Image(width: 800, height: 600);
    img.fill(photo, color: img.ColorRgb8(235, 235, 232));
    img.fillPolygon(photo,
        vertices: [img.Point(0, 420), img.Point(500, 600), img.Point(0, 600)], color: img.ColorRgb8(140, 140, 140));
    img.fillPolygon(photo,
        vertices: [img.Point(300, 0), img.Point(800, 0), img.Point(800, 260)], color: img.ColorRgb8(140, 140, 140));
    expect(DocumentEdgeDetector.detectImage(photo).isFull, isTrue);
  });

  test('kertas yang keluar dari bingkai foto dikenali', () {
    const inside = DocumentCorners([math.Point(0.1, 0.1), math.Point(0.9, 0.1), math.Point(0.9, 0.9), math.Point(0.1, 0.9)]);
    const cut = DocumentCorners([math.Point(0.1, 0.1), math.Point(0.9, 0.1), math.Point(0.9, 1), math.Point(0.1, 1)]);
    expect(inside.touchesFrame, isFalse);
    expect(cut.touchesFrame, isTrue);
  });

  test('kertas di atas alas berwarna: alasnya tidak ikut', () {
    final photo = img.Image(width: 800, height: 600);
    img.fill(photo, color: img.ColorRgb8(35, 32, 30));
    img.fillRect(photo, x1: 60, y1: 40, x2: 740, y2: 560, color: img.ColorRgb8(120, 90, 70));
    img.fillRect(photo, x1: 200, y1: 100, x2: 600, y2: 500, color: img.ColorRgb8(240, 240, 236));
    final corners = DocumentEdgeDetector.detectImage(photo);
    expect(corners.points[0].distanceTo(const math.Point(200 / 799, 100 / 599)), lessThan(0.04));
    expect(corners.points[2].distanceTo(const math.Point(600 / 799, 500 / 599)), lessThan(0.04));
  });

  /// Bayangan miring yang lembut, seperti tangan atau HP yang menutupi lampu.
  void castShadow(img.Image photo, double angle, double level) {
    for (final p in photo) {
      final d = (p.x - photo.width / 2) * math.cos(angle) + (p.y - photo.height / 2) * math.sin(angle);
      final f = level + (1 - level) * ((d / 16).clamp(-1.0, 1.0) / 2 + 0.5);
      p.setRgb(p.r * f, p.g * f, p.b * f);
    }
  }

  test('kemasan berwarna, sebagian menimpa benda kuning, separuhnya teduh', () {
    final photo = img.Image(width: 480, height: 640);
    img.fill(photo, color: img.ColorRgb8(96, 72, 58));
    img.fillRect(photo, x1: 300, y1: 120, x2: 479, y2: 470, color: img.ColorRgb8(225, 190, 50));
    final corners = [img.Point(70, 90), img.Point(400, 60), img.Point(410, 540), img.Point(75, 520)];
    img.fillPolygon(photo, vertices: corners, color: img.ColorRgb8(228, 180, 190));
    img.fillRect(photo, x1: 110, y1: 260, x2: 360, y2: 400, color: img.ColorRgb8(70, 110, 80));
    castShadow(photo, math.pi * 0.9, 0.4);

    final found = DocumentEdgeDetector.detectImage(photo);
    for (var i = 0; i < 4; i++) {
      final want = math.Point(corners[i].x / 479, corners[i].y / 639);
      expect(found.points[i].distanceTo(want), lessThan(0.05), reason: 'sudut $i');
    }
  });

  test('halaman memenuhi foto: tidak dipotong di tabelnya', () {
    final photo = img.Image(width: 480, height: 640);
    img.fill(photo, color: img.ColorRgb8(236, 234, 228));
    final ink = img.ColorRgb8(40, 40, 45);
    for (var y = 30; y < 620; y += 22) {
      img.drawLine(photo, x1: 30, y1: y, x2: 250 + (y * 37) % 190, y2: y, color: ink, thickness: 2);
    }
    img.fillRect(photo, x1: 50, y1: 150, x2: 430, y2: 450, color: img.ColorRgb8(236, 234, 228));
    for (var y = 150; y <= 450; y += 30) {
      img.drawLine(photo, x1: 50, y1: y, x2: 430, y2: y, color: ink, thickness: 2);
    }
    for (final x in [50, 200, 430]) {
      img.drawLine(photo, x1: x, y1: 150, x2: x, y2: 450, color: ink, thickness: 2);
    }
    castShadow(photo, 0.7, 0.45);
    expect(DocumentEdgeDetector.detectImage(photo).isFull, isTrue);
  });

  /// Label dengan bahu bertingkat dan sudut terpotong, tidak persegi.
  img.Image label(img.Color back, {bool lightPrint = true}) {
    final photo = img.Image(width: 480, height: 640);
    img.fill(photo, color: back);
    img.fillPolygon(photo, vertices: [
      img.Point(110, 170), img.Point(150, 130), img.Point(190, 120), img.Point(230, 80), //
      img.Point(270, 80), img.Point(370, 170), img.Point(370, 540), img.Point(340, 560),
      img.Point(140, 560), img.Point(110, 540),
    ], color: img.ColorRgb8(30, 80, 50));
    if (lightPrint) {
      img.fillCircle(photo, x: 240, y: 330, radius: 95, color: img.ColorRgb8(225, 220, 205));
    }
    return photo;
  }

  test('label yang tidak persegi: seluruh bendanya terambil', () {
    for (final back in [img.ColorRgb8(70, 52, 40), img.ColorRgb8(170, 130, 95), img.ColorRgb8(60, 85, 130)]) {
      final found = DocumentEdgeDetector.detectImage(label(back));
      expect(found.isFull, isFalse, reason: '$back');
      final x = [for (final p in found.points) p.x * 479], y = [for (final p in found.points) p.y * 639];
      expect(x.reduce(math.min), inInclusiveRange(80, 114));
      expect(x.reduce(math.max), inInclusiveRange(366, 400));
      expect(y.reduce(math.min), inInclusiveRange(50, 84));
      expect(y.reduce(math.max), inInclusiveRange(556, 590));
    }
  });

  test('gambar gelap di halaman putih: halamannya tidak dipotong', () {
    final page = label(img.ColorRgb8(236, 234, 228), lightPrint: false);
    expect(DocumentEdgeDetector.detectImage(page).isFull, isTrue);
  });

  test('kertas selebar foto berisi beberapa gambar: tidak berhenti di pinggir gambar', () {
    for (final pictures in [2, 3]) {
      for (final ink in [img.ColorRgb8(14, 14, 16), img.ColorRgb8(60, 95, 160)]) {
        final photo = img.Image(width: 360, height: 480);
        img.fill(photo, color: img.ColorRgb8(52, 74, 60));
        img.fillRect(photo, x1: 0, y1: 4, x2: 359, y2: 470, color: img.ColorRgb8(236, 235, 232));
        final step = 460 ~/ pictures;
        for (var k = 0; k < pictures; k++) {
          final y = 20 + k * step;
          img.fillRect(photo, x1: 16, y1: y, x2: 343, y2: y + step * 8 ~/ 10, color: ink);
          img.fillCircle(photo, x: 180, y: y + step * 4 ~/ 10, radius: 30, color: img.ColorRgb8(170, 170, 170));
        }
        castShadow(photo, math.pi / 2, 0.6);
        final found = DocumentEdgeDetector.detectImage(photo).points;
        final reason = '$pictures gambar, $ink: $found';
        expect(math.max(found[0].y, found[1].y), lessThan(0.04), reason: reason);
        expect(math.min(found[2].y, found[3].y), greaterThan(0.95), reason: reason);
        expect(math.max(found[0].x, found[3].x), lessThan(0.04), reason: reason);
        expect(math.min(found[1].x, found[2].x), greaterThan(0.96), reason: reason);
      }
    }
  });

  test('foto aslinya tidak ikut diubah saat mencari tepi', () {
    final photo = img.Image(width: 200, height: 150);
    img.fill(photo, color: img.ColorRgb8(200, 60, 40));
    DocumentEdgeDetector.detectImage(photo);
    expect(photo.getPixel(10, 10).b, 40);
  });
}
