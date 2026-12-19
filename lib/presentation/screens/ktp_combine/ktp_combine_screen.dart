import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/utils/file_size_formatter.dart';
import '../../../data/models/processed_file_item.dart';
import '../../../services/image/ktp_combine_service.dart';
import '../../../services/storage/file_saver_service.dart';
import '../../../services/storage/file_sharing_service.dart';
import '../../shared_widgets/custom_app_bar.dart';
import '../../shared_widgets/rounded_card.dart';

/// Menggabungkan foto KTP depan & belakang jadi satu halaman.
class KtpCombineScreen extends StatefulWidget {
  const KtpCombineScreen({super.key});

  @override
  State<KtpCombineScreen> createState() => _KtpCombineScreenState();
}

class _KtpCombineScreenState extends State<KtpCombineScreen> {
  String? _front;
  String? _back;
  bool _asPdf = false;
  bool _busy = false;
  ProcessedFileItem? _result;

  Future<void> _pick(bool front) async {
    final files = await FilePicker.pickFiles(type: FileType.image);
    final path = files.isEmpty ? null : files.first.path;
    if (path == null || !mounted) return;
    setState(() {
      if (front) {
        _front = path;
      } else {
        _back = path;
      }
      _result = null;
    });
  }

  Future<void> _combine() async {
    final front = _front, back = _back;
    if (front == null || back == null) return;
    setState(() => _busy = true);
    try {
      final bytes = _asPdf
          ? await KtpCombineService.combineToPdf(front, back)
          : await KtpCombineService.combineToJpg(front, back);
      final tmp = await getTemporaryDirectory();
      final ext = _asPdf ? 'pdf' : 'jpg';
      final tmpFile = File('${tmp.path}/ktp_${DateTime.now().millisecondsSinceEpoch}.$ext');
      await tmpFile.writeAsBytes(bytes);
      final saved = await FileSaverService().saveProcessedFile(
        tempSourcePath: tmpFile.path,
        originalFileName: 'KTP.$ext',
        fileType: ProcessedFileType.ktpCombined,
        originalBytes: File(front).lengthSync() + File(back).lengthSync(),
      );
      if (mounted) setState(() => _result = saved);
    } on FormatException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('Gagal menggabungkan foto. Coba foto lain.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Widget _slot(String label, String? path, bool front) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(16.0),
        onTap: _busy ? null : () => _pick(front),
        child: AspectRatio(
          aspectRatio: KtpCombineService.cardRatio,
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.surface(context),
              borderRadius: BorderRadius.circular(16.0),
              border: Border.all(color: AppColors.border(context)),
            ),
            clipBehavior: Clip.antiAlias,
            child: path == null
                ? Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add_photo_alternate_outlined, color: AppColors.textPrimary(context)),
                      const SizedBox(height: AppDimensions.spaceXS),
                      Text(label, style: context.text.bodySmall),
                    ],
                  )
                : Image.file(File(path), fit: BoxFit.cover, cacheWidth: 600),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ready = _front != null && _back != null && !_busy;
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: const CustomAppBar(title: 'KTP Depan-Belakang'),
      body: ListView(
        padding: const EdgeInsets.all(AppDimensions.spaceL),
        children: [
          Text(
            'Pilih foto sisi depan dan belakang. Keduanya disusun atas-bawah di satu halaman A4, '
            'tanpa ada bagian kartu yang terpotong.',
            style: context.text.bodySmall,
          ),
          const SizedBox(height: AppDimensions.spaceL),
          Row(
            children: [
              _slot('Sisi depan', _front, true),
              const SizedBox(width: AppDimensions.spaceM),
              _slot('Sisi belakang', _back, false),
            ],
          ),
          const SizedBox(height: AppDimensions.spaceL),
          Text('Simpan sebagai', style: context.text.title.copyWith(fontSize: 14.0)),
          const SizedBox(height: AppDimensions.spaceS),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Gambar JPG')),
              ButtonSegment(value: true, label: Text('PDF')),
            ],
            selected: {_asPdf},
            onSelectionChanged: (v) => setState(() {
              _asPdf = v.first;
              _result = null;
            }),
          ),
          const SizedBox(height: AppDimensions.spaceL),
          FilledButton.icon(
            onPressed: ready ? _combine : null,
            icon: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.layers_outlined),
            label: Text(_busy ? 'Menggabungkan…' : 'Gabungkan'),
          ),
          if (_result != null) ...[
            const SizedBox(height: AppDimensions.spaceL),
            RoundedCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Tersimpan', style: context.text.title.copyWith(fontSize: 14.0)),
                  const SizedBox(height: AppDimensions.spaceXS),
                  Text(
                    '${_result!.outputPath.split(RegExp(r'[\\/]')).last} · '
                    '${FileSizeFormatter.formatBytes(_result!.resultBytes)}',
                    style: context.text.bodySmall,
                  ),
                  const SizedBox(height: AppDimensions.spaceM),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => FileSharingService.openFile(_result!.outputPath),
                        icon: const Icon(Icons.open_in_new_rounded),
                        label: const Text('Buka'),
                      ),
                      const SizedBox(width: AppDimensions.spaceS),
                      FilledButton.icon(
                        onPressed: () => FileSharingService.shareFile(_result!.outputPath),
                        icon: const Icon(Icons.share_outlined),
                        label: const Text('Bagikan'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
