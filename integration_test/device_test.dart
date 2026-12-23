// Test di HP/emulator Android: menjalankan kode native (PdfBox, PdfRenderer,
// downscaler, encoder WebP) dan membuka semua layar alat.
import 'dart:io';
import 'dart:math';
import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:nih_kompress/app.dart';
import 'package:nih_kompress/data/models/conversion_format.dart';
import 'package:nih_kompress/presentation/screens/crop_rotate/crop_rotate_screen.dart';
import 'package:nih_kompress/presentation/screens/pdf_viewer/pdf_viewer_screen.dart';
import 'package:nih_kompress/services/image/document_edge_detector.dart';
import 'package:nih_kompress/services/image/image_converter_service.dart';
import 'package:nih_kompress/services/image/image_models.dart';
import 'package:nih_kompress/services/image/native_image_downscaler.dart';
import 'package:nih_kompress/services/image/scan_page_processor.dart';
import 'package:nih_kompress/services/image/scan_orientation.dart';
import 'package:nih_kompress/services/pdf/pdf_compressor_service.dart';
import 'package:nih_kompress/services/pdf/pdf_converter_service.dart';
import 'package:nih_kompress/services/pdf/pdf_merge_service.dart';
import 'package:nih_kompress/services/pdf/pdf_split_service.dart';
import 'package:nih_kompress/services/pdf/pdf_to_image_service.dart';
import 'package:nih_kompress/services/pdf/pdf_password_service.dart';
import 'package:nih_kompress/services/pdf/pdf_sign_service.dart';
import 'package:nih_kompress/presentation/screens/home/home_shortcuts.dart';
import 'package:nih_kompress/services/pdf/pdf_organize_service.dart';
import 'package:nih_kompress/services/ocr/ocr_service.dart';
import 'package:nih_kompress/services/image/background_replace_service.dart';
import 'package:nih_kompress/services/word/docx_to_pdf_service.dart';
import 'package:path_provider/path_provider.dart';

late Directory dir;

String noisyPhoto(String name, int w, int h) {
  final rnd = Random(1);
  final im = img.Image(width: w, height: h);
  for (final p in im) {
    p
      ..r = (p.x * 255 ~/ w + rnd.nextInt(60)).clamp(0, 255)
      ..g = (p.y * 255 ~/ h + rnd.nextInt(60)).clamp(0, 255)
      ..b = rnd.nextInt(255);
  }
  final path = '${dir.path}/$name';
  File(path).writeAsBytesSync(img.encodeJpg(im, quality: 95));
  return path;
}

