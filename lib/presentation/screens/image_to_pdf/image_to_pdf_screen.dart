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
import '../../../services/pdf/pdf_converter_service.dart';
import '../../../services/pdf/pdf_models.dart';
import '../../../services/storage/file_saver_service.dart';
import '../../../services/storage/file_sharing_service.dart';
import '../../shared_widgets/upload_hint.dart';
import '../../shared_widgets/custom_app_bar.dart';
import '../../shared_widgets/preset_selector_chip.dart';
import '../../shared_widgets/result_summary_card.dart';
import '../../shared_widgets/rounded_card.dart';

class ImageToPdfScreen extends StatefulWidget {
  const ImageToPdfScreen({super.key});

  @override
  State<ImageToPdfScreen> createState() => _ImageToPdfScreenState();
}

class _ImageToPdfScreenState extends State<ImageToPdfScreen> {
  final PdfConverterService _converterService = PdfConverterService();
  final List<PlatformFile> _selectedFiles = [];

  PdfPageSizeOption _pageSize = PdfPageSizeOption.a4;
  PdfOrientationOption _orientation = PdfOrientationOption.auto;
  bool _isProcessing = false;
  File? _generatedPdfFile;

  Future<void> _pickImages() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
      );

      if (files.isNotEmpty) {
        setState(() {
          _selectedFiles.addAll(files);
          _generatedPdfFile = null;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('Gagal memilih gambar: $e', 'Could not pick the image: $e'))),
        );
      }
    }
  }

  Future<void> _generatePdf() async {
    if (_selectedFiles.isEmpty) return;

    setState(() {
      _isProcessing = true;
      _generatedPdfFile = null;
    });

    try {
      final tempDir = await getTemporaryDirectory();
      final outputPath = '${tempDir.path}/dokumen_foto_${DateTime.now().millisecondsSinceEpoch}.pdf';

      final validPaths = _selectedFiles
          .map((f) => f.path)
          .where((p) => p != null)
          .cast<String>()
          .toList();

      final totalOriginalBytes = _selectedFiles.fold<int>(
        0,
        (sum, f) => sum + (f.lengthSync() ?? (f.path != null && File(f.path!).existsSync() ? File(f.path!).lengthSync() : 0)),
      );

      final outputFile = await _converterService.imagesToPdf(
        imagePaths: validPaths,
        outputPath: outputPath,
        config: ImageToPdfConfig(
          pageSize: _pageSize,
          orientation: _orientation,
        ),
      );

      final savedItem = await FileSaverService().saveProcessedFile(
        tempSourcePath: outputFile.path,
        originalFileName: 'dokumen_foto_${DateTime.now().millisecondsSinceEpoch}.pdf',
        fileType: ProcessedFileType.imageToPdf,
        originalBytes: totalOriginalBytes,
      );

      setState(() {
        _generatedPdfFile = File(savedItem.outputPath);
        _isProcessing = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.tr('PDF berhasil dibuat.', 'PDF created from your photos.')),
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
          SnackBar(content: Text(context.tr('Gagal membuat PDF: $e', 'Could not create the PDF: $e'))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: CustomAppBar(
        title: context.tr(AppStrings.imageToPdfTitle, 'Photo to PDF'),
        showBackButton: true,
        actions: [
          if (_selectedFiles.isNotEmpty && !_isProcessing)
            IconButton(
              icon: Icon(Icons.delete_sweep_outlined, color: AppColors.textPrimary(context)),
              tooltip: context.tr('Kosongkan', 'Clear'),
              onPressed: () {
                setState(() {
                  _selectedFiles.clear();
                  _generatedPdfFile = null;
                });
              },
            ),
        ],
      ),
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          // 1. Pemilih Gambar
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(AppDimensions.spaceL),
              child: RoundedCard(
                onTap: _isProcessing ? null : _pickImages,
                backgroundColor: AppColors.accentLavender(context).withValues(alpha: 0.4),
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
                        Icons.collections_bookmark_outlined,
                        size: AppDimensions.iconL,
                        color: AppColors.textPrimary(context),
                      ),
                    ),
                    const SizedBox(height: AppDimensions.spaceM),
                    Text(
                      context.tr('Pilih Foto untuk PDF', 'Choose Photos for the PDF'),
                      style: context.text.title.copyWith(fontSize: 16.0),
                    ),
                    const SizedBox(height: AppDimensions.spaceXS),
                    Text(
                      context.tr('Pilih beberapa foto, atur urutan halaman, dan ekspor menjadi satu berkas PDF.', 'Choose photos, set the page order, and export them as one PDF.'),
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

          // 2. Konfigurasi Ukuran & Orientasi Kertas
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppDimensions.spaceL),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.tr('Ukuran Kertas', 'Paper Size'), style: context.text.title.copyWith(fontSize: 15.0)),
                  const SizedBox(height: AppDimensions.spaceS),
                  Row(
                    children: [
                      Expanded(
                        child: PresetSelectorChip(
                          value: PdfPageSizeOption.a4,
                          groupValue: _pageSize,
                          title: context.tr('A4', 'A4'),
                          icon: Icons.description_outlined,
                          onSelected: (val) => setState(() => _pageSize = val),
                        ),
                      ),
                      const SizedBox(width: AppDimensions.spaceS),
                      Expanded(
                        child: PresetSelectorChip(
                          value: PdfPageSizeOption.fitImage,
                          groupValue: _pageSize,
                          title: context.tr('Ikuti Foto', 'Photo Size'),
                          icon: Icons.photo_size_select_large_rounded,
                          onSelected: (val) => setState(() => _pageSize = val),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppDimensions.spaceM),
                  Text(context.tr('Orientasi Halaman', 'Page Orientation'), style: context.text.title.copyWith(fontSize: 15.0)),
                  const SizedBox(height: AppDimensions.spaceS),
                  Row(
                    children: [
                      Expanded(
                        child: PresetSelectorChip(
                          value: PdfOrientationOption.auto,
                          groupValue: _orientation,
                          title: context.tr('Otomatis', 'Auto'),
                          icon: Icons.screen_rotation_rounded,
                          onSelected: (val) => setState(() => _orientation = val),
                        ),
                      ),
                      const SizedBox(width: AppDimensions.spaceS),
                      Expanded(
                        child: PresetSelectorChip(
                          value: PdfOrientationOption.portrait,
                          groupValue: _orientation,
                          title: context.tr('Tegak', 'Portrait'),
                          icon: Icons.crop_portrait_rounded,
                          onSelected: (val) => setState(() => _orientation = val),
                        ),
                      ),
                      const SizedBox(width: AppDimensions.spaceS),
                      Expanded(
                        child: PresetSelectorChip(
                          value: PdfOrientationOption.landscape,
                          groupValue: _orientation,
                          title: context.tr('Mendatar', 'Landscape'),
                          icon: Icons.crop_landscape_rounded,
                          onSelected: (val) => setState(() => _orientation = val),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppDimensions.spaceL),
                ],
              ),
            ),
          ),

          // 3. Hasil PDF
          if (_generatedPdfFile != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(AppDimensions.spaceL),
                child: ResultSummaryCard(
                  fileName: _generatedPdfFile!.uri.pathSegments.last,
                  outputPath: _generatedPdfFile!.path,
                  originalBytes: _selectedFiles.fold<int>(
                    0,
                    (sum, f) => sum + (f.lengthSync() ?? (f.path != null && File(f.path!).existsSync() ? File(f.path!).lengthSync() : 0)),
                  ),
                  resultBytes: _generatedPdfFile!.lengthSync(),
                  onOpen: () async {
                    final ok = await FileSharingService.openFile(_generatedPdfFile!.path);
                    if (!ok && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(context.tr('Tidak dapat membuka dokumen PDF', 'Could not open the PDF'))),
                      );
                    }
                  },
                  onShare: () async {
                    await FileSharingService.shareFile(
                      _generatedPdfFile!.path,
                      text: context.tr('Dokumen PDF dibuat dengan Nih Kompress', 'PDF created with Nih Kompress'),
                    );
                  },
                ),
              ),
            ),

          // 4. Daftar Urutan Gambar (Dapat Diubah Urutannya)
          if (_selectedFiles.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppDimensions.spaceL),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      context.tr('Urutan Halaman (${_selectedFiles.length})', 'Page Order (${_selectedFiles.length})'),
                      style: context.text.headline.copyWith(fontSize: 16.0),
                    ),
                    Text(
                      context.tr('Geser untuk mengubah urutan', 'Drag to reorder'),
                      style: context.text.bodySmall,
                    ),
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
                              color: AppColors.accentLavender(context),
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text(
                                '${index + 1}',
                                style: context.text.badge,
                              ),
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
      bottomSheet: _selectedFiles.isNotEmpty && !_isProcessing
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
                    onPressed: _generatePdf,
                    icon: Icon(Icons.picture_as_pdf_rounded, color: AppColors.card(context)),
                    label: Text(
                      context.tr('Buat PDF (${_selectedFiles.length} Halaman)', 'Create PDF (${_selectedFiles.length} Pages)'),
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
