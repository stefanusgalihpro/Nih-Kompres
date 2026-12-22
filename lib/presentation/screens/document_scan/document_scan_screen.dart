import '../../../core/l10n/app_lang.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/theme/text_styles.dart';
import '../../../data/models/processed_file_item.dart';
import '../../../services/image/scan_orientation.dart';
import '../../../services/image/document_edge_detector.dart';
import '../../../services/image/native_image_downscaler.dart';
import 'corner_adjust_screen.dart';
import '../../../services/pdf/pdf_converter_service.dart';
import '../../../services/pdf/pdf_models.dart';
import '../../../services/storage/file_saver_service.dart';
import '../../../services/storage/file_sharing_service.dart';
import '../../shared_widgets/custom_app_bar.dart';
import '../../../services/image/scan_page_processor.dart';
import 'live_scan_screen.dart';
import '../../../services/quality_mode.dart';
import '../../../services/ocr/ocr_service.dart';
import '../../shared_widgets/preset_selector_chip.dart';
import '../../shared_widgets/result_summary_card.dart';
import '../../shared_widgets/rounded_card.dart';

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

  /// Putaran per halaman, kelipatan 90°.
  final Map<String, int> _turns = {};
  ScanFilterMode _filterMode = ScanFilterMode.magic;
  bool _isProcessing = false;

  /// Lapisan teks tak terlihat supaya PDF bisa dicari & disalin.
  bool _searchable = true;
  File? _generatedPdf;
  int _totalOriginalBytes = 0;

  Future<void> _captureFromCamera() async {
    final shots = await Navigator.of(context).push<List<String>>(
      MaterialPageRoute(builder: (_) => const LiveScanScreen()),
    );
    if (shots == null || shots.isEmpty || !mounted) return;
    setState(() {
      _scannedPaths.addAll(shots);
      _generatedPdf = null;
    });
    _detectEdges(shots);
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
          SnackBar(content: Text(context.tr('Gagal memilih foto: $e', 'Could not pick the photo: $e'))),
        );
      }
    }
  }

  /// Tebak tepi kertas di background; pengguna tetap bisa mengoreksinya.
  Future<void> _detectEdges(List<String> paths) async {
    for (final path in paths) {
      try {
        final bytes = await const NativeImageDownscaler().downscaleIfHuge(await File(path).readAsBytes());
        final corners = await DocumentEdgeDetector.detectInBackground(bytes);
        if (mounted && _scannedPaths.contains(path) && !_corners.containsKey(path)) {
          setState(() => _corners[path] = corners);
        }
        // Dokumen mendatar yang difoto tegak: putar otomatis bila tulisannya miring.
        final tmp = await getTemporaryDirectory();
        final turns = await ScanOrientation.guessTurns(bytes, _corners[path] ?? corners, tmp.path);
        if (turns != 0 && mounted && _scannedPaths.contains(path) && !_turns.containsKey(path)) {
          setState(() {
            _turns[path] = turns;
            _generatedPdf = null;
          });
        }
      } catch (_) {
        // Deteksi gagal: halaman dipakai utuh.
      }
    }
  }

  void _move(int from, int to) {
    if (to < 0 || to >= _scannedPaths.length) return;
    setState(() {
      _scannedPaths.insert(to, _scannedPaths.removeAt(from));
      _generatedPdf = null;
    });
  }

  /// Menu per halaman: atur tepi, putar, geser urutan, hapus.
  Future<void> _pageMenu(int idx) async {
    final path = _scannedPaths[idx];
    final last = _scannedPaths.length - 1;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(leading: const Icon(Icons.crop), title: Text(context.tr('Atur tepi kertas', 'Adjust paper edges')), onTap: () => Navigator.pop(ctx, 'crop')),
            ListTile(leading: const Icon(Icons.rotate_right_rounded), title: Text(context.tr('Putar 90°', 'Rotate 90°')), onTap: () => Navigator.pop(ctx, 'rotate')),
            if (idx > 0)
              ListTile(leading: const Icon(Icons.arrow_back_rounded), title: Text(context.tr('Pindah ke depan', 'Move earlier')), onTap: () => Navigator.pop(ctx, 'left')),
            if (idx < last)
              ListTile(leading: const Icon(Icons.arrow_forward_rounded), title: Text(context.tr('Pindah ke belakang', 'Move later')), onTap: () => Navigator.pop(ctx, 'right')),
            ListTile(leading: const Icon(Icons.delete_outline_rounded), title: Text(context.tr('Hapus halaman', 'Delete page')), onTap: () => Navigator.pop(ctx, 'delete')),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'crop':
        await _adjustCorners(path);
      case 'rotate':
        setState(() {
          _turns[path] = ((_turns[path] ?? 0) + 1) % 4;
          _generatedPdf = null;
        });
      case 'left':
        _move(idx, idx - 1);
      case 'right':
        _move(idx, idx + 1);
      case 'delete':
        setState(() {
          _scannedPaths.removeAt(idx);
          _generatedPdf = null;
        });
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
      int failedPages = 0;
      final maxSide = await Quality.scanMaxSide();

      for (int i = 0; i < _scannedPaths.length; i++) {
        final srcPath = _scannedPaths[i];
        final srcFile = File(srcPath);
        if (!srcFile.existsSync()) continue;
        final bytes = await srcFile.readAsBytes();
        origBytes += bytes.length;

        final corners = _corners[srcPath] ?? DocumentCorners.full;
        if (_filterMode == ScanFilterMode.original && corners.isFull && (_turns[srcPath] ?? 0) % 4 == 0) {
          processedPaths.add(srcPath);
          continue;
        }

        final outImgPath = '${tempDir.path}/scan_page_${i}_${DateTime.now().millisecondsSinceEpoch}.jpg';
        final mode = _filterMode;
        try {
          // Foto kamera raksasa diperkecil native dulu supaya decode Dart hemat RAM.
          final workingBytes = await const NativeImageDownscaler().downscaleIfHuge(bytes);
          await ScanPageProcessor.processToFile(
            bytes: workingBytes,
            corners: corners,
            mode: mode,
            outputPath: outImgPath,
            quarterTurns: _turns[srcPath] ?? 0,
            maxSide: maxSide,
          );
        } catch (_) {
          // Halaman ini gagal diproses: pakai foto asli, tapi beri tahu pengguna.
          failedPages++;
          processedPaths.add(srcPath);
          continue;
        }

        if (File(outImgPath).existsSync()) {
          processedPaths.add(outImgPath);
        }
      }

      final pdfTempPath = '${tempDir.path}/scan_dokumen_${DateTime.now().millisecondsSinceEpoch}.pdf';
      Map<String, List<OcrLine>>? ocr;
      if (_searchable) {
        ocr = {};
        final reader = OcrService();
        try {
          for (final page in processedPaths) {
            try {
              ocr[page] = (await reader.read(page)).lines;
            } catch (_) {
              // Halaman tanpa teks terbaca tetap masuk PDF.
            }
          }
        } finally {
          await reader.close();
        }
      }

      final pdfFile = await _pdfConverter.imagesToPdf(
        ocr: ocr,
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
          SnackBar(
            content: Text(failedPages == 0
                ? context.tr('Hasil scan berhasil disimpan sebagai PDF.', 'Scanned document saved as PDF.')
                : context.tr('PDF tersimpan, tapi filter gagal di $failedPages halaman (dipakai foto asli).', 'PDF saved, but the filter failed on $failedPages page(s), so the original photos were used.')),
            backgroundColor: AppColors.deepMauve,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('Gagal membuat PDF scan: $e', 'Could not create the scan PDF: $e'))),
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
        title: context.tr(AppStrings.scanDocumentTitle, 'Scan Document'),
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
                        context.tr('Buka Kamera', 'Open Camera'),
                        style: context.text.title.copyWith(fontSize: 14.0, color: textColor),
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
                        context.tr('Dari Galeri', 'From Gallery'),
                        style: context.text.title.copyWith(fontSize: 14.0, color: textColor),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDimensions.spaceL),
          Text(
            context.tr('Filter Dokumen', 'Document Filter'),
            style: context.text.title.copyWith(fontSize: 15.0, color: textColor),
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
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(context.tr('Teks bisa dicari & disalin', 'Searchable, copyable text'),
                style: context.text.body.copyWith(color: AppColors.textPrimary(context))),
            subtitle: Text(context.tr('Dibaca di HP, tampilan PDF tetap sama', 'Read on your phone; the PDF looks the same'),
                style: context.text.bodySmall.copyWith(color: AppColors.textSub(context))),
            value: _searchable,
            onChanged: (v) => setState(() {
              _searchable = v;
              _generatedPdf = null;
            }),
          ),
          const SizedBox(height: AppDimensions.spaceS),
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
              outputPath: _generatedPdf!.path,
              originalBytes: _totalOriginalBytes,
              resultBytes: _generatedPdf!.lengthSync(),
              onOpen: () => FileSharingService.openFile(_generatedPdf!.path),
              onShare: () => FileSharingService.shareFile(
                _generatedPdf!.path,
                text: context.tr('Dokumen hasil scan Nih Kompress', 'Document scanned with Nih Kompress'),
              ),
            ),
            const SizedBox(height: AppDimensions.spaceL),
          ],
          if (_scannedPaths.isNotEmpty) ...[
            Text(
              context.tr('Halaman Terpindai (${_scannedPaths.length})', 'Scanned Pages (${_scannedPaths.length})'),
              style: context.text.title.copyWith(fontSize: 15.0, color: textColor),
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
                      onTap: () => _pageMenu(idx),
                      child: ClipRRect(
                        borderRadius: AppDimensions.roundedMedium,
                        child: RotatedBox(
                          quarterTurns: _turns[_scannedPaths[idx]] ?? 0,
                          child: Image.file(
                            File(_scannedPaths[idx]),
                            fit: BoxFit.cover,
                            cacheWidth: 400,
                          ),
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
                context.tr('Ambil foto dokumen atau struk. Tepi kertas dideteksi otomatis, ketuk halaman untuk atur tepi, putar, atau ubah urutan.', 'Photograph a document or receipt. Paper edges are detected automatically; tap a page to adjust edges, rotate, or reorder.'),
                style: context.text.bodySmall.copyWith(color: subColor),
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
                    label: Text(context.tr('Simpan PDF (${_scannedPaths.length} Halaman)', 'Save PDF (${_scannedPaths.length} Pages)')),
                  ),
                ),
              ),
            )
          : null,
    );
  }
}
