import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/utils/file_size_formatter.dart';
import '../../../data/models/compression_preset.dart';
import '../../../data/models/photo_size_preset.dart';
import '../../../data/models/processed_file_item.dart';
import '../../../services/image/image_batch_processor.dart';
import '../../../services/image/image_models.dart';
import '../../../services/storage/file_saver_service.dart';
import '../../../services/storage/file_sharing_service.dart';
import '../../shared_widgets/custom_app_bar.dart';
import '../../shared_widgets/preset_selector_chip.dart';
import '../../shared_widgets/result_summary_card.dart';
import '../compare/before_after_screen.dart';
import '../../shared_widgets/rounded_card.dart';

class ImageCompressScreen extends StatefulWidget {
  /// Foto yang langsung dimuat, misalnya dari menu "Bagikan" aplikasi lain.
  final List<String> initialPaths;

  /// Pengaturan awal, misalnya dari layar Berkas Portal.
  final PhotoSizePreset initialSizePreset;
  final int? initialMaxKb;
  final String? title;

  const ImageCompressScreen({
    super.key,
    this.initialPaths = const [],
    this.initialSizePreset = PhotoSizePreset.original,
    this.initialMaxKb,
    this.title,
  });

  @override
  State<ImageCompressScreen> createState() => _ImageCompressScreenState();
}

class _ImageCompressScreenState extends State<ImageCompressScreen> {
  final ImageBatchProcessor _batchProcessor = ImageBatchProcessor();
  final List<ImageProcessingItem> _selectedItems = [];
  final List<ImageProcessingItem> _completedItems = [];

  CompressionPresetType _selectedPreset = CompressionPresetType.medium;
  final TextEditingController _customSizeController = TextEditingController(text: '200');

  late PhotoSizePreset _sizePreset = widget.initialSizePreset;
  late int? _maxKbOverride = widget.initialMaxKb;

  /// Batas ukuran file: dari Berkas Portal bila ada, kalau tidak dari ukuran foto.
  int? get _maxKb => _maxKbOverride ?? _sizePreset.maxKb;
  SizeUnit _sizeUnit = SizeUnit.px;
  final TextEditingController _widthController = TextEditingController(text: '800');
  final TextEditingController _heightController = TextEditingController(text: '600');

  bool _isProcessing = false;
  BatchProgress? _currentProgress;
  CancellationToken? _cancellationToken;

  @override
  void initState() {
    super.initState();
    _addPaths(widget.initialPaths);
  }

  void _addPaths(List<String> paths) {
    var seq = 0;
    for (final path in paths) {
      final file = File(path);
      if (!file.existsSync()) continue;
      _selectedItems.add(
        ImageProcessingItem(
          id: '${DateTime.now().microsecondsSinceEpoch}_${seq++}',
          originalPath: path,
          fileName: path.split(RegExp(r'[\\/]')).last,
          originalBytes: file.lengthSync(),
        ),
      );
    }
  }

