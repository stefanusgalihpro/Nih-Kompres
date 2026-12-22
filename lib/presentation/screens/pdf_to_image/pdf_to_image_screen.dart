import '../../../core/l10n/app_lang.dart';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/utils/file_size_formatter.dart';
import '../../../data/models/processed_file_item.dart';
import '../../../services/pdf/pdf_to_image_service.dart';
import '../../../services/quality_mode.dart';
import '../../../services/storage/file_saver_service.dart';
import '../../../services/storage/file_sharing_service.dart';
import '../../shared_widgets/custom_app_bar.dart';
import '../../shared_widgets/rounded_card.dart';

/// Mengubah tiap halaman PDF jadi gambar JPG.
class PdfToImageScreen extends StatefulWidget {
  const PdfToImageScreen({super.key});

  @override
  State<PdfToImageScreen> createState() => _PdfToImageScreenState();
}

class _PdfToImageScreenState extends State<PdfToImageScreen> {
  String? _pdfPath;
  String? _pdfName;
  int _pdfSize = 0;
  bool _sharp = false;
  bool _busy = false;
  final List<ProcessedFileItem> _results = [];

  Future<void> _pick() async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
    final path = files.isEmpty ? null : files.first.path;
    if (path == null || !mounted) return;
    setState(() {
      _pdfPath = path;
      _pdfName = files.first.name;
      _pdfSize = File(path).lengthSync();
      _results.clear();
    });
  }

  Future<void> _convert() async {
    final path = _pdfPath;
    if (path == null) return;
    setState(() {
      _busy = true;
      _results.clear();
    });
    try {
      final tmp = await getTemporaryDirectory();
      final outDir = Directory('${tmp.path}/pdf_pages_${DateTime.now().millisecondsSinceEpoch}');
      final pages = await PdfToImageService().render(path, outDir.path, dpi: _sharp ? (await Quality.isHigh() ? 300 : 200) : 150);
      final saver = FileSaverService();
      final saved = <ProcessedFileItem>[];
      for (final page in pages) {
        saved.add(await saver.saveProcessedFile(
          tempSourcePath: page,
          originalFileName: page.split(RegExp(r'[\\/]')).last,
          fileType: ProcessedFileType.pdfToImage,
          originalBytes: pages.isEmpty ? 0 : _pdfSize ~/ pages.length,
        ));
      }
      try {
        outDir.deleteSync(recursive: true);
      } catch (_) {}
      if (mounted) setState(() => _results.addAll(saved));
      if (saved.isEmpty) _snack(context.tr('PDF ini tidak punya halaman.', 'This PDF has no pages.'));
    } on FormatException catch (e) {
      _snack(e.message);
    } on UnsupportedError catch (e) {
      _snack(e.message ?? context.tr('Fitur ini butuh HP Android.', 'This feature needs an Android phone.'));
    } catch (_) {
      _snack(context.tr('Gagal mengubah PDF. Coba berkas lain.', 'Could not convert the PDF. Try another file.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: CustomAppBar(title: context.tr('PDF ke Gambar', 'PDF to Image')),
      body: ListView(
        padding: const EdgeInsets.all(AppDimensions.spaceL),
        children: [
          Text(
            context.tr('Setiap halaman PDF disimpan sebagai gambar JPG di folder Pictures/NihKompress. Cocok untuk portal yang hanya menerima gambar.', 'Each PDF page is saved as a JPG in Pictures/NihKompress. Useful for portals that only accept images.'),
            style: context.text.bodySmall,
          ),
          const SizedBox(height: AppDimensions.spaceL),
          RoundedCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: Icon(Icons.picture_as_pdf_outlined, color: AppColors.textPrimary(context)),
              title: Text(_pdfName ?? context.tr('Pilih berkas PDF', 'Choose a PDF'), style: context.text.title.copyWith(fontSize: 14.0)),
              subtitle: _pdfPath == null
                  ? null
                  : Text(FileSizeFormatter.formatBytes(_pdfSize), style: context.text.bodySmall),
              trailing: Text(_pdfPath == null ? context.tr('Pilih', 'Choose') : context.tr('Ganti', 'Change'),
                  style: context.text.title.copyWith(fontSize: 13.0)),
              onTap: _busy ? null : _pick,
            ),
          ),
          const SizedBox(height: AppDimensions.spaceL),
          Text(context.tr('Kualitas gambar', 'Image quality'), style: context.text.title.copyWith(fontSize: 14.0)),
          SizedBox(height: AppDimensions.spaceS),
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: false, label: Text(context.tr('Standar', 'Standard'))),
              ButtonSegment(value: true, label: Text(context.tr('Tajam', 'Sharp'))),
            ],
            selected: {_sharp},
            onSelectionChanged: (v) => setState(() => _sharp = v.first),
          ),
          const SizedBox(height: AppDimensions.spaceXS),
          Text(
            _sharp ? context.tr('Teks kecil lebih jelas, ukuran file lebih besar.', 'Small text is clearer; files are larger.') : context.tr('Cocok untuk diunggah dan dibaca di HP.', 'Good for uploading and reading on a phone.'),
            style: context.text.bodySmall,
          ),
          const SizedBox(height: AppDimensions.spaceL),
          FilledButton.icon(
            onPressed: _pdfPath != null && !_busy ? _convert : null,
            icon: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.image_outlined),
            label: Text(_busy ? context.tr('Mengubah…', 'Converting…') : context.tr('Ubah ke Gambar', 'Convert to Images')),
          ),
          if (_results.isNotEmpty) ...[
            const SizedBox(height: AppDimensions.spaceL),
            Row(
              children: [
                Expanded(
                  child: Text(context.tr('${_results.length} gambar tersimpan', '${_results.length} image(s) saved'),
                      style: context.text.title.copyWith(fontSize: 14.0)),
                ),
                TextButton.icon(
                  onPressed: () => FileSharingService.shareFiles([for (final r in _results) r.outputPath]),
                  icon: const Icon(Icons.share_outlined),
                  label: Text(context.tr('Bagikan semua', 'Share all')),
                ),
              ],
            ),
            const SizedBox(height: AppDimensions.spaceS),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: AppDimensions.spaceS,
              crossAxisSpacing: AppDimensions.spaceS,
              childAspectRatio: 0.72,
              children: [
                for (final (i, r) in _results.indexed)
                  InkWell(
                    onTap: () => FileSharingService.openFile(r.outputPath),
                    child: Column(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8.0),
                            child: Image.file(File(r.outputPath), fit: BoxFit.cover, cacheWidth: 300),
                          ),
                        ),
                        const SizedBox(height: AppDimensions.spaceXS),
                        Text(context.tr('Hal. ${i + 1} · ${FileSizeFormatter.formatBytes(r.resultBytes)}', 'Pg. ${i + 1} · ${FileSizeFormatter.formatBytes(r.resultBytes)}'),
                            style: context.text.bodySmall),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
