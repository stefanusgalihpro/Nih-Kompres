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
          SnackBar(content: Text('Gagal memilih dokumen PDF: $e')),
        );
      }
    }
  }

  Future<void> _startMerge() async {
    if (_selectedFiles.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih minimal 2 berkas PDF untuk digabungkan')),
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
          const SnackBar(
            content: Text('Semua dokumen PDF berhasil disatukan!'),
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
          SnackBar(content: Text('Gagal menggabungkan PDF: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.blushWhite,
      appBar: CustomAppBar(
        title: AppStrings.mergePdfTitle,
        showBackButton: true,
        actions: [
          if (_selectedFiles.isNotEmpty && !_isProcessing)
            IconButton(
              icon: const Icon(Icons.delete_sweep_outlined, color: AppColors.deepMauve),
              tooltip: 'Kosongkan',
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
                backgroundColor: AppColors.softPink.withValues(alpha: 0.35),
                padding: const EdgeInsets.all(AppDimensions.spaceXL),
                child: Column(
                  children: [
                    Container(
                      width: 58.0,
                      height: 58.0,
                      decoration: const BoxDecoration(
                        color: AppColors.white,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.call_merge_rounded,
                        size: AppDimensions.iconL,
                        color: AppColors.deepMauve,
                      ),
                    ),
                    const SizedBox(height: AppDimensions.spaceM),
                    Text(
                      'Pilih Berkas PDF',
                      style: AppTextStyles.title.copyWith(fontSize: 16.0),
                    ),
                    const SizedBox(height: AppDimensions.spaceXS),
                    Text(
                      'Pilih minimal 2 dokumen PDF untuk disatukan menjadi satu berkas rapi.',
                      style: AppTextStyles.bodySmall,
                      textAlign: TextAlign.center,
                    ),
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
                  originalBytes: _selectedFiles.fold<int>(
                    0,
                    (sum, f) => sum + (f.lengthSync() ?? (f.path != null && File(f.path!).existsSync() ? File(f.path!).lengthSync() : 0)),
                  ),
                  resultBytes: _mergedPdfFile!.lengthSync(),
                  onOpen: () async {
                    final ok = await FileSharingService.openFile(_mergedPdfFile!.path);
                    if (!ok && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Tidak dapat membuka dokumen PDF')),
                      );
                    }
                  },
                  onShare: () async {
                    await FileSharingService.shareFile(
                      _mergedPdfFile!.path,
                      text: 'Dokumen PDF digabungkan dengan Nih Kompress',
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
                      'Urutan Dokumen (${_selectedFiles.length})',
                      style: AppTextStyles.headline.copyWith(fontSize: 16.0),
                    ),
                    Text('Geser untuk atur urutan', style: AppTextStyles.bodySmall),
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
                            decoration: const BoxDecoration(
                              color: AppColors.softPink,
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text('${index + 1}', style: AppTextStyles.badge),
                            ),
                          ),
                          const SizedBox(width: AppDimensions.spaceM),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(file.name, style: AppTextStyles.title.copyWith(fontSize: 13.5)),
                                Text(FileSizeFormatter.formatBytes(fileSize), style: AppTextStyles.bodySmall),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18.0),
                            color: AppColors.textMuted,
                            onPressed: () {
                              setState(() {
                                _selectedFiles.removeAt(index);
                              });
                            },
                          ),
                          const Icon(Icons.drag_handle_rounded, color: AppColors.textMuted),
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
                color: AppColors.white,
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
                    icon: const Icon(Icons.call_merge_rounded, color: AppColors.white),
                    label: Text(
                      'Gabungkan ${_selectedFiles.length} PDF Sekarang',
                      style: AppTextStyles.button.copyWith(color: AppColors.white),
                    ),
                  ),
                ),
              ),
            )
          : null,
    );
  }
}
