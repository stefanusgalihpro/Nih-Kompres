import '../../../core/l10n/app_lang.dart';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/utils/file_size_formatter.dart';
import '../../../data/models/processed_file_item.dart';
import '../../../services/pdf/pdf_compressor_service.dart';
import '../../../services/pdf/pdf_models.dart';
import '../../../services/pdf/pdf_split_service.dart';
import '../../../services/storage/file_saver_service.dart';
import '../../../services/storage/file_sharing_service.dart';
import '../../shared_widgets/upload_hint.dart';
import '../../shared_widgets/custom_app_bar.dart';
import '../../shared_widgets/result_summary_card.dart';
import '../../shared_widgets/rounded_card.dart';

class PdfSplitScreen extends StatefulWidget {
  const PdfSplitScreen({super.key});

  @override
  State<PdfSplitScreen> createState() => _PdfSplitScreenState();
}

class _PdfSplitScreenState extends State<PdfSplitScreen> {
  final PdfCompressorService _inspector = PdfCompressorService();
  final PdfSplitService _splitService = PdfSplitService();
  final TextEditingController _rangeController = TextEditingController(text: '1');

  String? _filePath;
  String? _fileName;
  int _originalBytes = 0;
  PdfInspectionResult? _inspection;
  bool _isProcessing = false;
  File? _resultFile;

  @override
  void dispose() {
    _rangeController.dispose();
    super.dispose();
  }

  Future<void> _pickPdf() async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );
      if (file != null && file.path != null) {
        final f = File(file.path!);
        final size = f.existsSync() ? f.lengthSync() : (file.lengthSync() ?? 0);
        setState(() {
          _filePath = file.path!;
          _fileName = file.name;
          _originalBytes = size;
          _inspection = null;
          _resultFile = null;
        });
        try {
          final info = await _inspector.inspectPdf(file.path!);
          if (mounted) {
            setState(() {
              _inspection = info;
              _rangeController.text = info.pageCount > 1 ? '1-${info.pageCount}' : '1';
            });
          }
        } catch (_) {}
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('Gagal memilih PDF: $e', 'Could not pick the PDF: $e'))),
        );
      }
    }
  }

  Future<void> _startSplit() async {
    if (_filePath == null) return;
    final maxPages = _inspection?.pageCount ?? 999;
    final pages = PdfSplitService.parsePageRange(_rangeController.text, maxPages);
    if (pages.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('Format halaman tidak valid. Contoh: 1-3, 5', 'Invalid page format. Example: 1-3, 5'))),
      );
      return;
    }

    setState(() {
      _isProcessing = true;
      _resultFile = null;
    });

    try {
      final tempDir = await getTemporaryDirectory();
      final outPath = '${tempDir.path}/split_${DateTime.now().millisecondsSinceEpoch}.pdf';
      final file = await _splitService.extractPages(
        inputPath: _filePath!,
        outputPath: outPath,
        pages: pages,
      );

      final saved = await FileSaverService().saveProcessedFile(
        tempSourcePath: file.path,
        originalFileName: _fileName ?? 'dokumen.pdf',
        fileType: ProcessedFileType.splitPdf,
        originalBytes: _originalBytes,
      );

      if (mounted) {
        setState(() {
          _resultFile = File(saved.outputPath);
          _isProcessing = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.tr('${pages.length} halaman berhasil diekstrak.', '${pages.length} page(s) extracted.')),
            backgroundColor: AppColors.deepMauve,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('Gagal memisahkan PDF: $e', 'Could not split the PDF: $e'))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.textPrimary(context);
    final subColor = AppColors.textSub(context);

    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: CustomAppBar(
        title: context.tr(AppStrings.splitPdfTitle, 'Split PDF'),
        showBackButton: true,
      ),
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.all(AppDimensions.spaceL),
        children: [
          RoundedCard(
            onTap: _isProcessing ? null : _pickPdf,
            backgroundColor: AppColors.accentPink(context).withValues(alpha: 0.45),
            padding: const EdgeInsets.all(AppDimensions.spaceXL),
            child: Column(
              children: [
                Container(
                  width: 56.0,
                  height: 56.0,
                  decoration: BoxDecoration(
                    color: AppColors.card(context),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.content_cut_rounded, size: AppDimensions.iconL, color: textColor),
                ),
                const SizedBox(height: AppDimensions.spaceM),
                Text(
                  _fileName ?? context.tr('Pilih Berkas PDF', 'Choose PDF Files'),
                  style: context.text.title.copyWith(fontSize: 16.0, color: textColor),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: AppDimensions.spaceXS),
                Text(
                  _fileName != null
                      ? '${FileSizeFormatter.formatBytes(_originalBytes)} • ${_inspection?.pageCount ?? '?'} ${context.tr('Halaman', 'Pages')}'
                      : context.tr('Ambil halaman tertentu menjadi PDF baru.', 'Extract selected pages into a new PDF'),
                  style: context.text.bodySmall.copyWith(color: subColor),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppDimensions.spaceM),
                const UploadHint(),
              ],
            ),
          ),
          const SizedBox(height: AppDimensions.spaceL),
          if (_filePath != null) ...[
            Text(
              context.tr('Halaman yang Diekstrak', 'Pages to Extract'),
              style: context.text.title.copyWith(fontSize: 15.0, color: textColor),
            ),
            const SizedBox(height: AppDimensions.spaceS),
            TextField(
              controller: _rangeController,
              style: TextStyle(color: textColor),
              decoration: InputDecoration(
                hintText: context.tr('Contoh: 1-3, 5, 8', 'Example: 1-3, 5, 8'),
                helperText: context.tr('Pisahkan dengan koma (,) atau tanda hubung (-)', 'Separate with commas (,) or hyphens (-)'),
                filled: true,
                fillColor: AppColors.card(context),
                border: OutlineInputBorder(
                  borderRadius: AppDimensions.roundedMedium,
                  borderSide: BorderSide(color: AppColors.border(context)),
                ),
              ),
            ),
            const SizedBox(height: AppDimensions.spaceL),
          ],
          if (_isProcessing)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(AppDimensions.spaceL),
                child: CircularProgressIndicator(),
              ),
            ),
          if (_resultFile != null)
            ResultSummaryCard(
              fileName: _resultFile!.uri.pathSegments.last,
              outputPath: _resultFile!.path,
              originalBytes: _originalBytes,
              resultBytes: _resultFile!.lengthSync(),
              onOpen: () => FileSharingService.openFile(_resultFile!.path),
              onShare: () => FileSharingService.shareFile(
                _resultFile!.path,
                text: context.tr('PDF hasil ekstrak Nih Kompress', 'PDF extracted with Nih Kompress'),
              ),
            ),
          const SizedBox(height: 80.0),
        ],
      ),
      bottomSheet: _filePath != null && !_isProcessing
          ? Container(
              padding: const EdgeInsets.all(AppDimensions.spaceM),
              decoration: BoxDecoration(
                color: AppColors.card(context),
                border: Border(top: BorderSide(color: AppColors.border(context))),
              ),
              child: SafeArea(
                child: SizedBox(
                  width: double.infinity,
                  height: 52.0,
                  child: ElevatedButton.icon(
                    onPressed: _startSplit,
                    icon: const Icon(Icons.content_cut_rounded),
                    label: Text(context.tr('Ekstrak Halaman PDF', 'Extract PDF Pages')),
                  ),
                ),
              ),
            )
          : null,
    );
  }
}
