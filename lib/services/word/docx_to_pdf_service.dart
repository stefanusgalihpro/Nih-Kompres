import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'docx_parser.dart';
import 'docx_pdf_renderer.dart';

export 'docx_parser.dart' show DocxFormatException;

class DocxToPdfResult {
  final String outputPath;
  final int pages;
  const DocxToPdfResult(this.outputPath, this.pages);
}

/// Mengubah dokumen Word (.docx) menjadi PDF di HP, tanpa internet.
/// Huruf Carlito, Caladea, dan Liberation ikut di aplikasi; lebar hurufnya
/// sama dengan Calibri, Cambria, Arial, Times New Roman, dan Courier New,
/// jadi baris dan halaman terpotong di tempat yang sama dengan Word.
/// Huruf bawaan Android dipakai untuk karakter yang tidak ada di sana.
class DocxToPdfService {
  static const _fontDir = '/system/fonts';

  /// Kandidat per gaya; yang pertama ditemukan dipakai. Satu keluarga
  /// dipakai utuh supaya tebal/miring konsisten.
  static const _families = {
    'sans': [
      ['SourceSansPro-Regular.ttf', 'SourceSansPro-Bold.ttf', 'SourceSansPro-Italic.ttf', 'SourceSansPro-BoldItalic.ttf'],
      ['Roboto-Regular.ttf', 'Roboto-Bold.ttf', 'Roboto-Italic.ttf', 'Roboto-BoldItalic.ttf'],
    ],
    'serif': [
      ['NotoSerif-Regular.ttf', 'NotoSerif-Bold.ttf', 'NotoSerif-Italic.ttf', 'NotoSerif-BoldItalic.ttf'],
    ],
  };

  /// Keluarga huruf yang ikut di aplikasi (assets/fonts/docx).
  static const bundledFamilies = ['carlito', 'caladea', 'libsans', 'libserif', 'libmono'];
  static const _styles = ['r', 'b', 'i', 'bi'];

  /// Huruf aplikasi ditambah huruf HP sebagai cadangan.
  static Future<DocxFontFiles> loadFonts() async {
    final out = loadSystemFonts();
    for (final f in bundledFamilies) {
      for (final st in _styles) {
        try {
          final data = await rootBundle.load('assets/fonts/docx/$f-$st.ttf');
          out['$f-$st'] = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
        } catch (_) {}
      }
    }
    return out;
  }

  /// Huruf aplikasi langsung dari folder (untuk pengujian di komputer).
  static DocxFontFiles loadBundledFrom(String dir) => {
        for (final f in bundledFamilies)
          for (final st in _styles)
            if (File('$dir/$f-$st.ttf').existsSync()) '$f-$st': File('$dir/$f-$st.ttf').readAsBytesSync(),
      };

  static DocxFontFiles loadSystemFonts() {
    final out = <String, Uint8List>{};
    for (final e in _families.entries) {
      for (final family in e.value) {
        final files = [for (final f in family) File('$_fontDir/$f')];
        if (!files.every((f) => f.existsSync())) continue;
        // Roboto versi variabel (Android 12+) tidak punya file tebal terpisah.
        if (files.first.lengthSync() > 1500000) continue;
        const styles = ['r', 'b', 'i', 'bi'];
        for (var k = 0; k < 4; k++) {
          out['${e.key}-${styles[k]}'] = files[k].readAsBytesSync();
        }
        break;
      }
    }
    final mono = File('$_fontDir/CutiveMono.ttf');
    if (mono.existsSync()) out['mono-r'] = mono.readAsBytesSync();
    return out;
  }

  /// Melempar [DocxFormatException] bila berkas bukan .docx yang terbaca.
  Future<DocxToPdfResult> convert(String inputPath, String outputPath) async {
    final bytes = await File(inputPath).readAsBytes();
    final fonts = await loadFonts();
    final (pdf, pages) = await Isolate.run(() => convertBytes(bytes, fonts));
    await File(outputPath).writeAsBytes(pdf, flush: true);
    return DocxToPdfResult(outputPath, pages);
  }

  /// Inti konversi, murni Dart (dipakai juga oleh pengujian).
  static Future<(Uint8List, int)> convertBytes(Uint8List docx, DocxFontFiles fonts) {
    final doc = DocxParser.parse(docx);
    return DocxPdfRenderer(doc, fonts).render();
  }
}
