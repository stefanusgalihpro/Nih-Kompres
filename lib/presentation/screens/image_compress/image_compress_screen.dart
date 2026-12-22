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
import '../../../data/models/compression_preset.dart';
import '../../../data/models/photo_size_preset.dart';
import '../../../data/models/processed_file_item.dart';
import '../../../services/image/image_batch_processor.dart';
import '../../../services/image/image_models.dart';
import '../../../services/storage/file_saver_service.dart';
import '../../../services/storage/file_sharing_service.dart';
import '../../shared_widgets/upload_hint.dart';
import '../../shared_widgets/custom_app_bar.dart';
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
  final TextEditingController _customSizeController =
      TextEditingController(text: '200');

  late PhotoSizePreset _sizePreset = widget.initialSizePreset;
  late int? _maxKbOverride = widget.initialMaxKb;

  /// Batas ukuran file: dari Berkas Portal bila ada, kalau tidak dari ukuran foto.
  int? get _maxKb => _maxKbOverride ?? _sizePreset.maxKb;
  SizeUnit _sizeUnit = SizeUnit.px;
  final TextEditingController _widthController =
      TextEditingController(text: '800');
  final TextEditingController _heightController =
      TextEditingController(text: '600');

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
              final bytes = originalFile.existsSync()
                  ? originalFile.lengthSync()
                  : (file.lengthSync() ?? 0);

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
      double parse(TextEditingController c) =>
          double.tryParse(c.text.trim().replaceAll(',', '.')) ?? 0;
      final w = parse(_widthController), h = parse(_heightController);
      if (w > 0 && h > 0) {
        exactW =
            _sizeUnit == SizeUnit.cm ? PhotoSizePreset.cmToPx(w) : w.round();
        exactH =
            _sizeUnit == SizeUnit.cm ? PhotoSizePreset.cmToPx(h) : h.round();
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

  /// Satu pilihan "Untuk apa?" menggantikan deretan preset.
  _Purpose get _purpose => switch (_sizePreset) {
        PhotoSizePreset.pasFoto2x3 ||
        PhotoSizePreset.pasFoto3x4 ||
        PhotoSizePreset.pasFoto4x6 =>
          _Purpose.passport,
        PhotoSizePreset.scanKtp => _Purpose.document,
        _ => _Purpose.save,
      };

  void _setPurpose(_Purpose p) => setState(() {
        _maxKbOverride = null;
        _sizePreset = switch (p) {
          _Purpose.passport => PhotoSizePreset.pasFoto3x4,
          _Purpose.document => PhotoSizePreset.scanKtp,
          _Purpose.save => PhotoSizePreset.original,
        };
      });

  String _kbLabel(int kb) => kb >= 1024
      ? '${(kb / 1024).toStringAsFixed(kb % 1024 == 0 ? 0 : 1)} MB'
      : '$kb KB';

  Widget _sectionTitle(String text) => Padding(
        padding: EdgeInsets.only(bottom: AppDimensions.spaceS),
        child: Text(text, style: context.text.title.copyWith(fontSize: 15.0)),
      );

  Widget _hint(String text) => Padding(
        padding: EdgeInsets.only(top: AppDimensions.spaceS),
        child: Text(text, style: context.text.bodySmall),
      );

  Widget _buildPurposeSection() {
    final purpose = _purpose;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(context.tr('Keperluan', 'Purpose')),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<_Purpose>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                  value: _Purpose.save, label: Text(context.tr('Umum', 'General'))),
              ButtonSegment(value: _Purpose.passport, label: Text(context.tr('Pas foto', 'ID photo'))),
              ButtonSegment(value: _Purpose.document, label: Text(context.tr('Dokumen', 'Document'))),
            ],
            selected: {purpose},
            onSelectionChanged: (v) => _setPurpose(v.first),
          ),
        ),
        SizedBox(height: AppDimensions.spaceL),
        if (purpose == _Purpose.save) ...[
          _sectionTitle(context.tr('Tingkat kompresi', 'Compression level')),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<CompressionPresetType>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                    value: CompressionPresetType.small, label: Text(context.tr('Kecil', 'Small'))),
                ButtonSegment(
                    value: CompressionPresetType.medium,
                    label: Text(context.tr('Seimbang', 'Balanced'))),
                ButtonSegment(
                    value: CompressionPresetType.large, label: Text(context.tr('Tajam', 'Sharp'))),
              ],
              selected: {
                _selectedPreset == CompressionPresetType.custom
                    ? CompressionPresetType.medium
                    : _selectedPreset
              },
              onSelectionChanged: (v) =>
                  setState(() => _selectedPreset = v.first),
            ),
          ),
          _hint(switch (_selectedPreset) {
            CompressionPresetType.small =>
              context.tr('Sekitar 100 KB per foto. Cocok untuk pesan dan email.', 'About 100 KB per photo. Smallest, for chat and email.'),
            CompressionPresetType.large =>
              context.tr('Sekitar 500 KB per foto. Detail tetap tajam.', 'About 500 KB per photo. Details stay sharp.'),
            CompressionPresetType.custom =>
              context.tr('Menggunakan batas ukuran yang Anda atur di bawah.', 'Uses the size limit you set below.'),
            _ =>
              context.tr('Sekitar 300 KB per foto. Direkomendasikan untuk sebagian besar keperluan.', 'About 300 KB per photo. A safe choice for most uses.'),
          }),
          _buildAdvanced(),
        ] else if (purpose == _Purpose.passport) ...[
          _sectionTitle(context.tr('Ukuran pas foto', 'ID photo size')),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<PhotoSizePreset>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                    value: PhotoSizePreset.pasFoto2x3, label: Text('2×3')),
                ButtonSegment(
                    value: PhotoSizePreset.pasFoto3x4, label: Text('3×4')),
                ButtonSegment(
                    value: PhotoSizePreset.pasFoto4x6, label: Text('4×6')),
              ],
              selected: {_sizePreset},
              onSelectionChanged: (v) => setState(() => _sizePreset = v.first),
            ),
          ),
          _hint(
              context.tr('Dipotong di tengah, maks. ${_kbLabel(_maxKb ?? 200)}. Pastikan wajah ada di tengah foto.', 'Cropped from the center, max ${_kbLabel(_maxKb ?? 200)}. Keep the face centered.')),
        ] else ...[
          _hint(
              context.tr('Untuk KTP, KK, ijazah, atau surat: tulisan tetap terbaca, maks. ${_kbLabel(_maxKb ?? 500)}.', 'For ID cards, family cards, diplomas, or letters: text stays readable, max ${_kbLabel(_maxKb ?? 500)}.')),
        ],
        const SizedBox(height: AppDimensions.spaceL),
      ],
    );
  }

  /// Pengaturan jarang dipakai disembunyikan supaya layar tetap ringkas.
  Widget _buildAdvanced() {
    final customKb = _selectedPreset == CompressionPresetType.custom;
    final customSize = _sizePreset == PhotoSizePreset.custom;
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: AppDimensions.spaceS),
        initiallyExpanded: customKb || customSize,
        title: Text(context.tr('Atur sendiri', 'Custom'),
            style: context.text.title.copyWith(fontSize: 14.0)),
        subtitle: Text(context.tr('Batas ukuran file atau ukuran gambar tertentu', 'A file size limit or exact image size'),
            style: context.text.bodySmall),
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(context.tr('Batas ukuran file', 'File size limit'), style: context.text.body),
            value: customKb,
            onChanged: (on) => setState(() => _selectedPreset = on
                ? CompressionPresetType.custom
                : CompressionPresetType.medium),
          ),
          if (customKb)
            TextField(
              controller: _customSizeController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: context.tr('Maksimal', 'Maximum'),
                suffixText: 'KB',
                isDense: true,
                filled: true,
                fillColor: AppColors.card(context),
                border: OutlineInputBorder(
                    borderRadius: AppDimensions.roundedMedium),
              ),
            ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(context.tr('Ukuran gambar tertentu', 'Exact image size'), style: context.text.body),
            value: customSize,
            onChanged: (on) => setState(() => _sizePreset =
                on ? PhotoSizePreset.custom : PhotoSizePreset.original),
          ),
          if (customSize) ...[
            Row(
              children: [
                Expanded(child: _numberField(_widthController, context.tr('Lebar', 'Width'))),
                const Padding(
                  padding:
                      EdgeInsets.symmetric(horizontal: AppDimensions.spaceS),
                  child: Text('×'),
                ),
                Expanded(child: _numberField(_heightController, context.tr('Tinggi', 'Height'))),
                const SizedBox(width: AppDimensions.spaceS),
                SegmentedButton<SizeUnit>(
                  segments: const [
                    ButtonSegment(value: SizeUnit.px, label: Text('px')),
                    ButtonSegment(value: SizeUnit.cm, label: Text('cm')),
                  ],
                  selected: {_sizeUnit},
                  showSelectedIcon: false,
                  onSelectionChanged: (v) =>
                      setState(() => _sizeUnit = v.first),
                ),
              ],
            ),
            _hint(
                context.tr('Foto dipotong di tengah agar pas. Ukuran cm memakai 300 DPI.', 'Photos are cropped from the center to fit. Sizes in cm use 300 DPI.')),
          ],
        ],
      ),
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
      for (final item
          in results.where((r) => r.status == ImageProcessingStatus.success)) {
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
              context.tr('${_completedItems.length} gambar berhasil dikompres.', 'Done. ${_completedItems.length} image(s) compressed.'),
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
        title: widget.title ?? context.tr(AppStrings.compressImageTitle, 'Compress Photo'),
        showBackButton: true,
        actions: [
          if (_selectedItems.isNotEmpty && !_isProcessing)
            IconButton(
              icon: Icon(Icons.delete_sweep_outlined,
                  color: AppColors.textPrimary(context)),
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
          // Section 1: Pemilih Berkas (File Picker Button)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(AppDimensions.spaceL),
              child: RoundedCard(
                onTap: _isProcessing ? null : _pickImages,
                backgroundColor:
                    AppColors.accentLavender(context).withValues(alpha: 0.4),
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
                      context.tr(AppStrings.selectFiles, 'Choose Files'),
                      style: context.text.title.copyWith(fontSize: 16.0),
                    ),
                    const SizedBox(height: AppDimensions.spaceXS),
                    Text(
                      context.tr('Pilih satu atau beberapa foto (JPG, PNG, WebP).', 'Choose one or more photos (JPG, PNG, WebP)'),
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

          // Section 2: Preset Selector
          SliverToBoxAdapter(
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: AppDimensions.spaceL),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildPurposeSection(),
                ],
              ),
            ),
          ),

          // Section 3: Indikator Progres Batch
          if (_isProcessing)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppDimensions.spaceL),
                child: RoundedCard(
                  backgroundColor: AppColors.surface(context),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            context.tr('Memproses ${_currentProgress?.currentIndex ?? 1} dari ${_currentProgress?.totalCount ?? _selectedItems.length}', 'Processing ${_currentProgress?.currentIndex ?? 1} of ${_currentProgress?.totalCount ?? _selectedItems.length}'),
                            style: context.text.title.copyWith(fontSize: 14.0),
                          ),
                          TextButton(
                            onPressed: _cancelProcessing,
                            child: Text(context.tr('Batal', 'Cancel'),
                                style: TextStyle(color: AppColors.error)),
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
                  context.tr('Hasil Kompresi (${_completedItems.length})', 'Compressed (${_completedItems.length})'),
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
                          final ok = await FileSharingService.openFile(
                              item.resultPath!);
                          if (!ok && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content: Text(context.tr('Tidak dapat membuka berkas', 'Could not open the file'))),
                            );
                          }
                        }
                      },
                      onShare: () async {
                        if (item.resultPath != null) {
                          await FileSharingService.shareFile(
                            item.resultPath!,
                            text: context.tr('Gambar hasil kompresi Nih Kompress', 'Image compressed with Nih Kompress'),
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
                                  style: context.text.title
                                      .copyWith(fontSize: 13.5),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  FileSizeFormatter.formatBytes(
                                      item.originalBytes),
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
                    icon: Icon(Icons.compress_rounded,
                        color: AppColors.card(context)),
                    label: Text(
                      '${context.tr(AppStrings.processNow, 'Process Now')} (${_selectedItems.length})',
                      style: context.text.button
                          .copyWith(color: AppColors.card(context)),
                    ),
                  ),
                ),
              ),
            )
          : null,
    );
  }
}

enum _Purpose { save, passport, document }
