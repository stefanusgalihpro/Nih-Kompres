import 'dart:io';
import 'dart:isolate';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/theme/text_styles.dart';
import '../../../data/models/processed_file_item.dart';
import '../../../services/image/document_edge_detector.dart';
import '../../../services/image/native_image_downscaler.dart';
import 'corner_adjust_screen.dart';
import '../../../services/pdf/pdf_converter_service.dart';
import '../../../services/pdf/pdf_models.dart';
import '../../../services/storage/file_saver_service.dart';
import '../../../services/storage/file_sharing_service.dart';
import '../../shared_widgets/custom_app_bar.dart';
import '../../shared_widgets/preset_selector_chip.dart';
import '../../shared_widgets/result_summary_card.dart';
import '../../shared_widgets/rounded_card.dart';

enum ScanFilterMode {
  bwDocument('Dokumen B&W'),
  grayscale('Abu-abu'),
  enhanced('Cerah & Tajam'),
  original('Asli');

  final String label;
  const ScanFilterMode(this.label);
}

class DocumentScanScreen extends StatefulWidget {
  const DocumentScanScreen({super.key});

  @override
  State<DocumentScanScreen> createState() => _DocumentScanScreenState();
}

class _DocumentScanScreenState extends State<DocumentScanScreen> {
  final ImagePicker _picker = ImagePicker();
  final PdfConverterService _pdfConverter = PdfConverterService();
  final List<String> _scannedPaths = [];

  /// Sudut kertas per halaman (hasil deteksi otomatis atau geseran pengguna).
  final Map<String, DocumentCorners> _corners = {};
  ScanFilterMode _filterMode = ScanFilterMode.bwDocument;
  bool _isProcessing = false;
  File? _generatedPdf;
  int _totalOriginalBytes = 0;

