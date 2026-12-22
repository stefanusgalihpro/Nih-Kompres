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
import '../../../services/image/exif_cleaner_service.dart';
import '../../../services/image/image_models.dart';
import '../../../services/storage/file_saver_service.dart';
import '../../../services/storage/file_sharing_service.dart';
import '../../shared_widgets/upload_hint.dart';
import '../../shared_widgets/custom_app_bar.dart';
import '../../shared_widgets/result_summary_card.dart';
import '../../shared_widgets/rounded_card.dart';

class ExifCleanerScreen extends StatefulWidget {
  const ExifCleanerScreen({super.key});

  @override
  State<ExifCleanerScreen> createState() => _ExifCleanerScreenState();
}

class _ExifCleanerScreenState extends State<ExifCleanerScreen> {
  final ExifCleanerService _cleanerService = ExifCleanerService();
  final List<ImageProcessingItem> _selectedItems = [];
  final List<ExifCleanResult> _results = [];
  bool _isProcessing = false;

  Future<void> _pickImages() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
      );
      if (files.isNotEmpty && mounted) {
        setState(() {
          _results.clear();
          for (final file in files) {
            final path = file.path;
            if (path != null) {
              final f = File(path);
              final bytes = f.existsSync() ? f.lengthSync() : (file.lengthSync() ?? 0);
              _selectedItems.add(
                ImageProcessingItem(
                  id: '${DateTime.now().microsecondsSinceEpoch}_${file.name}',
                  originalPath: path,
                  fileName: file.name,
                  originalBytes: bytes,
                ),
              );
            }
          }
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('Gagal memilih foto: $e', 'Could not pick the photo: $e'))),
        );
      }
    }
  }

  Future<void> _startCleaning() async {
    if (_selectedItems.isEmpty) return;
    setState(() {
      _isProcessing = true;
      _results.clear();
    });

    try {
      final tempDir = await getTemporaryDirectory();
      final outDir = Directory('${tempDir.path}/exif_cleaned');
      if (!outDir.existsSync()) outDir.createSync(recursive: true);

      final saver = FileSaverService();
      final cleaned = <ExifCleanResult>[];

      for (final item in _selectedItems) {
        final outPath = '${outDir.path}/clean_${item.fileName}';
        final res = await _cleanerService.cleanExif(
          item: item,
          outputPath: outPath,
        );

        if (res.item.status == ImageProcessingStatus.success && res.item.resultPath != null) {
          try {
            final saved = await saver.saveProcessedFile(
              tempSourcePath: res.item.resultPath!,
              originalFileName: res.item.fileName,
              fileType: ProcessedFileType.exifCleanedImage,
              originalBytes: res.item.originalBytes,
            );
            res.item.resultPath = saved.outputPath;
            res.item.resultBytes = saved.resultBytes;
          } catch (_) {}
        }
        cleaned.add(res);
      }

      if (mounted) {
        setState(() {
          _results.addAll(cleaned);
          _isProcessing = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.tr('${cleaned.length} foto berhasil dibersihkan dari metadata EXIF.', 'EXIF metadata removed from ${cleaned.length} photo(s).')),
            backgroundColor: AppColors.deepMauve,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('Gagal membersihkan EXIF: $e', 'Could not remove EXIF: $e'))),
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
        title: context.tr(AppStrings.exifCleanerTitle, 'Remove Photo Info'),
        showBackButton: true,
        actions: [
          if (_selectedItems.isNotEmpty && !_isProcessing)
            IconButton(
              icon: Icon(Icons.delete_sweep_outlined, color: textColor),
              onPressed: () => setState(() {
                _selectedItems.clear();
                _results.clear();
              }),
            ),
        ],
      ),
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.all(AppDimensions.spaceL),
        children: [
          RoundedCard(
            onTap: _isProcessing ? null : _pickImages,
            backgroundColor: AppColors.accentLavender(context).withValues(alpha: 0.45),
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
                  child: Icon(
                    Icons.privacy_tip_outlined,
                    size: AppDimensions.iconL,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: AppDimensions.spaceM),
                Text(
                  context.tr('Pilih Foto untuk Dibersihkan', 'Choose Photos to Clean'),
                  style: context.text.title.copyWith(fontSize: 16.0, color: textColor),
                ),
                const SizedBox(height: AppDimensions.spaceXS),
                Text(
                  context.tr('Hapus koordinat GPS, tipe HP, dan waktu pengambilan foto sebelum dibagikan.', 'Remove GPS location, phone model, and capture time before sharing.'),
                  style: context.text.bodySmall.copyWith(color: subColor),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppDimensions.spaceM),
                const UploadHint(),
              ],
            ),
          ),
          const SizedBox(height: AppDimensions.spaceL),
          if (_isProcessing) ...[
            const Center(
              child: Padding(
                padding: EdgeInsets.all(AppDimensions.spaceL),
                child: CircularProgressIndicator(),
              ),
            ),
          ] else if (_results.isNotEmpty) ...[
            Text(
              context.tr('Hasil Pembersihan (${_results.length})', 'Cleaned (${_results.length})'),
              style: context.text.headline.copyWith(fontSize: 17.0, color: textColor),
            ),
            const SizedBox(height: AppDimensions.spaceS),
            ..._results.map((res) {
              final notice = res.hadExifData
                  ? '${context.tr('Dihapus', 'Removed')}: ${res.removedTags.join(', ')}'
                  : context.tr('Tidak ditemukan metadata sensitif; berkas tetap disalin bersih.', 'No sensitive metadata found; a clean copy was still saved.');
              return Padding(
                padding: const EdgeInsets.only(bottom: AppDimensions.spaceM),
                child: ResultSummaryCard(
                  fileName: res.item.fileName,
                  originalBytes: res.item.originalBytes,
                  resultBytes: res.item.resultBytes ?? res.item.originalBytes,
                  qualityNotice: notice,
                  onOpen: () {
                    if (res.item.resultPath != null) {
                      FileSharingService.openFile(res.item.resultPath!);
                    }
                  },
                  onShare: () {
                    if (res.item.resultPath != null) {
                      FileSharingService.shareFile(
                        res.item.resultPath!,
                        text: context.tr('Foto bersih tanpa EXIF dari Nih Kompress', 'EXIF-free photo from Nih Kompress'),
                      );
                    }
                  },
                ),
              );
            }),
          ] else if (_selectedItems.isNotEmpty) ...[
            Text(
              context.tr('Foto Terpilih (${_selectedItems.length})', 'Selected Photos (${_selectedItems.length})'),
              style: context.text.headline.copyWith(fontSize: 17.0, color: textColor),
            ),
            const SizedBox(height: AppDimensions.spaceS),
            ...List.generate(_selectedItems.length, (i) {
              final item = _selectedItems[i];
              return Padding(
                padding: const EdgeInsets.only(bottom: AppDimensions.spaceS),
                child: RoundedCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppDimensions.spaceM,
                    vertical: AppDimensions.spaceS,
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.image_outlined, color: AppColors.mediumPurple),
                      const SizedBox(width: AppDimensions.spaceM),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.fileName,
                              style: context.text.title.copyWith(fontSize: 13.5, color: textColor),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              FileSizeFormatter.formatBytes(item.originalBytes),
                              style: context.text.bodySmall.copyWith(color: subColor),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18.0),
                        color: AppColors.textHint(context),
                        onPressed: () => setState(() => _selectedItems.removeAt(i)),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
          const SizedBox(height: 80.0),
        ],
      ),
      bottomSheet: _selectedItems.isNotEmpty && !_isProcessing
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
                    onPressed: _startCleaning,
                    icon: const Icon(Icons.cleaning_services_rounded),
                    label: Text(context.tr('Bersihkan EXIF (${_selectedItems.length})', 'Remove EXIF (${_selectedItems.length})')),
                  ),
                ),
              ),
            )
          : null,
    );
  }
}
