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
import '../../../services/pdf/pdf_merge_service.dart';
import '../../../services/storage/file_saver_service.dart';
import '../../../services/storage/file_sharing_service.dart';
import '../../shared_widgets/upload_hint.dart';
import '../../shared_widgets/custom_app_bar.dart';
import '../../shared_widgets/result_summary_card.dart';
import '../../shared_widgets/rounded_card.dart';

class MergePdfScreen extends StatefulWidget {
  const MergePdfScreen({super.key});

  @override
  State<MergePdfScreen> createState() => _MergePdfScreenState();
}

class _MergePdfScreenState extends State<MergePdfScreen> {
  final PdfMergeService _mergeService = PdfMergeService();
  final List<PlatformFile> _selectedFiles = [];

  bool _isProcessing = false;
  File? _mergedPdfFile;

  Future<void> _pickPdfs() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );

      if (files.isNotEmpty) {
        setState(() {
          _selectedFiles.addAll(files);
          _mergedPdfFile = null;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('Gagal memilih dokumen PDF: $e', 'Could not pick the PDF: $e'))),
        );
      }
    }
  }

  Future<void> _startMerge() async {
    if (_selectedFiles.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('Pilih minimal 2 berkas PDF untuk digabungkan', 'Choose at least 2 PDFs to merge'))),
      );
      return;
    }

    setState(() {
      _isProcessing = true;
      _mergedPdfFile = null;
    });

    try {
      final tempDir = await getTemporaryDirectory();
      final outputPath = '${tempDir.path}/merged_${DateTime.now().millisecondsSinceEpoch}.pdf';

      final validPaths = _selectedFiles
          .map((f) => f.path)
          .where((p) => p != null)
          .cast<String>()
          .toList();

      final totalOriginalBytes = _selectedFiles.fold<int>(
        0,
        (sum, f) => sum + (f.lengthSync() ?? (f.path != null && File(f.path!).existsSync() ? File(f.path!).lengthSync() : 0)),
      );

      final resultFile = await _mergeService.mergePdfs(
        inputPaths: validPaths,
        outputPath: outputPath,
      );

      final savedItem = await FileSaverService().saveProcessedFile(
        tempSourcePath: resultFile.path,
        originalFileName: 'dokumen_gabungan_${DateTime.now().millisecondsSinceEpoch}.pdf',
        fileType: ProcessedFileType.mergedPdf,
        originalBytes: totalOriginalBytes,
      );

      setState(() {
        _mergedPdfFile = File(savedItem.outputPath);
        _isProcessing = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.tr('PDF berhasil digabungkan.', 'PDFs merged.')),
            backgroundColor: AppColors.deepMauve,
          ),
        );
      }
    } catch (e) {
      setState(() {
        _isProcessing = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('Gagal menggabungkan PDF: $e', 'Could not merge the PDFs: $e'))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: CustomAppBar(
        title: context.tr(AppStrings.mergePdfTitle, 'Merge PDF'),
        showBackButton: true,
        actions: [
          if (_selectedFiles.isNotEmpty && !_isProcessing)
            IconButton(
              icon: Icon(Icons.delete_sweep_outlined, color: AppColors.textPrimary(context)),
              tooltip: context.tr('Kosongkan', 'Clear'),
              onPressed: () {
                setState(() {
                  _selectedFiles.clear();
                  _mergedPdfFile = null;
                });
              },
            ),
        ],
      ),
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          // 1. Tombol Tambah Berkas PDF
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(AppDimensions.spaceL),
              child: RoundedCard(
                onTap: _isProcessing ? null : _pickPdfs,
                backgroundColor: AppColors.accentPink(context).withValues(alpha: 0.35),
                padding: const EdgeInsets.all(AppDimensions.spaceXL),
                child: Column(
                  children: [
                    Container(
                      width: 58.0,
                      height: 58.0,
                      decoration: BoxDecoration(
                        color: AppColors.card(context),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.call_merge_rounded,
                        size: AppDimensions.iconL,
                        color: AppColors.textPrimary(context),
                      ),
                    ),
                    const SizedBox(height: AppDimensions.spaceM),
                    Text(
                      context.tr('Pilih Berkas PDF', 'Choose PDF Files'),
                      style: context.text.title.copyWith(fontSize: 16.0),
                    ),
                    const SizedBox(height: AppDimensions.spaceXS),
                    Text(
                      context.tr('Pilih minimal 2 dokumen PDF untuk disatukan menjadi satu berkas rapi.', 'Choose at least 2 PDFs to combine into one file.'),
                      style: context.text.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppDimensions.spaceM),
                    const UploadHint(),
                  ],
                ),
              ),
            ),
          ),

          // 2. Hasil Merge
          if (_mergedPdfFile != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppDimensions.spaceL),
                child: ResultSummaryCard(
                  fileName: _mergedPdfFile!.uri.pathSegments.last,
                  outputPath: _mergedPdfFile!.path,
                  originalBytes: _selectedFiles.fold<int>(
                    0,
                    (sum, f) => sum + (f.lengthSync() ?? (f.path != null && File(f.path!).existsSync() ? File(f.path!).lengthSync() : 0)),
                  ),
                  resultBytes: _mergedPdfFile!.lengthSync(),
                  onOpen: () async {
                    final ok = await FileSharingService.openFile(_mergedPdfFile!.path);
                    if (!ok && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(context.tr('Tidak dapat membuka dokumen PDF', 'Could not open the PDF'))),
                      );
                    }
                  },
                  onShare: () async {
                    await FileSharingService.shareFile(
                      _mergedPdfFile!.path,
                      text: context.tr('Dokumen PDF digabungkan dengan Nih Kompress', 'PDF merged with Nih Kompress'),
                    );
                  },
                ),
              ),
            ),

          // 3. Daftar Dokumen & Reordering
          if (_selectedFiles.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.spaceL,
                  AppDimensions.spaceM,
                  AppDimensions.spaceL,
                  AppDimensions.spaceS,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      context.tr('Urutan Dokumen (${_selectedFiles.length})', 'Document Order (${_selectedFiles.length})'),
                      style: context.text.headline.copyWith(fontSize: 16.0),
                    ),
                    Text(context.tr('Geser untuk atur urutan', 'Drag to reorder'), style: context.text.bodySmall),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppDimensions.spaceL,
                vertical: AppDimensions.spaceS,
              ),
              sliver: SliverReorderableList(
                itemCount: _selectedFiles.length,
                onReorderItem: (oldIndex, newIndex) {
                  setState(() {
                    final item = _selectedFiles.removeAt(oldIndex);
                    _selectedFiles.insert(newIndex, item);
                  });
                },
                itemBuilder: (context, index) {
                  final file = _selectedFiles[index];
                  final fileSize = file.lengthSync() ?? (file.path != null && File(file.path!).existsSync() ? File(file.path!).lengthSync() : 0);
                  return Padding(
                    key: ValueKey(file.path ?? index),
                    padding: const EdgeInsets.symmetric(vertical: AppDimensions.spaceXS),
                    child: RoundedCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppDimensions.spaceM,
                        vertical: AppDimensions.spaceS,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 26.0,
                            height: 26.0,
                            decoration: BoxDecoration(
                              color: AppColors.accentPink(context),
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text('${index + 1}', style: context.text.badge),
                            ),
                          ),
                          const SizedBox(width: AppDimensions.spaceM),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(file.name, style: context.text.title.copyWith(fontSize: 13.5)),
                                Text(FileSizeFormatter.formatBytes(fileSize), style: context.text.bodySmall),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18.0),
                            color: AppColors.textSub(context),
                            onPressed: () {
                              setState(() {
                                _selectedFiles.removeAt(index);
                              });
                            },
                          ),
                          Icon(Icons.drag_handle_rounded, color: AppColors.textSub(context)),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],

          const SliverToBoxAdapter(child: SizedBox(height: 100.0)),
        ],
      ),
      bottomSheet: _selectedFiles.length >= 2 && !_isProcessing
          ? Container(
              padding: const EdgeInsets.all(AppDimensions.spaceM),
              decoration: BoxDecoration(
                color: AppColors.card(context),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.cardShadow.withValues(alpha: 0.1),
                    blurRadius: 16.0,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: SafeArea(
                child: SizedBox(
                  width: double.infinity,
                  height: 52.0,
                  child: ElevatedButton.icon(
                    onPressed: _startMerge,
                    icon: Icon(Icons.call_merge_rounded, color: AppColors.card(context)),
                    label: Text(
                      context.tr('Gabungkan ${_selectedFiles.length} PDF Sekarang', 'Merge ${_selectedFiles.length} PDFs Now'),
                      style: context.text.button.copyWith(color: AppColors.card(context)),
                    ),
                  ),
                ),
              ),
            )
          : null,
    );
  }
}
