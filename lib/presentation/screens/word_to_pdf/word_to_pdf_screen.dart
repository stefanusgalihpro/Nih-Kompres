import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/l10n/app_lang.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/utils/file_size_formatter.dart';
import '../../../data/models/processed_file_item.dart';
import '../../../services/storage/file_saver_service.dart';
import '../../../services/storage/file_sharing_service.dart';
import '../../../services/word/docx_to_pdf_service.dart';
import '../../shared_widgets/custom_app_bar.dart';
import '../../shared_widgets/result_summary_card.dart';
import '../../shared_widgets/rounded_card.dart';
import '../../shared_widgets/upload_hint.dart';

/// Mengubah dokumen Word (.docx) menjadi PDF, sepenuhnya di HP.
class WordToPdfScreen extends StatefulWidget {
  /// Berkas dari menu Bagikan aplikasi lain.
  final String? initialPath;
  final String? initialName;
  const WordToPdfScreen({super.key, this.initialPath, this.initialName});

  @override
  State<WordToPdfScreen> createState() => _WordToPdfScreenState();
}

class _WordToPdfScreenState extends State<WordToPdfScreen> {
  String? _path;
  String? _name;
  int _size = 0;
  bool _busy = false;
  ProcessedFileItem? _result;
  int _pages = 0;

  @override
  void initState() {
    super.initState();
    final p = widget.initialPath;
    if (p != null && File(p).existsSync()) {
      _path = p;
      _name = widget.initialName ?? p.split(RegExp(r'[\\/]')).last;
      _size = File(p).lengthSync();
    }
  }

