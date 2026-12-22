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
import '../../../services/storage/file_saver_service.dart';
import '../../../services/storage/file_sharing_service.dart';
import '../../shared_widgets/upload_hint.dart';
import '../../shared_widgets/custom_app_bar.dart';
import '../../shared_widgets/result_summary_card.dart';
import '../../shared_widgets/next_steps.dart';
import '../../shared_widgets/rounded_card.dart';

class PdfCompressScreen extends StatefulWidget {
  /// PDF yang langsung dimuat, misalnya dari menu "Bagikan" aplikasi lain.
  final String? initialPath;

  /// Pilihan awal, misalnya 'max_800kb' dari layar Berkas Portal.
  final String? initialPreset;
  final String? title;

  const PdfCompressScreen({super.key, this.initialPath, this.initialPreset, this.title});

  @override
  State<PdfCompressScreen> createState() => _PdfCompressScreenState();
}

class _PdfCompressScreenState extends State<PdfCompressScreen> {
  final PdfCompressorService _compressorService = PdfCompressorService();
  String? _selectedFilePath;
  String? _selectedFileName;
  int _selectedFileSize = 0;
  PdfInspectionResult? _inspectionResult;

  late String _selectedPreset = widget.initialPreset ?? 'medium';

  /// Batas ukuran yang sering diminta saat unggah berkas (CPNS, beasiswa, lamaran).
  static const Map<String, int> _sizeLimits = {
    'max_500kb': 500 * 1024,
    'max_800kb': 800 * 1024,
    'max_1mb': 1024 * 1024,
    'max_2mb': 2 * 1024 * 1024,
  };
  bool get _isLimit => _sizeLimits.containsKey(_selectedPreset);

  bool _isProcessing = false;
  PdfCompressionResult? _compressionResult;

  @override
  void initState() {
    super.initState();
    final path = widget.initialPath;
    if (path != null && File(path).existsSync()) {
      _selectedFilePath = path;
      _selectedFileName = path.split(RegExp(r'[\\/]')).last;
      _selectedFileSize = File(path).lengthSync();
      _inspectDocument(path);
    }
  }

