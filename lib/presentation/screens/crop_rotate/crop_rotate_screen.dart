import '../../../core/l10n/app_lang.dart';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/theme/text_styles.dart';
import '../../../data/models/processed_file_item.dart';
import '../../../services/image/image_header.dart';
import '../../../services/image/native_image_downscaler.dart';
import '../../../services/storage/file_saver_service.dart';
import '../../../services/storage/file_sharing_service.dart';
import '../../shared_widgets/upload_hint.dart';
import '../../shared_widgets/custom_app_bar.dart';
import '../../shared_widgets/result_summary_card.dart';
import '../../shared_widgets/next_steps.dart';
import '../../shared_widgets/rounded_card.dart';

enum CropAspectPreset {
  free('Bebas', null),
  square('1:1', 1.0),
  landscape43('4:3', 4 / 3),
  portrait34('3:4', 3 / 4),
  pasfoto46('4:6', 4 / 6);

  final String label;
  final double? ratio;
  const CropAspectPreset(this.label, this.ratio);
}

class CropRotateScreen extends StatefulWidget {
  final String? initialImagePath;
  final bool returnPathOnly;

  const CropRotateScreen({
    super.key,
    this.initialImagePath,
    this.returnPathOnly = false,
  });

  @override
  State<CropRotateScreen> createState() => _CropRotateScreenState();
}

class _CropRotateScreenState extends State<CropRotateScreen> {
  String? _imagePath;
  String _fileName = 'foto.jpg';
  int _originalBytes = 0;
  Uint8List? _previewBytes;
  int _imgWidth = 1;
  int _imgHeight = 1;

  // Normalized crop rect (0.0 .. 1.0)
  Rect _cropRect = const Rect.fromLTWH(0.05, 0.05, 0.9, 0.9);
  CropAspectPreset _aspectPreset = CropAspectPreset.free;
  int _rotationQuarterTurns = 0; // 0, 1, 2, 3
  bool _flipHorizontal = false;

  bool _isProcessing = false;
  File? _savedFile;

  @override
  void initState() {
    super.initState();
    if (widget.initialImagePath != null) {
      _loadImage(widget.initialImagePath!);
    }
  }