  @override
  void dispose() {
    _customSizeController.dispose();
    _widthController.dispose();
    _heightController.dispose();
    super.dispose();
  }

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
          SnackBar(content: Text('Gagal memilih gambar: $e')),
        );
      }
    }
  }

  void _removeSelectedItem(int index) {
    setState(() {
      _selectedItems.removeAt(index);
    });
  }

  /// Menggabungkan pilihan "Ukuran Foto" dan "Target Ukuran" jadi satu opsi.
  ImageCompressionOptions _buildOptions(int? customTarget) {
    int? exactW, exactH, maxSide;
    final exact = _sizePreset.exactSize;
    if (exact != null) {
      exactW = exact.width;
      exactH = exact.height;
    } else if (_sizePreset == PhotoSizePreset.custom) {
      double parse(TextEditingController c) => double.tryParse(c.text.trim().replaceAll(',', '.')) ?? 0;
      final w = parse(_widthController), h = parse(_heightController);
      if (w > 0 && h > 0) {
        exactW = _sizeUnit == SizeUnit.cm ? PhotoSizePreset.cmToPx(w) : w.round();
        exactH = _sizeUnit == SizeUnit.cm ? PhotoSizePreset.cmToPx(h) : h.round();
      }
    } else {
      maxSide = _sizePreset.maxSidePx;
    }
    return ImageCompressionOptions(
      preset: _selectedPreset,
      customTargetBytes: customTarget,
      maxDimension: maxSide,
      exactWidth: exactW,
      exactHeight: exactH,
      overrideTargetBytes: _maxKb == null ? null : _maxKb! * 1024,
    );
  }

  Widget _buildSizeSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Ukuran Foto', style: context.text.title.copyWith(fontSize: 15.0)),
        const SizedBox(height: 2.0),
        Text('Untuk pas foto dan berkas pendaftaran', style: context.text.bodySmall),
        const SizedBox(height: AppDimensions.spaceS),
        Wrap(
          spacing: AppDimensions.spaceS,
          runSpacing: AppDimensions.spaceS,
          children: [
            for (final preset in PhotoSizePreset.values)
              PresetSelectorChip(
                value: preset,
                groupValue: _sizePreset,
                title: preset.label,
                subtitle: preset == _sizePreset ? preset.description : null,
                onSelected: (val) => setState(() {
                _sizePreset = val;
                _maxKbOverride = null;
              }),
              ),
          ],
        ),
        if (_sizePreset == PhotoSizePreset.custom) ...[
          const SizedBox(height: AppDimensions.spaceM),
          Row(
            children: [
              Expanded(child: _numberField(_widthController, 'Lebar')),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: AppDimensions.spaceS),
                child: Text('×'),
              ),
              Expanded(child: _numberField(_heightController, 'Tinggi')),
              const SizedBox(width: AppDimensions.spaceS),
              SegmentedButton<SizeUnit>(
                segments: const [
                  ButtonSegment(value: SizeUnit.px, label: Text('px')),
                  ButtonSegment(value: SizeUnit.cm, label: Text('cm')),
                ],
                selected: {_sizeUnit},
                showSelectedIcon: false,
                onSelectionChanged: (v) => setState(() => _sizeUnit = v.first),
              ),
            ],
          ),
          const SizedBox(height: AppDimensions.spaceXS),
          Text(
            'Foto dipotong di bagian tengah agar pas. Ukuran cm memakai 300 DPI.',
            style: context.text.bodySmall,
          ),
        ],
        if (_sizePreset.exactSize != null) ...[
          const SizedBox(height: AppDimensions.spaceXS),
          Text(
            'Foto dipotong di bagian tengah. Pastikan wajah berada di tengah foto.',
            style: context.text.bodySmall,
          ),
        ],
        const SizedBox(height: AppDimensions.spaceL),
      ],
    );
  }

  Widget _numberField(TextEditingController controller, String label) {
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        filled: true,
        fillColor: AppColors.card(context),
        border: OutlineInputBorder(borderRadius: AppDimensions.roundedMedium),
      ),
    );
  }

  Future<void> _startCompression() async {
    if (_selectedItems.isEmpty) return;

    setState(() {
      _isProcessing = true;
      _completedItems.clear();
      _cancellationToken = CancellationToken();
    });

    try {
      final tempDir = await getTemporaryDirectory();
      final outputDir = Directory('${tempDir.path}/compressed_images');
      if (!outputDir.existsSync()) {
        outputDir.createSync(recursive: true);
      }

      int? customTarget;
      if (_selectedPreset == CompressionPresetType.custom) {
        final kb = int.tryParse(_customSizeController.text.trim()) ?? 200;
        customTarget = kb * 1024;
      }

      final options = _buildOptions(customTarget);

      final results = await _batchProcessor.processCompressionBatch(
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
              fileType: ProcessedFileType.compressedImage,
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
              'Kompresi selesai! ${_completedItems.length} gambar berhasil diproses.',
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
          SnackBar(content: Text('Terjadi kesalahan: $e')),
        );
      }
    }
  }

  void _cancelProcessing() {
    _cancellationToken?.cancel();
    setState(() {
      _isProcessing = false;
      _currentProgress = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: CustomAppBar(
        title: widget.title ?? AppStrings.compressImageTitle,
        showBackButton: true,
        actions: [
          if (_selectedItems.isNotEmpty && !_isProcessing)
            IconButton(
              icon: Icon(Icons.delete_sweep_outlined, color: AppColors.textPrimary(context)),
              tooltip: 'Kosongkan',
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
          // Section 1: Pemilih Berkas (File Picker Button)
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
                        Icons.add_photo_alternate_outlined,
                        size: AppDimensions.iconL,
                        color: AppColors.textPrimary(context),
                      ),
                    ),
                    const SizedBox(height: AppDimensions.spaceM),
                    Text(
                      AppStrings.selectFiles,
                      style: context.text.title.copyWith(fontSize: 16.0),
                    ),
                    const SizedBox(height: AppDimensions.spaceXS),
                    Text(
                      'Pilih satu atau banyak foto (JPG, PNG, WebP)',
                      style: context.text.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Section 2: Preset Selector
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppDimensions.spaceL),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSizeSection(),
                  if (_maxKb != null) ...[
                    Text(
                      'Batas ukuran file otomatis: maks. ${_maxKb! >= 1024 ? '${(_maxKb! / 1024).toStringAsFixed(_maxKb! % 1024 == 0 ? 0 : 1)} MB' : '$_maxKb KB'}',
                      style: context.text.bodySmall,
                    ),
                    const SizedBox(height: AppDimensions.spaceM),
                  ] else ...[
                    Text(
                      'Pilih Target Ukuran',
                      style: context.text.title.copyWith(fontSize: 15.0),
                    ),
                    const SizedBox(height: AppDimensions.spaceS),
                    Wrap(
                      spacing: AppDimensions.spaceS,
                      runSpacing: AppDimensions.spaceS,
                      children: [
                        PresetSelectorChip(
                          value: CompressionPresetType.small,
                          groupValue: _selectedPreset,
                          title: AppStrings.presetSmall,
                          onSelected: (val) => setState(() => _selectedPreset = val),
                        ),
                        PresetSelectorChip(
                          value: CompressionPresetType.medium,
                          groupValue: _selectedPreset,
                          title: AppStrings.presetMedium,
                          onSelected: (val) => setState(() => _selectedPreset = val),
                        ),
                        PresetSelectorChip(
                          value: CompressionPresetType.large,
                          groupValue: _selectedPreset,
                          title: AppStrings.presetLarge,
                          onSelected: (val) => setState(() => _selectedPreset = val),
                        ),
                        PresetSelectorChip(
                          value: CompressionPresetType.custom,
                          groupValue: _selectedPreset,
                          title: AppStrings.presetCustom,
                          onSelected: (val) => setState(() => _selectedPreset = val),
                        ),
                      ],
                    ),
                    if (_selectedPreset == CompressionPresetType.custom) ...[
                      const SizedBox(height: AppDimensions.spaceM),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _customSizeController,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: 'Target Ukuran (KB)',
                                suffixText: 'KB',
                                filled: true,
                                fillColor: AppColors.card(context),
                                border: OutlineInputBorder(
                                  borderRadius: AppDimensions.roundedMedium,
                                  borderSide: const BorderSide(color: AppColors.divider),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                  const SizedBox(height: AppDimensions.spaceM),
                ],
              ),
            ),
          ),

          // Section 3: Indikator Progres Batch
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
                            'Memproses ${_currentProgress?.currentIndex ?? 1} dari ${_currentProgress?.totalCount ?? _selectedItems.length}',
                            style: context.text.title.copyWith(fontSize: 14.0),
                          ),
                          TextButton(
                            onPressed: _cancelProcessing,
                            child: const Text('Batal', style: TextStyle(color: AppColors.error)),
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
                      const SizedBox(height: AppDimensions.spaceXS),
                      Text(
                        _currentProgress?.currentFileName ?? '',
                        style: context.text.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // Section 4: Daftar Berkas Hasil / Terpilih
          if (_completedItems.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.spaceL,
                  AppDimensions.spaceL,
                  AppDimensions.spaceL,
                  AppDimensions.spaceS,
                ),
                child: Text(
                  'Hasil Kompresi (${_completedItems.length})',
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
                      qualityNotice: item.qualityNotice,
                      onCompare: item.resultPath == null
                          ? null
                          : () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => BeforeAfterScreen(
                                    originalPath: item.originalPath,
                                    resultPath: item.resultPath!,
                                  ),
                                ),
                              ),
                      onOpen: () async {
                        if (item.resultPath != null) {
                          final ok = await FileSharingService.openFile(item.resultPath!);
                          if (!ok && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Tidak dapat membuka berkas')),
                            );
                          }
                        }
                      },
                      onShare: () async {
                        if (item.resultPath != null) {
                          await FileSharingService.shareFile(
                            item.resultPath!,
                            text: 'Gambar hasil kompresi Nih Kompress',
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
                  'Berkas Terpilih (${_selectedItems.length})',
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
                          const Icon(
                            Icons.image_outlined,
                            color: AppColors.mediumPurple,
                            size: AppDimensions.iconM,
                          ),
                          const SizedBox(width: AppDimensions.spaceM),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.fileName,
                                  style: context.text.title.copyWith(fontSize: 13.5),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  FileSizeFormatter.formatBytes(item.originalBytes),
                                  style: context.text.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          if (!_isProcessing)
                            IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18.0),
                              color: AppColors.textSub(context),
                              onPressed: () => _removeSelectedItem(index),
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
                    onPressed: _startCompression,
                    icon: Icon(Icons.compress_rounded, color: AppColors.card(context)),
                    label: Text(
                      '${AppStrings.processNow} (${_selectedItems.length})',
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
