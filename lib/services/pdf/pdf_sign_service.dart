import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;

/// Menempel gambar tanda tangan ke satu halaman PDF tanpa mengubah isi
/// PDF lainnya (teks tetap bisa dipilih).
class PdfSignService {
  static const MethodChannel _channel = MethodChannel('com.nihkompress.app/pdf_service');

  /// [x], [y], [w], [h] relatif terhadap halaman (0..1), titik (0,0) kiri atas.
  Future<void> stamp({
    required String pdfPath,
    required String outputPath,
    required String pngPath,
    required int page,
    List<int>? pages,
    required double x,
    required double y,
    required double w,
    required double h,
  }) async {
    try {
      await _channel.invokeMethod('stampImageOnPdf', {
        'filePath': pdfPath,
        'outputPath': outputPath,
        'imagePath': pngPath,
        'page': page,
        if (pages != null) 'pages': pages,
        'x': x,
        'y': y,
        'w': w,
        'h': h,
      });
    } on MissingPluginException {
      throw UnsupportedError('Fitur PDF butuh HP Android.');
    }
  }

  /// Foto tanda tangan di kertas → PNG bening: latar kertas dibuang,
  /// tinta jadi biru tua, dipotong rapat.
  static Future<Uint8List> signatureFromPhoto(String path) {
    return Isolate.run(() {
      final decoded = img.decodeImage(File(path).readAsBytesSync());
      if (decoded == null) throw const FormatException('Foto tidak bisa dibaca.');
      return extractInk(img.bakeOrientation(decoded));
    });
  }

  static Uint8List extractInk(img.Image src) {
    var im = src;
    if (im.width > 1600) im = img.copyResize(im, width: 1600);
    final gray = img.grayscale(img.Image.from(im));
    // Ambang dari terang kertas (persentil 70) dikurangi jarak aman.
    final hist = List<int>.filled(256, 0);
    for (final p in gray) {
      hist[p.r.toInt()]++;
    }
    var acc = 0, paper = 255;
    for (var i = 0; i < 256; i++) {
      acc += hist[i];
      if (acc >= gray.width * gray.height * 0.7) {
        paper = i;
        break;
      }
    }
    final cut = paper - 45;
    final out = img.Image(width: gray.width, height: gray.height, numChannels: 4);
    var minX = gray.width, minY = gray.height, maxX = -1, maxY = -1;
    for (final p in gray) {
      final v = p.r.toInt();
      if (v < cut) {
        final a = ((cut - v) * 255 / 40).clamp(0, 255).round();
        out.setPixelRgba(p.x, p.y, 20, 30, 90, a);
        if (p.x < minX) minX = p.x;
        if (p.x > maxX) maxX = p.x;
        if (p.y < minY) minY = p.y;
        if (p.y > maxY) maxY = p.y;
      } else {
        out.setPixelRgba(p.x, p.y, 0, 0, 0, 0);
      }
    }
    if (maxX < 0) throw const FormatException('Tanda tangan tidak terlihat. Pakai pulpen gelap di kertas putih.');
    final pad = 8;
    final cropped = img.copyCrop(out,
        x: (minX - pad).clamp(0, out.width - 1),
        y: (minY - pad).clamp(0, out.height - 1),
        width: (maxX - minX + 2 * pad).clamp(1, out.width),
        height: (maxY - minY + 2 * pad).clamp(1, out.height));
    return Uint8List.fromList(img.encodePng(cropped));
  }

  /// Tambahkan baris tanggal di bawah tanda tangan (PNG bening).
  static Future<Uint8List> withDate(Uint8List png, String label) {
    return Isolate.run(() {
      final sig = img.decodePng(png)!;
      final font = img.arial48;
      var tw = 0;
      for (final c in label.codeUnits) {
        tw += font.characters[c]?.xAdvance ?? 26;
      }
      // Tinggi baris tanggal ~28% dari tinggi tanda tangan, minimal terbaca.
      final lineH = (sig.height * 0.28).clamp(24, 400).round();
      var text = img.Image(width: tw + 8, height: 56, numChannels: 4);
      img.drawString(text, label, font: font, x: 4, y: 2, color: img.ColorRgba8(20, 30, 90, 255));
      text = img.copyResize(text, height: lineH, interpolation: img.Interpolation.average);
      final w = sig.width > text.width ? sig.width : text.width;
      final out = img.Image(width: w, height: sig.height + lineH + 6, numChannels: 4);
      img.compositeImage(out, sig, dstX: (w - sig.width) ~/ 2, dstY: 0);
      img.compositeImage(out, text, dstX: (w - text.width) ~/ 2, dstY: sig.height + 6);
      return Uint8List.fromList(img.encodePng(out));
    });
  }
}
