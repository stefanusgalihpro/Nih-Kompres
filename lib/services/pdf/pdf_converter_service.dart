import 'dart:io';
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'pdf_models.dart';

class PdfConverterService {
  /// Mengonversi satu atau beberapa gambar menjadi satu berkas PDF tunggal
  /// Mendukung format A4 atau Fit Image, orientasi Tegak / Mendatar / Otomatis.
  Future<File> imagesToPdf({
    required List<String> imagePaths,
    required String outputPath,
    ImageToPdfConfig config = const ImageToPdfConfig(),
  }) async {
    if (imagePaths.isEmpty) {
      throw ArgumentError('Daftar gambar tidak boleh kosong');
    }

    final doc = pw.Document(
      title: 'Dokumen Nih Kompress',
      author: 'Nih Kompress',
    );

    for (final imagePath in imagePaths) {
      final file = File(imagePath);
      if (!file.existsSync()) {
        continue;
      }

      final imageBytes = await file.readAsBytes();
      final image = pw.MemoryImage(imageBytes);

      // Tentukan format halaman berdasarkan konfigurasi
      final PdfPageFormat format;
      if (config.pageSize == PdfPageSizeOption.fitImage) {
        // Halaman menyesuaikan dimensi asli gambar
        format = PdfPageFormat.undefined;
      } else {
        // Format A4 Standar
        if (config.orientation == PdfOrientationOption.landscape) {
          format = PdfPageFormat.a4.landscape;
        } else if (config.orientation == PdfOrientationOption.portrait) {
          format = PdfPageFormat.a4.portrait;
        } else {
          // Otomatis: jika gambar lebih lebar daripada tingginya, buat landscape
          format = isLandscapeImage(imageBytes) ? PdfPageFormat.a4.landscape : PdfPageFormat.a4.portrait;
        }
      }

      doc.addPage(
        pw.Page(
          pageFormat: format,
          margin: pw.EdgeInsets.all(config.margin),
          build: (pw.Context context) {
            return pw.Center(
              child: pw.Image(
                image,
                fit: pw.BoxFit.contain,
              ),
            );
          },
        ),
      );
    }

    final outputFile = File(outputPath);
    await outputFile.parent.create(recursive: true);
    final pdfBytes = await doc.save();
    await outputFile.writeAsBytes(pdfBytes);

    return outputFile;
  }

  /// True bila gambar lebih lebar daripada tingginya (dibaca dari header,
  /// tanpa decode penuh). EXIF orientation 5-8 berarti foto diputar 90°.
  static bool isLandscapeImage(List<int> bytes) {
    final data = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    final info = img.findDecoderForData(data)?.startDecode(data);
    if (info == null) return false;
    var width = info.width;
    var height = info.height;
    final orientation = img.decodeJpgExif(data)?.imageIfd.orientation ?? 1;
    if (orientation >= 5 && orientation <= 8) {
      final tmp = width;
      width = height;
      height = tmp;
    }
    return width > height;
  }
}
