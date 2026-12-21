import 'dart:io';
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../image/image_header.dart';
import '../ocr/ocr_service.dart';
import 'pdf_models.dart';

class PdfConverterService {
  /// Mengonversi satu atau beberapa gambar menjadi satu berkas PDF tunggal
  /// Mendukung format A4 atau Fit Image, orientasi Tegak / Mendatar / Otomatis.
  Future<File> imagesToPdf({
    required List<String> imagePaths,
    required String outputPath,
    ImageToPdfConfig config = const ImageToPdfConfig(),
    Map<String, List<OcrLine>>? ocr,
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
            final lines = ocr?[imagePath];
            final picture = pw.Center(child: pw.Image(image, fit: pw.BoxFit.contain));
            if (lines == null || lines.isEmpty || format == PdfPageFormat.undefined) return picture;
            return pw.Stack(children: [picture, ..._textLayer(format, config.margin, imageBytes, lines)]);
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
  /// tanpa decode penuh, EXIF orientation diperhitungkan).
  static bool isLandscapeImage(List<int> bytes) {
    final data = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    final size = ImageHeader.orientedSize(data);
    return size != null && size.width > size.height;
  }

  /// Lapisan teks tak terlihat di atas gambar supaya PDF bisa dicari dan
  /// teksnya bisa disalin, tapi tampilannya tetap foto asli.
  static List<pw.Widget> _textLayer(PdfPageFormat format, double margin, Uint8List bytes, List<OcrLine> lines) {
    final size = ImageHeader.orientedSize(bytes);
    if (size == null) return const [];
    final aw = format.width - 2 * margin, ah = format.height - 2 * margin;
    final scale = (aw / size.width) < (ah / size.height) ? aw / size.width : ah / size.height;
    final dw = size.width * scale, dh = size.height * scale;
    final ox = (aw - dw) / 2, oy = (ah - dh) / 2;
    final out = <pw.Widget>[];
    for (final l in lines) {
      // Font bawaan PDF hanya Latin-1.
      final text = String.fromCharCodes(l.text.runes.where((c) => c >= 32 && c <= 255));
      if (text.trim().isEmpty) continue;
      final w = l.box.width * dw, h = l.box.height * dh;
      if (w <= 0 || h <= 0) continue;
      out.add(pw.Positioned(
        left: ox + l.box.left * dw,
        top: oy + l.box.top * dh,
        child: pw.SizedBox(
          width: w,
          height: h,
          child: pw.FittedBox(
            fit: pw.BoxFit.fill,
            child: pw.Text(text,
                style: pw.TextStyle(fontSize: 10, renderingMode: PdfTextRenderingMode.invisible)),
          ),
        ),
      ));
    }
    return out;
  }
}