  Future<void> _pickPdf() async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );

      if (file != null && file.path != null) {
        final fileObj = File(file.path!);
        final size = fileObj.existsSync() ? fileObj.lengthSync() : (file.lengthSync() ?? 0);

        setState(() {
          _selectedFilePath = file.path!;
          _selectedFileName = file.name;
          _selectedFileSize = size;
          _compressionResult = null;
          _inspectionResult = null;
        });

        // Otomatis jalankan inspeksi dokumen PDF
        _inspectDocument(file.path!);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('Gagal memilih PDF: $e', 'Could not pick the PDF: $e'))),
        );
      }
    }
  }

  Future<void> _inspectDocument(String path) async {
    try {
      final inspection = await _compressorService.inspectPdf(path);
      setState(() {
        _inspectionResult = inspection;
      });
    } catch (_) {
      // Inspeksi opsional: layar tetap bisa kompres tanpa info struktur
    }
  }

  Future<void> _startCompression() async {
    if (_selectedFilePath == null) return;

    setState(() {
      _isProcessing = true;
      _compressionResult = null;
    });

    try {
      final tempDir = await getTemporaryDirectory();
      final targetFileName = 'nihkompress_${_selectedPreset}_$_selectedFileName';
      final outputPath = '${tempDir.path}/$targetFileName';

      final result = await _compressorService.compressPdf(
        inputPath: _selectedFilePath!,
        outputPath: outputPath,
        preset: _sizeLimits.containsKey(_selectedPreset) ? 'medium' : _selectedPreset,
        targetBytes: _sizeLimits[_selectedPreset] ?? 0,
      );

      // Simpan ke Scoped Storage
      String finalOutputPath = result.outputPath;
      try {
        final savedItem = await FileSaverService().saveProcessedFile(
          tempSourcePath: result.outputPath,
          originalFileName: _selectedFileName ?? 'dokumen.pdf',
          fileType: ProcessedFileType.compressedPdf,
          originalBytes: result.originalBytes,
        );
        finalOutputPath = savedItem.outputPath;
      } catch (_) {}

      final finalResult = PdfCompressionResult(
        originalPath: result.originalPath,
        outputPath: finalOutputPath,
        originalBytes: result.originalBytes,
        resultBytes: result.resultBytes,
        reductionPercentage: result.reductionPercentage,
        pageCount: result.pageCount,
        hasSearchableText: result.hasSearchableText,
        alreadyOptimal: result.alreadyOptimal,
        message: result.message,
        targetMet: result.targetMet,
      );

      setState(() {
        _compressionResult = finalResult;
        _isProcessing = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.targetMet == false
                  ? context.tr('Batas ukuran belum tercapai, lihat keterangan.', 'The size limit was not reached. See the details.')
                  : result.alreadyOptimal
                      ? context.tr('Dokumen sudah optimal.', 'The document is already optimized.')
                      : context.tr('PDF berhasil dikompres.', 'PDF compressed.'),
            ),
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
          SnackBar(content: Text(context.tr('Gagal mengompres PDF: $e', 'Could not compress the PDF: $e'))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: CustomAppBar(
        title: widget.title ?? context.tr(AppStrings.compressPdfTitle, 'Compress PDF'),
        showBackButton: true,
      ),
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.all(AppDimensions.spaceL),
        children: [
          // 1. Pemilih Berkas PDF
          RoundedCard(
            onTap: _isProcessing ? null : _pickPdf,
            backgroundColor: AppColors.accentPink(context).withValues(alpha: 0.4),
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
                    Icons.picture_as_pdf_outlined,
                    size: AppDimensions.iconL,
                    color: AppColors.textPrimary(context),
                  ),
                ),
                const SizedBox(height: AppDimensions.spaceM),
                Text(
                  _selectedFileName ?? context.tr(AppStrings.compressPdfAction, 'Choose PDF'),
                  style: context.text.title.copyWith(fontSize: 16.0),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: AppDimensions.spaceXS),
                Text(
                  _selectedFileName != null
                      ? FileSizeFormatter.formatBytes(_selectedFileSize)
                      : context.tr('Pilih PDF yang ingin diperkecil ukurannya.', 'Choose the PDF you want to make smaller'),
                  style: context.text.bodySmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppDimensions.spaceM),
                const UploadHint(),
              ],
            ),
          ),
          const SizedBox(height: AppDimensions.spaceL),

          // 2. Info Hasil Inspeksi Dokumen (Jika Ada)
          if (_inspectionResult != null) ...[
            RoundedCard(
              backgroundColor: AppColors.surface(context),
              child: Row(
                children: [
                  Icon(
                    Icons.verified_outlined,
                    color: AppColors.textPrimary(context),
                    size: AppDimensions.iconM,
                  ),
                  const SizedBox(width: AppDimensions.spaceM),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr('${_inspectionResult!.pageCount} halaman • ${_inspectionResult!.embeddedImageCount} gambar', '${_inspectionResult!.pageCount} pages • ${_inspectionResult!.embeddedImageCount} images'),
                          style: context.text.title.copyWith(fontSize: 13.5),
                        ),
                        const SizedBox(height: 2.0),
                        Text(
                          _inspectionResult!.hasSearchableText
                              ? context.tr('Dokumen berisi teks, teks tetap utuh', 'Text document, text stays intact')
                              : context.tr('Dokumen hasil scan (gambar)', 'Scanned document (images)'),
                          style: context.text.bodySmall.copyWith(fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppDimensions.spaceL),
          ],

          // 3. Satu pilihan: kualitas umum, atau batas ukuran untuk unggah.
          Text(context.tr('Keperluan', 'Purpose'), style: context.text.title.copyWith(fontSize: 15.0)),
          SizedBox(height: AppDimensions.spaceS),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: false, label: Text(context.tr('Umum', 'General'))),
                ButtonSegment(value: true, label: Text(context.tr('Batas ukuran', 'Size limit'))),
              ],
              selected: {_isLimit},
              onSelectionChanged: (v) => setState(() => _selectedPreset = v.first ? 'max_1mb' : 'medium'),
            ),
          ),
          const SizedBox(height: AppDimensions.spaceL),
          Text(_isLimit ? context.tr('Batas ukuran file', 'File size limit') : context.tr('Tingkat kompresi', 'Compression level'),
              style: context.text.title.copyWith(fontSize: 15.0)),
          SizedBox(height: AppDimensions.spaceS),
          SizedBox(
            width: double.infinity,
            child: _isLimit
                ? SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(value: 'max_500kb', label: Text('500 KB')),
                      ButtonSegment(value: 'max_800kb', label: Text('800 KB')),
                      ButtonSegment(value: 'max_1mb', label: Text('1 MB')),
                      ButtonSegment(value: 'max_2mb', label: Text('2 MB')),
                    ],
                    selected: {_selectedPreset},
                    onSelectionChanged: (v) => setState(() => _selectedPreset = v.first),
                  )
                : SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(value: 'small', label: Text(context.tr('Kecil', 'Small'))),
                      ButtonSegment(value: 'medium', label: Text(context.tr('Seimbang', 'Balanced'))),
                      ButtonSegment(value: 'large', label: Text(context.tr('Tajam', 'Sharp'))),
                    ],
                    selected: {_selectedPreset},
                    onSelectionChanged: (v) => setState(() => _selectedPreset = v.first),
                  ),
          ),
          const SizedBox(height: AppDimensions.spaceS),
          Text(
            _isLimit
                ? context.tr('Kualitas terbaik yang masih muat di bawah batas dipilih otomatis.', 'The best quality that fits under the limit is picked automatically.')
                : switch (_selectedPreset) {
                    'small' => context.tr('Ukuran terkecil; kualitas gambar di dalam PDF menurun.', 'Smallest. Images in the PDF become rougher.'),
                    'large' => context.tr('Kualitas gambar terjaga; ukuran berkurang lebih sedikit.', 'Slightly smaller, images stay sharp.'),
                    _ => context.tr('Direkomendasikan: ukuran jauh lebih kecil, tetap mudah dibaca.', 'Safe choice: much smaller, still easy to read.'),
                  },
            style: context.text.bodySmall,
          ),
          const SizedBox(height: AppDimensions.spaceL),

          // 4. Loading Indicator
          if (_isProcessing) ...[
            Center(
              child: Padding(
                padding: EdgeInsets.all(AppDimensions.spaceL),
                child: Column(
                  children: [
                    CircularProgressIndicator(color: AppColors.textPrimary(context)),
                    SizedBox(height: AppDimensions.spaceM),
                    Text(
                      context.tr('Mengompres PDF…', 'Compressing PDF…'),
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          ],

          // 5. Kartu Hasil Kompresi
          if (_compressionResult != null) ...[
            Text(
              context.tr('Hasil Kompresi PDF', 'PDF Compression Result'),
              style: context.text.headline.copyWith(fontSize: 17.0),
            ),
            const SizedBox(height: AppDimensions.spaceS),
            ResultSummaryCard(
              fileName: _selectedFileName ?? 'dokumen.pdf',
              outputPath: _compressionResult!.outputPath,
              exceptNext: NextStep.compressPdf,
              originalBytes: _compressionResult!.originalBytes,
              resultBytes: _compressionResult!.resultBytes,
              qualityNotice: _compressionResult!.alreadyOptimal && _compressionResult!.targetMet == null
                  ? context.tr(AppStrings.alreadyOptimal, 'The document is already optimized. No further compression was applied, to keep text sharp.')
                  : _compressionResult!.message,
              onOpen: () async {
                final ok = await FileSharingService.openFile(_compressionResult!.outputPath);
                if (!ok && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(context.tr('Tidak dapat membuka berkas PDF', 'Could not open the PDF'))),
                  );
                }
              },
              onShare: () async {
                await FileSharingService.shareFile(
                  _compressionResult!.outputPath,
                  text: context.tr('Dokumen PDF dikompresi dengan Nih Kompress', 'PDF compressed with Nih Kompress'),
                );
              },
            ),
          ],

          const SizedBox(height: 80.0),
        ],
      ),
      bottomSheet: _selectedFilePath != null && !_isProcessing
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
                    icon: Icon(Icons.picture_as_pdf_rounded, color: AppColors.card(context)),
                    label: Text(
                      context.tr(AppStrings.processNow, 'Process Now'),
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
