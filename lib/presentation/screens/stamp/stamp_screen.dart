import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/theme/text_styles.dart';
import '../../../data/models/processed_file_item.dart';
import '../../../services/image/document_stamp_service.dart';
import '../../../services/pdf/pdf_converter_service.dart';
import '../../../services/pdf/pdf_to_image_service.dart';
import '../../../services/storage/file_saver_service.dart';
import '../../../services/storage/file_sharing_service.dart';
import '../../shared_widgets/custom_app_bar.dart';
import '../../shared_widgets/rounded_card.dart';

/// Tandai KTP / dokumen: tulisan pengaman supaya salinan tidak disalahgunakan.
class StampScreen extends StatefulWidget {
  const StampScreen({super.key});

  @override
  State<StampScreen> createState() => _StampScreenState();
}

class _StampScreenState extends State<StampScreen> {
  static const _templates = [
    'Pendaftaran CPNS',
    'Lamaran kerja',
    'Buka rekening bank',
    'Sewa kos / kontrakan',
    'Verifikasi akun',
  ];

  final _custom = TextEditingController();
  String _purpose = _templates.first;
  bool _withDate = true;
  List<String> _inputs = [];
  bool _isPdf = false;
  String _name = '';
  bool _busy = false;
  String? _preview;
  List<String> _outputs = [];
  ProcessedFileItem? _saved;

  String get _label {
    final what = _custom.text.trim().isNotEmpty ? _custom.text.trim() : _purpose;
    final now = DateTime.now();
    final date = '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}';
    return 'Hanya untuk $what${_withDate ? ' - $date' : ''}';
  }

  void _snack(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  Future<void> _pick({required bool pdf}) async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: pdf ? ['pdf'] : ['jpg', 'jpeg', 'png', 'webp'],
    );
    var paths = [for (final f in files) if (f.path != null) f.path!];
    if (pdf && paths.length > 1) paths = [paths.first];
    if (paths.isEmpty || !mounted) return;
    setState(() {
      _inputs = paths;
      _isPdf = pdf;
      _name = files.first.name;
      _preview = null;
      _outputs = [];
      _saved = null;
    });
    _apply();
  }

  Future<void> _apply() async {
    if (_inputs.isEmpty) return;
    setState(() {
      _busy = true;
      _saved = null;
    });
    try {
      final tmp = await getTemporaryDirectory();
      final dir = Directory('${tmp.path}/stamp_${DateTime.now().millisecondsSinceEpoch}')..createSync();
      final pages = _isPdf ? await PdfToImageService().render(_inputs.first, dir.path, dpi: 170, quality: 90) : _inputs;
      final label = _label;
      final out = <String>[];
      for (var i = 0; i < pages.length; i++) {
        final o = '${dir.path}/tanda_${i + 1}.jpg';
        await DocumentStamp.stampFile(pages[i], o, label);
        out.add(o);
      }
      if (mounted) {
        setState(() {
          _outputs = out;
          _preview = out.isEmpty ? null : out.first;
        });
      }
    } on UnsupportedError catch (e) {
      _snack(e.message ?? 'Fitur ini butuh HP Android.');
    } catch (_) {
      _snack('Gagal memproses berkas.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      final saver = FileSaverService();
      if (_isPdf) {
        final tmp = await getTemporaryDirectory();
        final pdf = await PdfConverterService().imagesToPdf(
          imagePaths: _outputs,
          outputPath: '${tmp.path}/ditandai_${DateTime.now().millisecondsSinceEpoch}.pdf',
        );
        _saved = await saver.saveProcessedFile(
          tempSourcePath: pdf.path,
          originalFileName: _name,
          fileType: ProcessedFileType.markedPdf,
          originalBytes: File(_inputs.first).lengthSync(),
        );
      } else {
        for (var i = 0; i < _outputs.length; i++) {
          _saved = await saver.saveProcessedFile(
            tempSourcePath: _outputs[i],
            originalFileName: '${_inputs[i].split(RegExp(r'[\\/]')).last.split('.').first}.jpg',
            fileType: ProcessedFileType.markedImage,
            originalBytes: File(_inputs[i]).lengthSync(),
          );
        }
      }
      if (mounted) setState(() {});
      _snack('Tersimpan. Kirim yang ini, bukan foto aslinya.');
    } catch (_) {
      _snack('Gagal menyimpan.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = AppColors.textPrimary(context);
    final sub = AppColors.textSub(context);
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: const CustomAppBar(title: 'Tandai KTP & Dokumen'),
      body: ListView(
        padding: const EdgeInsets.all(AppDimensions.spaceL),
        children: [
          Text(
            'Kasih tulisan pengaman di atas foto KTP, KK, atau slip gaji sebelum dikirim. '
            'Kalau bocor, salinannya nggak bisa dipakai buat pinjol atau keperluan lain.',
            style: AppTextStyles.body.copyWith(color: sub),
          ),
          const SizedBox(height: AppDimensions.spaceL),
          Text('Untuk apa?', style: AppTextStyles.title.copyWith(fontSize: 14, color: text)),
          const SizedBox(height: AppDimensions.spaceS),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final t in _templates)
                ChoiceChip(
                  label: Text(t),
                  selected: _custom.text.trim().isEmpty && _purpose == t,
                  onSelected: (_) {
                    _custom.clear();
                    setState(() => _purpose = t);
                    _apply();
                  },
                ),
            ],
          ),
          const SizedBox(height: AppDimensions.spaceS),
          TextField(
            controller: _custom,
            decoration: const InputDecoration(
              labelText: 'Atau tulis sendiri',
              hintText: 'contoh: Daftar ulang kampus',
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _apply(),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Tambahkan tanggal hari ini', style: AppTextStyles.body.copyWith(color: text)),
            value: _withDate,
            onChanged: (v) {
              setState(() => _withDate = v);
              _apply();
            },
          ),
          RoundedCard(
            child: Text('"$_label"', style: AppTextStyles.bodySmall.copyWith(color: sub)),
          ),
          const SizedBox(height: AppDimensions.spaceL),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => _pick(pdf: false),
                  icon: const Icon(Icons.image_outlined),
                  label: const Text('Pilih foto'),
                ),
              ),
              const SizedBox(width: AppDimensions.spaceS),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => _pick(pdf: true),
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  label: const Text('Pilih PDF'),
                ),
              ),
            ],
          ),
          if (_inputs.isNotEmpty && _custom.text.trim().isNotEmpty) ...[
            const SizedBox(height: AppDimensions.spaceS),
            TextButton(onPressed: _busy ? null : _apply, child: const Text('Terapkan tulisan')),
          ],
          if (_busy) ...[
            const SizedBox(height: AppDimensions.spaceL),
            const Center(child: CircularProgressIndicator()),
          ],
          if (_preview != null && !_busy) ...[
            const SizedBox(height: AppDimensions.spaceL),
            RoundedCard(
              padding: EdgeInsets.zero,
              child: ClipRRect(
                borderRadius: AppDimensions.roundedMedium,
                child: Image.file(File(_preview!), key: ValueKey(_preview)),
              ),
            ),
            const SizedBox(height: AppDimensions.spaceL),
            if (_saved == null)
              FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.save_alt_rounded),
                label: Text(_isPdf ? 'Simpan PDF' : 'Simpan ${_outputs.length} foto'),
              )
            else
              FilledButton.icon(
                onPressed: () => FileSharingService.shareFiles(_isPdf ? [_saved!.outputPath] : _outputs),
                icon: const Icon(Icons.share_rounded),
                label: const Text('Bagikan'),
              ),
          ],
        ],
      ),
    );
  }
}