  Future<void> _pickImage() async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
      );
      if (file != null && file.path != null) {
        await _loadImage(file.path!, fileName: file.name);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('Gagal memilih foto: $e', 'Could not pick the photo: $e'))),
        );
      }
    }
  }

  Future<void> _loadImage(String path, {String? fileName}) async {
    final f = File(path);
    if (!f.existsSync()) return;
    final bytes = await f.readAsBytes();
    // Cukup baca ukuran dari header: tidak perlu memuat seluruh piksel ke RAM.
    final size = ImageHeader.orientedSize(bytes);
    final decoded = size == null ? null : (size.width, size.height);

    if (decoded != null && mounted) {
      setState(() {
        _imagePath = path;
        _fileName = fileName ?? path.split(RegExp(r'[\\/]')).last;
        _originalBytes = bytes.length;
        _previewBytes = bytes;
        _imgWidth = decoded.$1;
        _imgHeight = decoded.$2;
        _rotationQuarterTurns = 0;
        _flipHorizontal = false;
        _cropRect = const Rect.fromLTWH(0.05, 0.05, 0.9, 0.9);
        _aspectPreset = CropAspectPreset.free;
        _savedFile = null;
      });
    }
  }

  void _applyAspectPreset(CropAspectPreset preset) {
    setState(() {
      _aspectPreset = preset;
      if (preset.ratio == null) {
        _cropRect = const Rect.fromLTWH(0.05, 0.05, 0.9, 0.9);
        return;
      }

      final effectiveW = (_rotationQuarterTurns % 2 == 0) ? _imgWidth : _imgHeight;
      final effectiveH = (_rotationQuarterTurns % 2 == 0) ? _imgHeight : _imgWidth;
      final imgAspect = effectiveW / max(1, effectiveH);
      final targetNormRatio = preset.ratio! / imgAspect;

      double w = 0.85;
      double h = w / targetNormRatio;
      if (h > 0.85) {
        h = 0.85;
        w = h * targetNormRatio;
      }
      _cropRect = Rect.fromLTWH((1 - w) / 2, (1 - h) / 2, w, h);
    });
  }

  Future<void> _saveCroppedImage() async {
    if (_previewBytes == null) return;
    setState(() => _isProcessing = true);

    try {
      final tempDir = await getTemporaryDirectory();
      final outPath = '${tempDir.path}/crop_${DateTime.now().millisecondsSinceEpoch}.jpg';

      // Foto raksasa diperkecil native dulu (maks. 4096 px) agar tidak crash.
      final bytes = await const NativeImageDownscaler().downscaleIfHuge(_previewBytes!);
      final turns = _rotationQuarterTurns;
      final flip = _flipHorizontal;
      final rect = _cropRect;

      await cropInBackground(bytes, turns, flip, rect, outPath);

      if (widget.returnPathOnly && mounted) {
        Navigator.of(context).pop(outPath);
        return;
      }

      final saved = await FileSaverService().saveProcessedFile(
        tempSourcePath: outPath,
        originalFileName: _fileName,
        fileType: ProcessedFileType.croppedImage,
        originalBytes: _originalBytes,
      );

      if (mounted) {
        setState(() {
          _savedFile = File(saved.outputPath);
          _isProcessing = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.tr('Foto berhasil dipotong dan disimpan.', 'Photo cropped and saved.')),
            backgroundColor: AppColors.deepMauve,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('Gagal memproses foto: $e', 'Could not process the photo: $e'))),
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
        title: context.tr(AppStrings.cropRotateTitle, 'Crop & Rotate'),
        showBackButton: true,
        actions: [
          if (_imagePath != null && !_isProcessing)
            IconButton(
              icon: Icon(Icons.photo_library_outlined, color: textColor),
              tooltip: context.tr('Ganti Foto', 'Change Photo'),
              onPressed: _pickImage,
            ),
        ],
      ),
      body: _imagePath == null
          ? SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(AppDimensions.spaceL),
                child: RoundedCard(
                  onTap: _pickImage,
                  backgroundColor: AppColors.accentLavender(context).withValues(alpha: 0.45),
                  padding: const EdgeInsets.all(AppDimensions.spaceXL),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 60.0,
                        height: 60.0,
                        decoration: BoxDecoration(
                          color: AppColors.card(context),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.crop_rotate_rounded, size: 30.0, color: textColor),
                      ),
                      const SizedBox(height: AppDimensions.spaceM),
                      Text(
                        context.tr('Pilih Foto untuk Dipotong', 'Choose a Photo to Crop'),
                        style: context.text.title.copyWith(color: textColor),
                      ),
                      const SizedBox(height: AppDimensions.spaceXS),
                      Text(
                        context.tr('Atur rasio (1:1, 4:3, 4:6 Pasfoto) atau putar orientasi foto.', 'Set the ratio (1:1, 4:3, 4:6 ID photo) or rotate the photo.'),
                        style: context.text.bodySmall.copyWith(color: subColor),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppDimensions.spaceM),
                      const UploadHint(),
                    ],
                  ),
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(AppDimensions.spaceL),
              children: [
                // Preview + Interactive Crop Box
                Container(
                  height: 320.0,
                  decoration: BoxDecoration(
                    color: AppColors.isDark(context)
                        ? AppColors.darkSurface
                        : AppColors.textPrimary(context).withValues(alpha: 0.06),
                    borderRadius: AppDimensions.roundedLarge,
                    border: Border.all(color: AppColors.border(context)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          Transform(
                            alignment: Alignment.center,
                            transform: Matrix4.identity()
                              ..rotateZ(_rotationQuarterTurns * pi / 2)
                              ..scaleByDouble(_flipHorizontal ? -1.0 : 1.0, 1.0, 1.0, 1.0),
                            child: Image.memory(
                              _previewBytes!,
                              fit: BoxFit.contain,
                            ),
                          ),
                          // Crop overlay
                          Positioned(
                            left: _cropRect.left * constraints.maxWidth,
                            top: _cropRect.top * constraints.maxHeight,
                            width: _cropRect.width * constraints.maxWidth,
                            height: _cropRect.height * constraints.maxHeight,
                            child: GestureDetector(
                              onPanUpdate: (details) {
                                setState(() {
                                  final dx = details.delta.dx / constraints.maxWidth;
                                  final dy = details.delta.dy / constraints.maxHeight;
                                  final newLeft = (_cropRect.left + dx)
                                      .clamp(0.0, 1.0 - _cropRect.width);
                                  final newTop = (_cropRect.top + dy)
                                      .clamp(0.0, 1.0 - _cropRect.height);
                                  _cropRect = Rect.fromLTWH(
                                    newLeft,
                                    newTop,
                                    _cropRect.width,
                                    _cropRect.height,
                                  );
                                });
                              },
                              child: Container(
                                decoration: BoxDecoration(
                                  border: Border.all(color: AppColors.card(context), width: 2.0),
                                  color: AppColors.accentLavender(context).withValues(alpha: 0.12),
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: AppDimensions.spaceM),

                // Rotate & Flip controls
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _ActionIconBtn(
                      icon: Icons.rotate_left_rounded,
                      label: context.tr('Putar Kiri', 'Rotate Left'),
                      onTap: () => setState(() {
                        _rotationQuarterTurns = (_rotationQuarterTurns + 3) % 4;
                      }),
                    ),
                    _ActionIconBtn(
                      icon: Icons.rotate_right_rounded,
                      label: context.tr('Putar Kanan', 'Rotate Right'),
                      onTap: () => setState(() {
                        _rotationQuarterTurns = (_rotationQuarterTurns + 1) % 4;
                      }),
                    ),
                    _ActionIconBtn(
                      icon: Icons.flip_rounded,
                      label: context.tr('Balik', 'Flip'),
                      onTap: () => setState(() {
                        _flipHorizontal = !_flipHorizontal;
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: AppDimensions.spaceM),

                // Aspect Ratio Presets
                Text(
                  context.tr('Rasio Potong', 'Crop Ratio'),
                  style: context.text.title.copyWith(fontSize: 14.5, color: textColor),
                ),
                const SizedBox(height: AppDimensions.spaceS),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: CropAspectPreset.values.map((preset) {
                      final selected = _aspectPreset == preset;
                      return Padding(
                        padding: const EdgeInsets.only(right: AppDimensions.spaceS),
                        child: ChoiceChip(
                          label: Text(preset == CropAspectPreset.free ? context.tr('Bebas', 'Free') : preset.label),
                          selected: selected,
                          onSelected: (_) => _applyAspectPreset(preset),
                          selectedColor: AppColors.accentLavender(context),
                          labelStyle: TextStyle(
                            color: textColor,
                            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: AppDimensions.spaceL),

                if (_savedFile != null)
                  ResultSummaryCard(
                    fileName: _savedFile!.uri.pathSegments.last,
                    outputPath: _savedFile!.path,
                          exceptNext: NextStep.cropImage,
                    originalBytes: _originalBytes,
                    resultBytes: _savedFile!.lengthSync(),
                    onOpen: () => FileSharingService.openFile(_savedFile!.path),
                    onShare: () => FileSharingService.shareFile(
                      _savedFile!.path,
                      text: context.tr('Foto hasil potong Nih Kompress', 'Photo cropped with Nih Kompress'),
                    ),
                  ),

                const SizedBox(height: 80.0),
              ],
            ),
      bottomSheet: _imagePath != null && !_isProcessing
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
                    onPressed: _saveCroppedImage,
                    icon: const Icon(Icons.check_rounded),
                    label: Text(widget.returnPathOnly ? context.tr('Gunakan Foto Ini', 'Use This Photo') : context.tr('Simpan Hasil Potong', 'Save Cropped Photo')),
                  ),
                ),
              ),
            )
          : null,
    );
  }
}

class _ActionIconBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ActionIconBtn({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.textPrimary(context);
    return InkWell(
      onTap: onTap,
      borderRadius: AppDimensions.roundedMedium,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 10.0),
        decoration: BoxDecoration(
          color: AppColors.card(context),
          borderRadius: AppDimensions.roundedMedium,
          border: Border.all(color: AppColors.border(context)),
        ),
        child: Column(
          children: [
            Icon(icon, color: textColor, size: 22.0),
            const SizedBox(height: 4.0),
            Text(label, style: context.text.bodySmall.copyWith(color: textColor, fontSize: 11.5)),
          ],
        ),
      ),
    );
  }
}

/// Berjalan di isolate (publik untuk diuji). Fungsi tingkat atas supaya closure tidak membawa
/// State layar (yang tidak bisa dikirim ke isolate).
Future<void> cropInBackground(Uint8List bytes, int turns, bool flip, Rect rect, String outPath) {
  return Isolate.run(() {
        final decoded = img.decodeImage(bytes);
        if (decoded == null) throw Exception('Gagal membaca gambar.');
        var current = img.bakeOrientation(decoded);

        if (turns != 0) {
          current = img.copyRotate(current, angle: turns * 90);
        }
        if (flip) {
          current = img.flipHorizontal(current);
        }

        final x = (rect.left * current.width).round().clamp(0, current.width - 1);
        final y = (rect.top * current.height).round().clamp(0, current.height - 1);
        final maxW = current.width - x;
        final maxH = current.height - y;
        final w = (rect.width * current.width).round().clamp(1, maxW > 0 ? maxW : 1);
        final h = (rect.height * current.height).round().clamp(1, maxH > 0 ? maxH : 1);

        final cropped = img.copyCrop(current, x: x, y: y, width: w, height: h);
        final outBytes = img.encodeJpg(cropped, quality: 92);
        File(outPath).writeAsBytesSync(outBytes);
  });
}
