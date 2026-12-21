import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/theme/text_styles.dart';
import '../../../data/models/processed_file_item.dart';
import '../../../services/ocr/ocr_service.dart';
import '../../../services/pdf/pdf_converter_service.dart';
import '../../../services/pdf/pdf_to_image_service.dart';
import '../../../services/storage/file_saver_service.dart';
import '../../../services/storage/file_sharing_service.dart';
import '../../shared_widgets/custom_app_bar.dart';
import '../../shared_widgets/rounded_card.dart';

/// Ambil teks dari foto atau PDF hasil scan, semua dibaca di HP.
class OcrScreen extends StatefulWidget {
  const OcrScreen({super.key});

  @override
  State<OcrScreen> createState() => _OcrScreenState();
}

class _OcrScreenState extends State<OcrScreen> {
  final _text = TextEditingController();
  List<String> _pages = [];
  final Map<String, List<OcrLine>> _lines = {};
  String _name = '';
  bool _busy = false;
  int _done = 0;
  ProcessedFileItem? _saved;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _snack(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _pick({required bool pdf}) async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: pdf ? ['pdf'] : ['jpg', 'jpeg', 'png', 'webp'],
    );
    var paths = [for (final f in files) if (f.path != null) f.path!];
    if (pdf && paths.length > 1) paths = [paths.first];
    if (paths.isEmpty || !mounted) return;
    setState(() {
      _busy = true;
      _name = files.first.name;
      _saved = null;
      _text.clear();
      _lines.clear();
      _done = 0;
    });
    final reader = OcrService();
    try {
      if (pdf) {
        final tmp = await getTemporaryDirectory();
        paths = await PdfToImageService()
            .render(paths.first, '${tmp.path}/ocr_${DateTime.now().millisecondsSinceEpoch}', dpi: 200, quality: 90);
      }
      _pages = paths;
      final buf = StringBuffer();
      for (var i = 0; i < paths.length; i++) {
        final r = await reader.read(paths[i]);
        _lines[paths[i]] = r.lines;
        if (paths.length > 1) buf.writeln('— Halaman ${i + 1} —');
        buf.writeln(r.text.trim());
        buf.writeln();
        if (mounted) setState(() => _done = i + 1);
      }
      _text.text = buf.toString().trim();
      if (_text.text.replaceAll(RegExp(r'— Halaman \d+ —'), '').trim().isEmpty) {
        _snack('Tidak ada teks yang terbaca. Coba foto yang lebih jelas.');
      }
    } on UnsupportedError catch (e) {
      _snack(e.message ?? 'Fitur ini butuh HP Android.');
    } catch (_) {
      _snack('Gagal membaca teks.');
    } finally {
      await reader.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _savePdf() async {
    setState(() => _busy = true);
    try {
      final tmp = await getTemporaryDirectory();
      final pdf = await PdfConverterService().imagesToPdf(
        imagePaths: _pages,
        ocr: _lines,
        outputPath: '${tmp.path}/teks_${DateTime.now().millisecondsSinceEpoch}.pdf',
      );
      _saved = await FileSaverService().saveProcessedFile(
        tempSourcePath: pdf.path,
        originalFileName: '${_name.split('.').first}.pdf',
        fileType: ProcessedFileType.ocrPdf,
        originalBytes: 0,
      );
      _snack('PDF yang bisa dicari tersimpan.');
    } catch (_) {
      _snack('Gagal membuat PDF.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sub = AppColors.textSub(context);
    final text = AppColors.textPrimary(context);
    final hasText = _text.text.trim().isNotEmpty;
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: const CustomAppBar(title: 'Salin Teks (OCR)'),
      body: ListView(
        padding: const EdgeInsets.all(AppDimensions.spaceL),
        children: [
          Text('Ambil tulisan dari foto atau PDF hasil scan, lalu salin atau bagikan. Dibaca di HP.',
              style: AppTextStyles.body.copyWith(color: sub)),
          const SizedBox(height: AppDimensions.spaceL),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => _pick(pdf: false),
                  icon: const Icon(Icons.image_outlined),
                  label: const Text('Pilih foto'),
                ),
              ),
              const SizedBox(width: AppDimensions.spaceS),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => _pick(pdf: true),
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  label: const Text('Pilih PDF'),
                ),
              ),
            ],
          ),
          if (_busy) ...[
            const SizedBox(height: AppDimensions.spaceL),
            const Center(child: CircularProgressIndicator()),
            if (_pages.length > 1)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Membaca halaman $_done dari ${_pages.length}…',
                    textAlign: TextAlign.center, style: AppTextStyles.bodySmall.copyWith(color: sub)),
              ),
          ],
          if (hasText && !_busy) ...[
            const SizedBox(height: AppDimensions.spaceL),
            RoundedCard(
              child: TextField(
                controller: _text,
                maxLines: null,
                style: AppTextStyles.body.copyWith(color: text, height: 1.45),
                decoration: const InputDecoration(border: InputBorder.none, isCollapsed: true),
              ),
            ),
            const SizedBox(height: 4),
            Text('Teks bisa diedit sebelum disalin.', style: AppTextStyles.bodySmall.copyWith(color: sub)),
            const SizedBox(height: AppDimensions.spaceL),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: _text.text));
                      _snack('Teks disalin.');
                    },
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text('Salin'),
                  ),
                ),
                const SizedBox(width: AppDimensions.spaceS),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => SharePlus.instance.share(ShareParams(text: _text.text)),
                    icon: const Icon(Icons.share_rounded),
                    label: const Text('Bagikan'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppDimensions.spaceS),
            if (_saved == null)
              TextButton.icon(
                onPressed: _savePdf,
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('Simpan jadi PDF yang bisa dicari'),
              )
            else
              TextButton.icon(
                onPressed: () => FileSharingService.shareFiles([_saved!.outputPath]),
                icon: const Icon(Icons.share_rounded),
                label: const Text('Bagikan PDF'),
              ),
          ],
        ],
      ),
    );
  }
}
