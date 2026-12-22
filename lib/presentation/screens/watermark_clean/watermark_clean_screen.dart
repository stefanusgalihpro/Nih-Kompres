import '../../../core/l10n/app_lang.dart';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/theme/text_styles.dart';
import '../../../data/models/processed_file_item.dart';
import '../../../services/image/watermark_cleaner_service.dart';
import '../../../services/pdf/pdf_converter_service.dart';
import '../../../services/pdf/pdf_to_image_service.dart';
import '../../../services/storage/file_saver_service.dart';
import '../../../services/storage/file_sharing_service.dart';
import '../../shared_widgets/custom_app_bar.dart';
import '../../shared_widgets/rounded_card.dart';

/// Hapus tulisan "Scanned with CamScanner" dari hasil scan sendiri.
class WatermarkCleanScreen extends StatefulWidget {
  const WatermarkCleanScreen({super.key});

  @override
  State<WatermarkCleanScreen> createState() => _WatermarkCleanScreenState();
}

class _WatermarkCleanScreenState extends State<WatermarkCleanScreen> {
  List<String> _inputs = [];
  bool _isPdf = false;
  String _name = '';
  bool _busy = false;
  String? _before;
  String? _after;
  int _found = 0;
  int _pages = 0;
  List<String> _cleanedPages = [];
  ProcessedFileItem? _saved;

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
      _inputs = paths;
      _isPdf = pdf;
      _name = files.first.name;
      _before = _after = null;
      _saved = null;
      _cleanedPages = [];
    });
    _process();
  }

  Future<void> _process() async {
    setState(() => _busy = true);
    try {
      final tmp = await getTemporaryDirectory();
      final dir = Directory('${tmp.path}/wm_${DateTime.now().millisecondsSinceEpoch}')..createSync();
      final pages = _isPdf ? await PdfToImageService().render(_inputs.first, dir.path, dpi: 200, quality: 92) : _inputs;
      final out = <String>[];
      var found = 0;
      for (var i = 0; i < pages.length; i++) {
        final o = '${dir.path}/bersih_${i + 1}.jpg';
        if (await WatermarkCleaner.cleanFile(pages[i], o)) found++;
        out.add(o);
      }
      if (!mounted) return;
      setState(() {
        _before = pages.isEmpty ? null : pages.first;
        _after = out.isEmpty ? null : out.first;
        _cleanedPages = out;
        _found = found;
        _pages = pages.length;
      });
      if (found == 0) _snack(context.tr('Tidak ketemu tanda CamScanner di pojok kanan bawah.', 'No CamScanner mark found in the bottom-right corner.'));
    } on UnsupportedError catch (e) {
      _snack(e.message ?? context.tr('Fitur ini butuh HP Android.', 'This feature needs an Android phone.'));
    } catch (_) {
      _snack(context.tr('Gagal membaca berkas. Coba berkas lain.', 'Could not read the file. Try another file.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      final saver = FileSaverService();
      final origBytes = _inputs.fold<int>(0, (a, p) => a + File(p).lengthSync());
      if (_isPdf) {
        final tmp = await getTemporaryDirectory();
        final pdf = await PdfConverterService().imagesToPdf(
          imagePaths: _cleanedPages,
          outputPath: '${tmp.path}/bersih_${DateTime.now().millisecondsSinceEpoch}.pdf',
        );
        _saved = await saver.saveProcessedFile(
          tempSourcePath: pdf.path,
          originalFileName: _name,
          fileType: ProcessedFileType.cleanedPdf,
          originalBytes: origBytes,
        );
      } else {
        for (var i = 0; i < _cleanedPages.length; i++) {
          _saved = await saver.saveProcessedFile(
            tempSourcePath: _cleanedPages[i],
            originalFileName: '${_inputs[i].split(RegExp(r'[\\/]')).last.split('.').first}.jpg',
            fileType: ProcessedFileType.cleanedImage,
            originalBytes: File(_inputs[i]).lengthSync(),
          );
        }
      }
      if (mounted) setState(() {});
      _snack(_isPdf ? context.tr('PDF bersih tersimpan.', 'Clean PDF saved.') : context.tr('${_cleanedPages.length} foto bersih tersimpan.', '${_cleanedPages.length} clean photo(s) saved.'));
    } catch (_) {
      _snack(context.tr('Gagal menyimpan.', 'Could not save.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = AppColors.textPrimary(context);
    final sub = AppColors.textSub(context);
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: CustomAppBar(title: context.tr('Hapus Tanda Scan', 'Remove Scan Mark')),
      body: ListView(
        padding: const EdgeInsets.all(AppDimensions.spaceL),
        children: [
          Text(
            context.tr('Buang tulisan "Scanned with CamScanner" di pojok kanan bawah hasil scan kamu. Bagian lain halaman tidak diubah.', 'Remove the "Scanned with CamScanner" text from the bottom-right corner of your scans. The rest of the page is unchanged.'),
            style: AppTextStyles.body.copyWith(color: sub),
          ),
          const SizedBox(height: AppDimensions.spaceL),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => _pick(pdf: true),
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  label: Text(context.tr('Pilih PDF', 'Choose PDF')),
                ),
              ),
              const SizedBox(width: AppDimensions.spaceS),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => _pick(pdf: false),
                  icon: const Icon(Icons.image_outlined),
                  label: Text(context.tr('Pilih foto', 'Choose photo')),
                ),
              ),
            ],
          ),
          if (_busy) ...[
            const SizedBox(height: AppDimensions.spaceL),
            const Center(child: CircularProgressIndicator()),
          ],
          if (_before != null && _after != null && !_busy) ...[
            const SizedBox(height: AppDimensions.spaceL),
            Text(context.tr('Tanda ditemukan di $_found dari $_pages halaman', 'Mark found on $_found of $_pages pages'),
                style: AppTextStyles.title.copyWith(fontSize: 14, color: text)),
            const SizedBox(height: AppDimensions.spaceS),
            Text(context.tr('Cek pojok kanan bawah halaman pertama:', 'Check the bottom-right corner of the first page:'), style: AppTextStyles.bodySmall.copyWith(color: sub)),
            const SizedBox(height: AppDimensions.spaceS),
            Row(
              children: [
                Expanded(child: _Corner(label: context.tr('Sebelum', 'Before'), path: _before!)),
                const SizedBox(width: AppDimensions.spaceS),
                Expanded(child: _Corner(label: context.tr('Sesudah', 'After'), path: _after!)),
              ],
            ),
            const SizedBox(height: AppDimensions.spaceL),
            if (_saved == null)
              FilledButton.icon(
                onPressed: _found == 0 ? null : _save,
                icon: const Icon(Icons.save_alt_rounded),
                label: Text(_isPdf ? context.tr('Simpan PDF bersih', 'Save clean PDF') : context.tr('Simpan foto bersih', 'Save clean photos')),
              )
            else
              FilledButton.icon(
                onPressed: () => FileSharingService.shareFiles(
                    _isPdf ? [_saved!.outputPath] : _cleanedPages),
                icon: const Icon(Icons.share_rounded),
                label: Text(context.tr('Bagikan', 'Share')),
              ),
          ],
        ],
      ),
    );
  }
}

/// Menampilkan potongan pojok kanan bawah halaman.
class _Corner extends StatelessWidget {
  final String label;
  final String path;
  const _Corner({required this.label, required this.path});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSub(context))),
        const SizedBox(height: 4),
        RoundedCard(
          padding: EdgeInsets.zero,
          child: ClipRRect(
            borderRadius: AppDimensions.roundedMedium,
            child: AspectRatio(
              aspectRatio: 1.6,
              child: FittedBox(
                fit: BoxFit.cover,
                alignment: Alignment.bottomRight,
                clipBehavior: Clip.hardEdge,
                child: SizedBox(
                  width: 1000,
                  height: 1414,
                  child: Image.file(File(path), fit: BoxFit.fill),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
