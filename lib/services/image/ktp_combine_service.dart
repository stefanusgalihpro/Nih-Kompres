import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Menyusun foto KTP depan dan belakang ke satu halaman A4 putih,
/// atas-bawah, siap diunggah atau dicetak.
class KtpCombineService {
  /// A4 pada 200 DPI: cukup tajam untuk dibaca, file tetap kecil.
  static const int pageWidth = 1654;
  static const int pageHeight = 2339;

  /// Rasio kartu KTP (85,6 × 54 mm).
  static const double cardRatio = 85.6 / 54.0;

  /// Mengembalikan JPG satu halaman.
  static Future<Uint8List> combineToJpg(String frontPath, String backPath, {int quality = 85}) async {
    final front = await File(frontPath).readAsBytes();
    final back = await File(backPath).readAsBytes();
    return Isolate.run(() => composeJpg(front, back, quality: quality));
  }

  /// Mengembalikan PDF A4 satu halaman berisi hasil susunan.
  static Future<Uint8List> combineToPdf(String frontPath, String backPath) async {
    final jpg = await combineToJpg(frontPath, backPath);
    final doc = pw.Document();
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: pw.EdgeInsets.zero,
      build: (_) => pw.Image(pw.MemoryImage(jpg), fit: pw.BoxFit.fill),
    ));
    return doc.save();
  }

  /// Dipisah supaya bisa diuji tanpa berkas.
  static Uint8List composeJpg(Uint8List frontBytes, Uint8List backBytes, {int quality = 85}) {
    final page = img.Image(width: pageWidth, height: pageHeight, numChannels: 3);
    img.fill(page, color: img.ColorRgb8(255, 255, 255));

    // Kotak kartu: lebar 62% halaman, dua kotak di tengah dengan jarak.
    final boxW = (pageWidth * 0.62).round();
    final boxH = (boxW / cardRatio).round();
    final gap = (boxH * 0.25).round();
    final top = ((pageHeight - (boxH * 2 + gap)) / 2).round();
    final left = ((pageWidth - boxW) / 2).round();

    for (final (i, bytes) in [frontBytes, backBytes].indexed) {
      final decoded = img.decodeImage(bytes);
      if (decoded == null) {
        throw FormatException('Foto ${i == 0 ? 'depan' : 'belakang'} tidak bisa dibaca.');
      }
      final photo = img.bakeOrientation(decoded);
      // Foto KTP yang diambil tegak diputar agar mendatar seperti kartunya.
      final upright = photo.height > photo.width ? img.copyRotate(photo, angle: -90) : photo;
      // Muat utuh di kotak (tidak ada bagian kartu yang terpotong).
      final scale = (boxW / upright.width) < (boxH / upright.height)
          ? boxW / upright.width
          : boxH / upright.height;
      final w = (upright.width * scale).round();
      final h = (upright.height * scale).round();
      final resized = img.copyResize(upright, width: w, height: h, interpolation: img.Interpolation.cubic);
      final y = top + i * (boxH + gap) + ((boxH - h) / 2).round();
      img.compositeImage(page, resized, dstX: left + ((boxW - w) / 2).round(), dstY: y);
    }
    return Uint8List.fromList(img.encodeJpg(page, quality: quality));
  }
}
