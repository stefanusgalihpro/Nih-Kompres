import '../../../core/l10n/app_lang.dart';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_selfie_segmentation/google_mlkit_selfie_segmentation.dart';
import 'package:path_provider/path_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/theme/text_styles.dart';
import '../../../data/models/photo_size_preset.dart';
import '../../../data/models/processed_file_item.dart';
import '../../../services/image/background_replace_service.dart';
import '../../../services/storage/file_saver_service.dart';
import '../image_compress/image_compress_screen.dart';
import '../../shared_widgets/custom_app_bar.dart';
import '../../shared_widgets/rounded_card.dart';

/// Ganti latar pas foto jadi merah, biru, atau putih.
class PasFotoBackgroundScreen extends StatefulWidget {
  const PasFotoBackgroundScreen({super.key});

  @override
  State<PasFotoBackgroundScreen> createState() => _PasFotoBackgroundScreenState();
}

class _PasFotoBackgroundScreenState extends State<PasFotoBackgroundScreen> {
  // Warna latar pas foto yang umum dipakai.
  List<(String, int)> get _colors => <(String, int)>[
    (context.tr('Merah', 'Red'), 0xDB1514),
    (context.tr('Biru', 'Blue'), 0x1C5DAB),
    (context.tr('Putih', 'White'), 0xFFFFFF),
  ];

  String? _work;
  String _name = '';
  SegmentationMask? _mask;
  int _color = 0xDB1514;
  Uint8List? _result;
  bool _busy = false;
  String? _savedPath;

  void _snack(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _pick() async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['jpg', 'jpeg', 'png', 'webp']);
    final path = files.isEmpty ? null : files.first.path;
    if (path == null || !mounted) return;
    setState(() {
      _busy = true;
      _name = files.first.name;
      _result = null;
      _savedPath = null;
    });
    try {
      final tmp = await getTemporaryDirectory();
      final work = '${tmp.path}/pasfoto_${DateTime.now().millisecondsSinceEpoch}.jpg';
      await BackgroundReplaceService.prepare(path, work);
      _mask = await BackgroundReplaceService().segment(work);
      _work = work;
      await _render();
    } on FormatException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack(context.tr('Gagal memproses foto. Pakai foto setengah badan yang jelas.', 'Could not process the photo. Use a clear half-body photo.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _render() async {
    final work = _work, mask = _mask;
    if (work == null || mask == null) return;
    final bytes = await BackgroundReplaceService.compose(work, mask, _color);
    if (mounted) {
      setState(() {
        _result = bytes;
        _savedPath = null;
      });
    }
  }

  Future<String?> _save() async {
    final bytes = _result;
    if (bytes == null) return null;
    if (_savedPath != null) return _savedPath;
    final tmp = await getTemporaryDirectory();
    final f = File('${tmp.path}/latar_${DateTime.now().millisecondsSinceEpoch}.jpg')..writeAsBytesSync(bytes);
    final saved = await FileSaverService().saveProcessedFile(
      tempSourcePath: f.path,
      originalFileName: '${_name.split('.').first}.jpg',
      fileType: ProcessedFileType.passPhoto,
      originalBytes: 0,
    );
    _savedPath = saved.outputPath;
    return _savedPath;
  }

  @override
  Widget build(BuildContext context) {
    final sub = AppColors.textSub(context);
    final text = AppColors.textPrimary(context);
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: CustomAppBar(title: context.tr('Ganti Latar Pas Foto', 'Change ID Photo Background')),
      body: ListView(
        padding: const EdgeInsets.all(AppDimensions.spaceL),
        children: [
          Text(context.tr('Pilih foto setengah badan, latarnya diganti otomatis. Diproses di HP.', 'Choose a half-body photo; the background is replaced automatically, on your phone.'),
              style: AppTextStyles.body.copyWith(color: sub)),
          const SizedBox(height: AppDimensions.spaceL),
          OutlinedButton.icon(
            onPressed: _busy ? null : _pick,
            icon: const Icon(Icons.portrait_rounded),
            label: Text(_work == null ? context.tr('Pilih foto', 'Choose photo') : context.tr('Ganti foto', 'Change photo')),
          ),
          const SizedBox(height: AppDimensions.spaceL),
          Text(context.tr('Warna latar', 'Background color'), style: AppTextStyles.title.copyWith(fontSize: 14, color: text)),
          const SizedBox(height: AppDimensions.spaceS),
          Row(
            children: [
              for (final (label, rgb) in _colors)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: GestureDetector(
                    onTap: _busy
                        ? null
                        : () async {
                            setState(() => _color = rgb);
                            setState(() => _busy = true);
                            await _render();
                            if (mounted) setState(() => _busy = false);
                          },
                    child: Column(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: Color(0xFF000000 | rgb),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _color == rgb ? text : AppColors.border(context),
                              width: _color == rgb ? 3 : 1,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(label, style: AppTextStyles.bodySmall.copyWith(color: text)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          if (_busy) ...[
            const SizedBox(height: AppDimensions.spaceL),
            const Center(child: CircularProgressIndicator()),
          ],
          if (_result != null && !_busy) ...[
            const SizedBox(height: AppDimensions.spaceL),
            RoundedCard(
              padding: EdgeInsets.zero,
              child: ClipRRect(
                borderRadius: AppDimensions.roundedMedium,
                child: Image.memory(_result!, gaplessPlayback: true),
              ),
            ),
            const SizedBox(height: AppDimensions.spaceS),
            Text(context.tr('Cek tepi rambut. Hasil terbaik dari foto dengan latar polos dan cahaya rata.', 'Check the hair edges. Best results come from a plain background and even lighting.'),
                style: AppTextStyles.bodySmall.copyWith(color: sub)),
            const SizedBox(height: AppDimensions.spaceL),
            FilledButton.icon(
              onPressed: () async {
                final path = await _save();
                if (path == null || !context.mounted) return;
                Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => ImageCompressScreen(
                    initialPaths: [path],
                    initialSizePreset: PhotoSizePreset.pasFoto3x4,
                  ),
                ));
              },
              icon: const Icon(Icons.crop_portrait_rounded),
              label: Text(context.tr('Lanjut atur ukuran pas foto', 'Continue to ID photo size')),
            ),
            const SizedBox(height: AppDimensions.spaceS),
            OutlinedButton.icon(
              onPressed: () async {
                final p = await _save();
                if (p != null) _snack(context.tr('Foto tersimpan di Pictures/NihKompress.', 'Photo saved to Pictures/NihKompress.'));
              },
              icon: const Icon(Icons.save_alt_rounded),
              label: Text(context.tr('Simpan saja', 'Just save')),
            ),
          ],
        ],
      ),
    );
  }
}