  Future<void> _pick() async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['docx', 'doc']);
    final path = files.isEmpty ? null : files.first.path;
    if (path == null || !mounted) return;
    setState(() {
      _path = path;
      _name = files.first.name;
      _size = File(path).lengthSync();
      _result = null;
    });
  }

  Future<void> _convert() async {
    final path = _path;
    if (path == null) return;
    setState(() {
      _busy = true;
      _result = null;
    });
    try {
      final tmp = await getTemporaryDirectory();
      final out = '${tmp.path}/word_${DateTime.now().millisecondsSinceEpoch}.pdf';
      final r = await DocxToPdfService().convert(path, out);
      final name = _name ?? 'dokumen.docx';
      final dot = name.lastIndexOf('.');
      final saved = await FileSaverService().saveProcessedFile(
        tempSourcePath: r.outputPath,
        originalFileName: '${dot > 0 ? name.substring(0, dot) : name}.pdf',
        fileType: ProcessedFileType.wordToPdf,
        originalBytes: _size,
      );
      try {
        File(out).deleteSync();
      } catch (_) {}
      if (mounted) {
        setState(() {
          _result = saved;
          _pages = r.pages;
        });
      }
    } on DocxFormatException catch (e) {
      _snack(e.legacyDoc
          ? context.tr('Format .doc lama atau dokumen berkata sandi belum didukung. Buka di Word, lalu simpan ulang sebagai .docx.',
              'Old .doc files and password-protected documents are not supported. Open it in Word and save it again as .docx.')
          : context.tr('Berkas bukan dokumen Word yang valid.', 'This file is not a valid Word document.'));
    } catch (_) {
      _snack(context.tr('Gagal mengubah dokumen. Coba berkas lain.', 'Could not convert the document. Try another file.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Cadangan untuk tata letak yang rumit: serahkan ke aplikasi Word di HP.
  Future<void> _openInWord() async {
    final path = _path;
    if (path == null) return;
    final ok = await FileSharingService.openFile(path);
    if (!ok) {
      _snack(context.tr('Belum ada aplikasi untuk membuka dokumen Word. Pasang Microsoft Word atau WPS Office.',
          'No app can open Word documents yet. Install Microsoft Word or WPS Office.'));
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.textPrimary(context);
    final subColor = AppColors.textSub(context);
    final result = _result;
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: CustomAppBar(title: context.tr('Word ke PDF', 'Word to PDF')),
      body: ListView(
        padding: const EdgeInsets.all(AppDimensions.spaceL),
        children: [
          RoundedCard(
            onTap: _busy ? null : _pick,
            backgroundColor: AppColors.accentPink(context).withValues(alpha: 0.45),
            padding: const EdgeInsets.all(AppDimensions.spaceXL),
            child: Column(
              children: [
                Container(
                  width: 56.0,
                  height: 56.0,
                  decoration: BoxDecoration(color: AppColors.card(context), shape: BoxShape.circle),
                  child: Icon(Icons.description_outlined, size: AppDimensions.iconL, color: textColor),
                ),
                const SizedBox(height: AppDimensions.spaceM),
                Text(
                  _name ?? context.tr('Pilih Dokumen Word', 'Choose a Word Document'),
                  style: context.text.title.copyWith(fontSize: 16.0, color: textColor),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: AppDimensions.spaceXS),
                Text(
                  _path != null
                      ? FileSizeFormatter.formatBytes(_size)
                      : context.tr('Berkas .docx dari Microsoft Word, WPS, atau Google Dokumen.',
                          '.docx files from Microsoft Word, WPS, or Google Docs.'),
                  style: context.text.bodySmall.copyWith(color: subColor),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppDimensions.spaceM),
                const UploadHint(),
              ],
            ),
          ),
          const SizedBox(height: AppDimensions.spaceM),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline_rounded, size: 18, color: subColor),
              const SizedBox(width: AppDimensions.spaceS),
              Expanded(
                child: Text(
                  context.tr(
                      'Susunan baris dan halaman mengikuti Word, termasuk tabel, kolom, catatan kaki, rumus matematika, grafik, SmartArt, WordArt, dan tanda air.',
                      'Lines and pages follow Word, including tables, columns, footnotes, math equations, charts, SmartArt, WordArt, and watermarks.'),
                  style: context.text.bodySmall.copyWith(color: subColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDimensions.spaceM),
          const _ReviewNotice(),
          const SizedBox(height: AppDimensions.spaceL),
          FilledButton.icon(
            onPressed: _path != null && !_busy ? _convert : null,
            icon: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.picture_as_pdf_outlined),
            label: Text(_busy ? context.tr('Mengubah…', 'Converting…') : context.tr('Ubah ke PDF', 'Convert to PDF')),
          ),
          if (result != null) ...[
            const SizedBox(height: AppDimensions.spaceL),
            ResultSummaryCard(
              fileName: result.outputPath.split(RegExp(r'[\\/]')).last,
              outputPath: result.outputPath,
              originalBytes: result.originalBytes,
              resultBytes: result.resultBytes,
              showSaving: false,
              qualityNotice: context.tr('$_pages halaman', '$_pages page(s)'),
              onOpen: () => FileSharingService.openFile(result.outputPath),
              onShare: () => FileSharingService.shareFile(
                result.outputPath,
                text: context.tr('PDF dari Nih Kompress', 'PDF made with Nih Kompress'),
              ),
            ),
            const SizedBox(height: AppDimensions.spaceM),
            Text(
              context.tr('Ada bagian yang bergeser? Buka dokumen di Word atau WPS, lalu simpan sebagai PDF dari sana.',
                  'Something shifted? Open the document in Word or WPS and save it as PDF from there.'),
              style: context.text.bodySmall.copyWith(color: subColor),
            ),
            const SizedBox(height: AppDimensions.spaceS),
            OutlinedButton.icon(
              onPressed: _openInWord,
              icon: const Icon(Icons.open_in_new_rounded),
              label: Text(context.tr('Buka di Word/WPS', 'Open in Word/WPS')),
            ),
          ],
          const SizedBox(height: AppDimensions.spaceL),
        ],
      ),
    );
  }
}

/// Pengingat bahwa hasil konversi perlu diperiksa sebelum dipakai.
class _ReviewNotice extends StatelessWidget {
  const _ReviewNotice();

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.textPrimary(context);
    return RoundedCard(
      padding: const EdgeInsets.all(AppDimensions.spaceM),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.fact_check_outlined, size: AppDimensions.iconM, color: textColor),
          const SizedBox(width: AppDimensions.spaceM),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('Periksa hasil sebelum digunakan', 'Review the result before using it'),
                  style: context.text.title.copyWith(fontSize: 14.0, color: textColor),
                ),
                const SizedBox(height: AppDimensions.spaceXS),
                Text(
                  context.tr(
                      'Sebagian dokumen mungkin tampil sedikit berbeda dari aslinya, terutama yang memakai font khusus, rumus panjang, atau tata letak rumit. Fitur ini terus kami sempurnakan.',
                      'Some documents may look slightly different from the original, especially those with custom fonts, long equations, or complex layouts. We are still improving this feature.'),
                  style: context.text.bodySmall.copyWith(color: AppColors.textSub(context)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