Future<String> makePdf(String name, int pages) async {
  final images = [for (var i = 0; i < pages; i++) noisyPhoto('$name$i.jpg', 1600, 2200)];
  final f = await PdfConverterService().imagesToPdf(imagePaths: images, outputPath: '${dir.path}/$name.pdf');
  return f.path;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    dir = Directory('${(await getTemporaryDirectory()).path}/device_test')..createSync(recursive: true);
  });

  testWidgets('PDF: inspect, compress to target, split, merge, render to images', (t) async {
    final pdf = await makePdf('doc', 3);
    final original = File(pdf).lengthSync();

    final info = await PdfCompressorService().inspectPdf(pdf);
    expect(info.pageCount, 3);

    final res = await PdfCompressorService().compressPdf(
        inputPath: pdf, outputPath: '${dir.path}/doc_small.pdf', targetBytes: 500 * 1024);
    expect(File(res.outputPath).existsSync(), isTrue);
    expect(res.resultBytes, lessThan(original), reason: 'asli $original, hasil ${res.resultBytes}');

    final split = await PdfSplitService()
        .extractPages(inputPath: pdf, outputPath: '${dir.path}/doc_p2.pdf', pages: [2]);
    expect((await PdfCompressorService().inspectPdf(split.path)).pageCount, 1);

    final merged = await PdfMergeService()
        .mergePdfs(inputPaths: [pdf, split.path], outputPath: '${dir.path}/merged.pdf');
    expect((await PdfCompressorService().inspectPdf(merged.path)).pageCount, 4);

    final pages = await PdfToImageService().render(pdf, '${dir.path}/pages');
    expect(pages.length, 3);
    expect(img.decodeJpg(File(pages.first).readAsBytesSync()), isNotNull);

    // Viewer: hitung halaman dan gambar satu halaman saja.
    expect(await PdfToImageService().pageCount(pdf), 3);
    final one = await PdfToImageService().render(pdf, '${dir.path}/one', from: 2, to: 3);
    expect(one.length, 1);
    expect(one.first, endsWith('_hal3.jpg'));
  });

  testWidgets('PDF viewer renders pages lazily', (t) async {
    final pdf = await makePdf('view', 12);
    int pageImages() => Directory(dir.parent.path).listSync(recursive: true)
        .where((f) => f.path.contains('view_') && f.path.endsWith('.jpg')).length;
    final before = pageImages();
    await t.pumpWidget(MaterialApp(home: PdfViewerScreen(path: pdf)));
    for (var i = 0; i < 50 && find.byType(Image).evaluate().isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(Image), findsWidgets);
    expect(find.text('Halaman 1 dari 12'), findsOneWidget);
    expect(pageImages() - before, lessThan(12), reason: 'viewer tidak boleh menggambar semua halaman sekaligus');

    await t.pumpWidget(const SizedBox());
    for (var i = 0; i < 25 && pageImages() > before; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(pageImages(), before, reason: 'gambar halaman harus dibuang setelah penampil ditutup');
  });

  testWidgets('PDF password lock, wrong password, unlock; signature stamp', (t) async {
    final pdf = await makePdf('pw', 2);
    final svc = PdfPasswordService();
    expect(await svc.isLocked(pdf), isFalse);
    final locked = '${dir.path}/pw_locked.pdf';
    await svc.lock(pdf, locked, 'rahasia123');
    expect(await svc.isLocked(locked), isTrue);
    await expectLater(svc.unlock(locked, '${dir.path}/x.pdf', 'salah'), throwsA(isA<WrongPasswordException>()));
    final open = '${dir.path}/pw_open.pdf';
    await svc.unlock(locked, open, 'rahasia123');
    expect(await svc.isLocked(open), isFalse);
    expect((await PdfCompressorService().inspectPdf(open)).pageCount, 2);

    final sig = img.Image(width: 300, height: 100, numChannels: 4);
    img.fillRect(sig, x1: 10, y1: 40, x2: 290, y2: 60, color: img.ColorRgba8(20, 30, 90, 255));
    final png = '${dir.path}/sig.png';
    File(png).writeAsBytesSync(img.encodePng(sig));
    final signed = '${dir.path}/signed.pdf';
    await PdfSignService().stamp(pdfPath: pdf, outputPath: signed, pngPath: png, page: 2, x: 0.5, y: 0.8, w: 0.3, h: 0.07);
    final pages = await PdfToImageService().render(signed, '${dir.path}/signed_pages');
    final p2 = img.decodeJpg(File(pages[1]).readAsBytesSync())!;
    final c = p2.getPixel((p2.width * 0.65).round(), (p2.height * 0.835).round());
    expect(c.b, greaterThan(c.r + 20), reason: 'tinta biru tanda tangan muncul di halaman 2');
  });

  testWidgets('Organize: reorder, rotate, delete, page numbers', (t) async {
    final pdf = await makePdf('org', 3);
    final out = '${dir.path}/org_out.pdf';
    await PdfOrganizeService().organize(input: pdf, output: out, order: [3, 1], rotations: [90, 0], pageNumbers: true);
    expect((await PdfCompressorService().inspectPdf(out)).pageCount, 2);
    final pages = await PdfToImageService().render(out, '${dir.path}/org_pages');
    final first = img.decodeJpg(File(pages[0]).readAsBytesSync())!;
    expect(first.width, greaterThan(first.height), reason: 'halaman 1 diputar 90°');
  });

  testWidgets('OCR reads text and the PDF gets a hidden text layer', (t) async {
    final im = img.Image(width: 1200, height: 500);
    img.fill(im, color: img.ColorRgb8(255, 255, 255));
    img.drawString(im, 'NIH KOMPRESS 2026', font: img.arial48, x: 100, y: 200, color: img.ColorRgb8(0, 0, 0));
    final path = '${dir.path}/ocr.jpg';
    File(path).writeAsBytesSync(img.encodeJpg(im));
    final reader = OcrService();
    final r = await reader.read(path);
    await reader.close();
    expect(r.text.toUpperCase(), contains('KOMPRESS'));
    expect(r.lines, isNotEmpty);
    final pdf = await PdfConverterService().imagesToPdf(imagePaths: [path], ocr: {path: r.lines}, outputPath: '${dir.path}/ocr.pdf');
    final info = await PdfCompressorService().inspectPdf(pdf.path);
    expect(info.hasSearchableText, isTrue, reason: 'PDF punya teks');
  });

  testWidgets('Selfie segmentation runs on device', (t) async {
    final path = noisyPhoto('selfie.jpg', 600, 800);
    final work = '${dir.path}/selfie_work.jpg';
    await BackgroundReplaceService.prepare(path, work);
    final mask = await BackgroundReplaceService().segment(work);
    expect(mask.confidences.length, mask.width * mask.height);
    final out = await BackgroundReplaceService.compose(work, mask, 0x1C5DAB);
    expect(img.decodeJpg(out), isNotNull);
  });

  testWidgets('Huge photo is downscaled natively', (t) async {
    final bytes = File(noisyPhoto('huge.jpg', 6000, 4000)).readAsBytesSync();
    final out = await const NativeImageDownscaler().downscaleIfHuge(bytes);
    final decoded = img.decodeJpg(out)!;
    expect(max(decoded.width, decoded.height), lessThanOrEqualTo(4096));
  });

  testWidgets('Convert to real WebP natively', (t) async {
    final path = noisyPhoto('w.jpg', 800, 600);
    final item = await ImageConverterService().convertSingleImage(
      item: ImageProcessingItem(id: 'w', originalPath: path, fileName: 'w.jpg', originalBytes: File(path).lengthSync()),
      outputPath: '${dir.path}/w.webp',
      options: const ImageConversionOptions(targetFormat: ConversionFormat.webp),
    );
    expect(item.status, ImageProcessingStatus.success, reason: item.errorMessage);
    final head = File(item.resultPath!).readAsBytesSync().sublist(8, 12);
    expect(String.fromCharCodes(head), 'WEBP');
  });

  testWidgets('Scan: edge detection and B&W filter in background', (t) async {
    final page = img.Image(width: 900, height: 1200);
    img.fill(page, color: img.ColorRgb8(60, 60, 60));
    img.fillRect(page, x1: 150, y1: 200, x2: 750, y2: 1000, color: img.ColorRgb8(235, 215, 170));
    final bytes = Uint8List.fromList(img.encodeJpg(page));
    final corners = await DocumentEdgeDetector.detectInBackground(bytes);
    expect(corners.isFull, isFalse, reason: 'kertas harus terdeteksi');
    final out = '${dir.path}/scan.jpg';
    await ScanPageProcessor.processToFile(
        bytes: bytes, corners: corners, mode: ScanFilterMode.bwDocument, outputPath: out);
    final px = img.decodeJpg(File(out).readAsBytesSync())!;
    final c = px.getPixel(px.width ~/ 2, px.height ~/ 2);
    expect((c.r - c.b).abs(), lessThan(8));
  });

  testWidgets('Scan: sideways text is rotated upright automatically', (t) async {
    // Halaman bertulisan, lalu diputar 90° searah jarum jam (seperti form
    // mendatar yang difoto dengan HP tegak).
    final page = img.Image(width: 1400, height: 1000)..clear(img.ColorRgb8(255, 255, 255));
    const lines = ['Nama siswa Materi Program', 'Waktu mulai dan selesai', 'Laporan kegiatan harian',
      'Animation level satu', 'Modelling dan rendering', 'Daftar hadir peserta kelas'];
    for (var i = 0; i < lines.length; i++) {
      img.drawString(page, lines[i], font: img.arial48, x: 60, y: 60 + i * 140, color: img.ColorRgb8(0, 0, 0));
    }
    final upright = Uint8List.fromList(img.encodeJpg(page));
    final sideways = Uint8List.fromList(img.encodeJpg(img.copyRotate(page, angle: 90)));
    expect(await ScanOrientation.guessTurns(upright, DocumentCorners.full, dir.path), 0);
    expect(await ScanOrientation.guessTurns(sideways, DocumentCorners.full, dir.path), 3);
    final ccw = Uint8List.fromList(img.encodeJpg(img.copyRotate(page, angle: 270)));
    expect(await ScanOrientation.guessTurns(ccw, DocumentCorners.full, dir.path), 1);
  });

  testWidgets('Word ke PDF memakai huruf aplikasi dan menghasilkan PDF yang terbaca', (t) async {
    final fonts = await DocxToPdfService.loadFonts();
    expect(fonts.keys, containsAll(['carlito-r', 'carlito-b', 'caladea-r', 'libsans-r', 'libserif-r', 'libmono-r']));
    const ns = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"';
    final body = StringBuffer()
      ..write('<w:p><w:pPr><w:jc w:val="center"/></w:pPr><w:r><w:rPr><w:b/><w:sz w:val="32"/></w:rPr><w:t>Surat Keterangan</w:t></w:r></w:p>')
      ..write('<w:p><w:pPr><w:tabs><w:tab w:val="left" w:pos="2880"/></w:tabs></w:pPr><w:r><w:t>Nama</w:t></w:r><w:r><w:tab/></w:r><w:r><w:t>: Budi</w:t></w:r></w:p>')
      ..write('<w:tbl><w:tblPr><w:tblBorders><w:top w:val="single"/></w:tblBorders></w:tblPr><w:tblGrid><w:gridCol w:w="3000"/><w:gridCol w:w="3000"/></w:tblGrid>')
      ..write('<w:tr><w:tc><w:p><w:r><w:t>Kolom A</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>Kolom B</w:t></w:r></w:p></w:tc></w:tr></w:tbl>');
    for (var i = 0; i < 60; i++) {
      body.write('<w:p><w:r><w:rPr><w:rFonts w:ascii="Times New Roman"/></w:rPr><w:t>Paragraf $i berisi teks panjang agar dokumen lebih dari satu halaman.</w:t></w:r></w:p>');
    }
    final xml = utf8.encode('<?xml version="1.0"?><w:document $ns><w:body>$body</w:body></w:document>');
    final zip = Archive()..addFile(ArchiveFile('word/document.xml', xml.length, xml));
    final docx = '${dir.path}/surat.docx';
    File(docx).writeAsBytesSync(ZipEncoder().encode(zip));
    final r = await DocxToPdfService().convert(docx, '${dir.path}/surat.pdf');
    expect(r.pages, greaterThan(1));
    expect(await PdfToImageService().pageCount(r.outputPath), r.pages);
    final png = await PdfToImageService().render(r.outputPath, '${dir.path}/surat_png', dpi: 60, from: 0, to: 1);
    expect(png, hasLength(1));
  });

  testWidgets('Crop in background', (t) async {
    final bytes = File(noisyPhoto('c.jpg', 800, 600)).readAsBytesSync();
    final out = '${dir.path}/c_out.jpg';
    await cropInBackground(bytes, 1, false, const Rect.fromLTWH(0, 0, 0.5, 0.5), out);
    final r = img.decodeJpg(File(out).readAsBytesSync())!;
    expect([r.width, r.height], [300, 400]);
  });

  testWidgets('Every tool screen opens without errors', (t) async {
    await t.pumpWidget(const ProviderScope(child: NihKompressApp()));
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
    // Lewati perkenalan bila muncul.
    if (find.text('Lewati').evaluate().isNotEmpty) {
      await t.tap(find.text('Lewati'));
      await t.pumpAndSettle();
    }
    // Tutup catatan "Yang baru" bila muncul.
    if (find.text('Oke').evaluate().isNotEmpty) {
      await t.tap(find.text('Oke'));
      await t.pumpAndSettle();
    }
    // Tiap kategori dibuka, lalu tiap alat di dalamnya.
    for (final g in ToolGroup.values) {
      await t.tap(find.text(g.label));
      await t.pumpAndSettle();
      for (final title in [for (final tool in g.tools) tool.title]) {
        final f = find.text(title);
        if (f.evaluate().isEmpty) {
          await t.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first, maxScrolls: 20);
        }
        await t.tap(f.first);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: title);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
      }
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
    }
  });
}