  Future<void> _captureFromCamera() async {
    try {
      final XFile? photo = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 95,
      );
      if (photo != null && mounted) {
        setState(() {
          _scannedPaths.add(photo.path);
          _generatedPdf = null;
        });
        _detectEdges([photo.path]);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal membuka kamera: $e')),
        );
      }
    }
  }

  Future<void> _pickFromGallery() async {
    try {
      final List<XFile> photos = await _picker.pickMultiImage(imageQuality: 95);
      if (photos.isNotEmpty && mounted) {
        setState(() {
          _scannedPaths.addAll(photos.map((p) => p.path));
          _generatedPdf = null;
        });
        _detectEdges(photos.map((p) => p.path).toList());
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal memilih foto: $e')),
        );
      }
    }
  }

  /// Tebak tepi kertas di background; pengguna tetap bisa mengoreksinya.
  Future<void> _detectEdges(List<String> paths) async {
    for (final path in paths) {
      try {
        final bytes = await const NativeImageDownscaler().downscaleIfHuge(await File(path).readAsBytes());
        final corners = await Isolate.run(() => DocumentEdgeDetector.detect(bytes));
        if (mounted && _scannedPaths.contains(path) && !_corners.containsKey(path)) {
          setState(() => _corners[path] = corners);
        }
      } catch (_) {
        // Deteksi gagal: halaman dipakai utuh.
      }
    }
  }

  Future<void> _adjustCorners(String path) async {
    final result = await Navigator.of(context).push<DocumentCorners>(
      MaterialPageRoute(
        builder: (_) => CornerAdjustScreen(
          imagePath: path,
          initial: _corners[path] ?? DocumentCorners.full,
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        _corners[path] = result;
        _generatedPdf = null;
      });
    }
  }

  Future<void> _generateScannedPdf() async {
    if (_scannedPaths.isEmpty) return;
    setState(() {
      _isProcessing = true;
      _generatedPdf = null;
    });

    try {
      final tempDir = await getTemporaryDirectory();
      final processedPaths = <String>[];
      int origBytes = 0;

      for (int i = 0; i < _scannedPaths.length; i++) {
        final srcPath = _scannedPaths[i];
        final srcFile = File(srcPath);
        if (!srcFile.existsSync()) continue;
        final bytes = await srcFile.readAsBytes();
        origBytes += bytes.length;

        final corners = _corners[srcPath] ?? DocumentCorners.full;
        if (_filterMode == ScanFilterMode.original && corners.isFull) {
          processedPaths.add(srcPath);
          continue;
        }

        final outImgPath = '${tempDir.path}/scan_page_${i}_${DateTime.now().millisecondsSinceEpoch}.jpg';
        final mode = _filterMode;
        try {
          // Foto kamera raksasa diperkecil native dulu supaya decode Dart hemat RAM.
          final workingBytes = await const NativeImageDownscaler().downscaleIfHuge(bytes);
          await Isolate.run(() {
            final decoded = img.decodeImage(workingBytes);
            if (decoded == null) return;
            var current = img.bakeOrientation(decoded);

            // Potong dan luruskan kertas sesuai sudut yang terdeteksi / diatur.
            if (!corners.isFull) {
              current = DocumentEdgeDetector.straighten(current, corners);
            }

            // Batasi resolusi maksimal untuk menjaga stabilitas memori jika foto dari kamera sangat besar
            if (current.width > 2400 || current.height > 2400) {
              current = img.copyResize(
                current,
                width: current.width > current.height ? 2400 : null,
                height: current.height >= current.width ? 2400 : null,
              );
            }

            switch (mode) {
              case ScanFilterMode.bwDocument:
                current = img.grayscale(current);
                current = img.contrast(current, contrast: 160);
                break;
              case ScanFilterMode.grayscale:
                current = img.grayscale(current);
                break;
              case ScanFilterMode.enhanced:
                current = img.adjustColor(current, contrast: 1.25, brightness: 1.05);
                break;
              case ScanFilterMode.original:
                break;
            }

            File(outImgPath).writeAsBytesSync(img.encodeJpg(current, quality: 88));
          });
        } catch (_) {
          // Fallback jika pemrosesan filter gagal, gunakan file asli
          processedPaths.add(srcPath);
          continue;
        }

        if (File(outImgPath).existsSync()) {
          processedPaths.add(outImgPath);
        }
      }

      final pdfTempPath = '${tempDir.path}/scan_dokumen_${DateTime.now().millisecondsSinceEpoch}.pdf';
      final pdfFile = await _pdfConverter.imagesToPdf(
        imagePaths: processedPaths,
        outputPath: pdfTempPath,
        config: const ImageToPdfConfig(
          pageSize: PdfPageSizeOption.a4,
          orientation: PdfOrientationOption.auto,
          margin: 12.0,
        ),
      );

      final saved = await FileSaverService().saveProcessedFile(
        tempSourcePath: pdfFile.path,
        originalFileName: 'scan_dokumen_${DateTime.now().millisecondsSinceEpoch}.pdf',
        fileType: ProcessedFileType.scannedPdf,
        originalBytes: origBytes,
      );

      if (mounted) {
        setState(() {
          _totalOriginalBytes = origBytes;
          _generatedPdf = File(saved.outputPath);
          _isProcessing = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Dokumen scan berhasil disimpan sebagai PDF!'),
            backgroundColor: AppColors.deepMauve,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal membuat PDF scan: $e')),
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
        title: AppStrings.scanDocumentTitle,
        showBackButton: true,
        actions: [
          if (_scannedPaths.isNotEmpty && !_isProcessing)
            IconButton(
              icon: Icon(Icons.delete_sweep_outlined, color: textColor),
              onPressed: () => setState(() {
                _scannedPaths.clear();
                _generatedPdf = null;
              }),
            ),
        ],
      ),
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.all(AppDimensions.spaceL),
        children: [
          Row(
            children: [
              Expanded(
                child: RoundedCard(
                  onTap: _isProcessing ? null : _captureFromCamera,
                  backgroundColor: AppColors.accentLavender(context).withValues(alpha: 0.5),
                  padding: const EdgeInsets.all(AppDimensions.spaceL),
                  child: Column(
                    children: [
                      Icon(Icons.camera_alt_outlined, size: 32.0, color: textColor),
                      const SizedBox(height: AppDimensions.spaceS),
                      Text(
                        'Buka Kamera',
                        style: AppTextStyles.title.copyWith(fontSize: 14.0, color: textColor),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: AppDimensions.spaceM),
              Expanded(
                child: RoundedCard(
                  onTap: _isProcessing ? null : _pickFromGallery,
                  backgroundColor: AppColors.accentPink(context).withValues(alpha: 0.5),
                  padding: const EdgeInsets.all(AppDimensions.spaceL),
                  child: Column(
                    children: [
                      Icon(Icons.photo_library_outlined, size: 32.0, color: textColor),
                      const SizedBox(height: AppDimensions.spaceS),
                      Text(
                        'Dari Galeri',
                        style: AppTextStyles.title.copyWith(fontSize: 14.0, color: textColor),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDimensions.spaceL),
          Text(
            'Filter Dokumen',
            style: AppTextStyles.title.copyWith(fontSize: 15.0, color: textColor),
          ),
          const SizedBox(height: AppDimensions.spaceS),
          Wrap(
            spacing: AppDimensions.spaceS,
            runSpacing: AppDimensions.spaceS,
            children: ScanFilterMode.values.map((mode) {
              return PresetSelectorChip<ScanFilterMode>(
                value: mode,
                groupValue: _filterMode,
                title: mode.label,
                onSelected: (v) => setState(() => _filterMode = v),
              );
            }).toList(),
          ),
          const SizedBox(height: AppDimensions.spaceL),
          if (_isProcessing)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(AppDimensions.spaceL),
                child: CircularProgressIndicator(),
              ),
            ),
          if (_generatedPdf != null) ...[
            ResultSummaryCard(
              fileName: _generatedPdf!.uri.pathSegments.last,
              originalBytes: _totalOriginalBytes,
              resultBytes: _generatedPdf!.lengthSync(),
              onOpen: () => FileSharingService.openFile(_generatedPdf!.path),
              onShare: () => FileSharingService.shareFile(
                _generatedPdf!.path,
                text: 'Dokumen hasil scan Nih Kompress',
              ),
            ),
            const SizedBox(height: AppDimensions.spaceL),
          ],
          if (_scannedPaths.isNotEmpty) ...[
            Text(
              'Halaman Terpindai (${_scannedPaths.length})',
              style: AppTextStyles.title.copyWith(fontSize: 15.0, color: textColor),
            ),
            const SizedBox(height: AppDimensions.spaceS),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: AppDimensions.spaceS,
                mainAxisSpacing: AppDimensions.spaceS,
                childAspectRatio: 0.78,
              ),
              itemCount: _scannedPaths.length,
              itemBuilder: (context, idx) {
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    GestureDetector(
                      onTap: () => _adjustCorners(_scannedPaths[idx]),
                      child: ClipRRect(
                        borderRadius: AppDimensions.roundedMedium,
                        child: Image.file(
                          File(_scannedPaths[idx]),
                          fit: BoxFit.cover,
                          cacheWidth: 400,
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 4,
                      right: 4,
                      child: Container(
                        padding: const EdgeInsets.all(4.0),
                        decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                        child: Icon(
                          (_corners[_scannedPaths[idx]]?.isFull ?? true) ? Icons.crop_free : Icons.crop,
                          size: 14.0,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    Positioned(
                      top: 4,
                      right: 4,
                      child: GestureDetector(
                        onTap: () => setState(() => _scannedPaths.removeAt(idx)),
                        child: Container(
                          padding: const EdgeInsets.all(4.0),
                          decoration: const BoxDecoration(
                            color: Colors.black54,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.close, size: 14.0, color: Colors.white),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 4,
                      left: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 2.0),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(8.0),
                        ),
                        child: Text(
                          '${idx + 1}',
                          style: const TextStyle(color: Colors.white, fontSize: 11.0),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ] else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppDimensions.spaceXL),
              child: Text(
                'Ambil foto dokumen atau struk. Tepi kertas dideteksi otomatis, ketuk halaman untuk mengaturnya.',
                style: AppTextStyles.bodySmall.copyWith(color: subColor),
                textAlign: TextAlign.center,
              ),
            ),
          const SizedBox(height: 80.0),
        ],
      ),
      bottomSheet: _scannedPaths.isNotEmpty && !_isProcessing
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
                    onPressed: _generateScannedPdf,
                    icon: const Icon(Icons.picture_as_pdf_rounded),
                    label: Text('Simpan PDF (${_scannedPaths.length} Halaman)'),
                  ),
                ),
              ),
            )
          : null,
    );
  }
}
