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
import '../../../data/models/conversion_format.dart';
import '../../../data/models/processed_file_item.dart';
import '../../../services/image/image_batch_processor.dart';
import '../../../services/image/image_models.dart';
import '../../../services/storage/file_saver_service.dart';
import '../../../services/storage/file_sharing_service.dart';
import '../../shared_widgets/upload_hint.dart';
import '../../shared_widgets/custom_app_bar.dart';
import '../../shared_widgets/preset_selector_chip.dart';
import '../../shared_widgets/result_summary_card.dart';
import '../../shared_widgets/rounded_card.dart';

class ImageConvertScreen extends StatefulWidget {
  const ImageConvertScreen({super.key});

  @override
  State<ImageConvertScreen> createState() => _ImageConvertScreenState();
}

class _ImageConvertScreenState extends State<ImageConvertScreen> {
  final ImageBatchProcessor _batchProcessor = ImageBatchProcessor();
  final List<ImageProcessingItem> _selectedItems = [];
  final List<ImageProcessingItem> _completedItems = [];

  ConversionFormat _targetFormat = ConversionFormat.png;
  double _quality = 90.0;
  bool _isProcessing = false;
  BatchProgress? _currentProgress;
  CancellationToken? _cancellationToken;

  Future<void> _pickImages() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
      );

      if (files.isNotEmpty) {
        setState(() {
          _completedItems.clear();
          for (final file in files) {
            final path = file.path;
            if (path != null) {
              final originalFile = File(path);
              final bytes = originalFile.existsSync() ? originalFile.lengthSync() : (file.lengthSync() ?? 0);

              _selectedItems.add(
                ImageProcessingItem(
                  id: DateTime.now().microsecondsSinceEpoch.toString(),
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
          SnackBar(content: Text(context.tr('Gagal memilih gambar: $e', 'Could not pick the image: $e'))),
        );
      }
    }
  }

  Future<void> _startConversion() async {
    if (_selectedItems.isEmpty) return;

    setState(() {
      _isProcessing = true;
      _completedItems.clear();
      _cancellationToken = CancellationToken();
    });

    try {
      final tempDir = await getTemporaryDirectory();
      final outputDir = Directory('${tempDir.path}/converted_images');
      if (!outputDir.existsSync()) {
        outputDir.createSync(recursive: true);
      }

      final options = ImageConversionOptions(
        targetFormat: _targetFormat,
        quality: _quality.round(),
        whiteBackgroundForAlpha: true,
      );

      final results = await _batchProcessor.processConversionBatch(
        items: List.from(_selectedItems),
        outputDirectory: outputDir.path,
        options: options,
        onProgress: (progress) {
          setState(() {
            _currentProgress = progress;
          });
        },
        cancellationToken: _cancellationToken,
      );

      final fileSaver = FileSaverService();
      final savedCompleted = <ImageProcessingItem>[];
      for (final item in results.where((r) => r.status == ImageProcessingStatus.success)) {
        if (item.resultPath != null) {
          try {
            final savedItem = await fileSaver.saveProcessedFile(
              tempSourcePath: item.resultPath!,
              originalFileName: item.fileName,
              fileType: ProcessedFileType.convertedImage,
              originalBytes: item.originalBytes,
            );
            item.resultPath = savedItem.outputPath;
            item.resultBytes = savedItem.resultBytes;
          } catch (_) {}
        }
        savedCompleted.add(item);
      }

      setState(() {
        _completedItems.addAll(savedCompleted);
        _isProcessing = false;
        _currentProgress = null;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tr('${_completedItems.length} gambar berhasil diubah ke ${_targetFormat.label}.', 'Done. ${_completedItems.length} image(s) converted to ${_targetFormat.label}.'),
            ),
            backgroundColor: AppColors.deepMauve,
          ),
        );
      }
    } catch (e) {
      setState(() {
        _isProcessing = false;
        _currentProgress = null;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('Terjadi kesalahan: $e', 'Something went wrong: $e'))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: CustomAppBar(
        title: context.tr(AppStrings.convertImageTitle, 'Convert Photo'),
        showBackButton: true,
        actions: [
          if (_selectedItems.isNotEmpty && !_isProcessing)
            IconButton(
              icon: Icon(Icons.delete_sweep_outlined, color: AppColors.textPrimary(context)),
              tooltip: context.tr('Kosongkan', 'Clear'),
              onPressed: () {
                setState(() {
                  _selectedItems.clear();
                  _completedItems.clear();
                });
              },
            ),
        ],
      ),
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          // 1. Tombol Pilih Gambar
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(AppDimensions.spaceL),
              child: RoundedCard(
                onTap: _isProcessing ? null : _pickImages,
                backgroundColor: AppColors.lilac.withValues(alpha: 0.35),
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
                        Icons.transform_rounded,
                        size: AppDimensions.iconL,
                        color: AppColors.textPrimary(context),
                      ),
                    ),
                    const SizedBox(height: AppDimensions.spaceM),
                    Text(
                      context.tr(AppStrings.selectFiles, 'Choose Files'),
                      style: context.text.title.copyWith(fontSize: 16.0),
                    ),
                    const SizedBox(height: AppDimensions.spaceXS),
                    Text(
                      context.tr('Pilih foto JPG, PNG, atau WebP yang ingin dikonversi.', 'Choose JPG, PNG, or WebP photos to convert'),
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

          // 2. Pilihan Format Tujuan
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppDimensions.spaceL),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('Ubah Menjadi Format:', 'Convert to:'),
                    style: context.text.title.copyWith(fontSize: 15.0),
                  ),
                  const SizedBox(height: AppDimensions.spaceS),
                  Row(
                    children: [
                      Expanded(
                        child: PresetSelectorChip(
                          value: ConversionFormat.png,
                          groupValue: _targetFormat,
                          title: 'PNG',
                          subtitle: context.tr('Lossless & Transparan', 'Lossless & transparent'),
                          onSelected: (val) => setState(() => _targetFormat = val),
                        ),
                      ),
                      const SizedBox(width: AppDimensions.spaceS),
                      Expanded(
                        child: PresetSelectorChip(
                          value: ConversionFormat.jpg,
                          groupValue: _targetFormat,
                          title: 'JPG',
                          subtitle: context.tr('Foto Standar Ringan', 'Standard, lightweight'),
                          onSelected: (val) => setState(() => _targetFormat = val),
                        ),
                      ),
                      const SizedBox(width: AppDimensions.spaceS),
                      Expanded(
                        child: PresetSelectorChip(
                          value: ConversionFormat.webp,
                          groupValue: _targetFormat,
                          title: 'WebP',
                          subtitle: context.tr('Modern & Super Ringan', 'Modern, very light'),
                          onSelected: (val) => setState(() => _targetFormat = val),
                        ),
                      ),
                    ],
                  ),
                  if (_targetFormat != ConversionFormat.png) ...[
                    const SizedBox(height: AppDimensions.spaceM),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(context.tr('Kualitas Output', 'Output Quality'), style: context.text.title.copyWith(fontSize: 14.0)),
                        Text('${_quality.round()}%', style: context.text.badge),
                      ],
                    ),
                    Slider(
                      value: _quality,
                      min: 30.0,
                      max: 100.0,
                      activeColor: AppColors.textPrimary(context),
                      inactiveColor: AppColors.accentLavender(context),
                      onChanged: (val) => setState(() => _quality = val),
                    ),
                  ],
                  const SizedBox(height: AppDimensions.spaceM),
                ],
              ),
            ),
          ),

          // 3. Progres Bar
          if (_isProcessing)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppDimensions.spaceL),
                child: RoundedCard(
                  backgroundColor: AppColors.surface(context),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            context.tr('Mengonversi ${_currentProgress?.currentIndex ?? 1} dari ${_currentProgress?.totalCount ?? _selectedItems.length}', 'Converting ${_currentProgress?.currentIndex ?? 1} of ${_currentProgress?.totalCount ?? _selectedItems.length}'),
                            style: context.text.title.copyWith(fontSize: 14.0),
                          ),
                          TextButton(
                            onPressed: () => _cancellationToken?.cancel(),
                            child: Text(context.tr('Batal', 'Cancel'), style: TextStyle(color: AppColors.error)),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppDimensions.spaceS),
                      LinearProgressIndicator(
                        value: _currentProgress?.percentage,
                        backgroundColor: AppColors.card(context),
                        color: AppColors.textPrimary(context),
                        borderRadius: BorderRadius.circular(4.0),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // 4. Daftar Hasil
          if (_completedItems.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.spaceL,
                  AppDimensions.spaceM,
                  AppDimensions.spaceL,
                  AppDimensions.spaceS,
                ),
                child: Text(
                  context.tr('Hasil Konversi (${_completedItems.length})', 'Converted (${_completedItems.length})'),
                  style: context.text.headline.copyWith(fontSize: 17.0),
                ),
              ),
            ),
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final item = _completedItems[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppDimensions.spaceL,
                      vertical: AppDimensions.spaceS,
                    ),
                    child: ResultSummaryCard(
                      fileName: item.fileName,
                      originalBytes: item.originalBytes,
                      resultBytes: item.resultBytes ?? 0,
                      onOpen: () async {
                        if (item.resultPath != null) {
                          final ok = await FileSharingService.openFile(item.resultPath!);
                          if (!ok && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(context.tr('Tidak dapat membuka berkas', 'Could not open the file'))),
                            );
                          }
                        }
                      },
                      onShare: () async {
                        if (item.resultPath != null) {
                          await FileSharingService.shareFile(
                            item.resultPath!,
                            text: context.tr('Gambar hasil konversi Nih Kompress', 'Image converted with Nih Kompress'),
                          );
                        }
                      },
                    ),
                  );
                },
                childCount: _completedItems.length,
              ),
            ),
          ] else if (_selectedItems.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.spaceL,
                  AppDimensions.spaceM,
                  AppDimensions.spaceL,
                  AppDimensions.spaceS,
                ),
                child: Text(
                  context.tr('Berkas Terpilih (${_selectedItems.length})', 'Selected Files (${_selectedItems.length})'),
                  style: context.text.headline.copyWith(fontSize: 17.0),
                ),
              ),
            ),
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final item = _selectedItems[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppDimensions.spaceL,
                      vertical: AppDimensions.spaceXS,
                    ),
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
                                Text(item.fileName, style: context.text.title.copyWith(fontSize: 13.5)),
                                Text(FileSizeFormatter.formatBytes(item.originalBytes), style: context.text.bodySmall),
                              ],
                            ),
                          ),
                          if (!_isProcessing)
                            IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18.0),
                              color: AppColors.textSub(context),
                              onPressed: () => setState(() => _selectedItems.removeAt(index)),
                            ),
                        ],
                      ),
                    ),
                  );
                },
                childCount: _selectedItems.length,
              ),
            ),
          ],

          const SliverToBoxAdapter(child: SizedBox(height: 100.0)),
        ],
      ),
      bottomSheet: _selectedItems.isNotEmpty && !_isProcessing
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
                    onPressed: _startConversion,
                    icon: Icon(Icons.check_circle_outline_rounded, color: AppColors.card(context)),
                    label: Text(
                      context.tr('Ubah ke ${_targetFormat.label} (${_selectedItems.length})', 'Convert to ${_targetFormat.label} (${_selectedItems.length})'),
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
