import '../../../core/l10n/app_lang.dart';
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
      _snack(e.message ?? context.tr('Fitur ini butuh HP Android.', 'This feature needs an Android phone.'));
    } catch (_) {
      _snack(context.tr('Gagal memproses berkas.', 'Could not process the file.'));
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
      _snack(context.tr('Tersimpan. Kirim yang ini, bukan foto aslinya.', 'Saved. Send this copy, not the original photo.'));
    } catch (_) {
      _snack(context.tr('Gagal menyimpan.', 'Could not save.'));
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
      appBar: CustomAppBar(title: context.tr('Tandai KTP', 'Mark ID Card')),
      body: ListView(
        padding: const EdgeInsets.all(AppDimensions.spaceL),
        children: [
          Text(
            context.tr('Tambahkan tulisan pengaman pada foto KTP, KK, atau slip gaji sebelum dikirim. Jika tersebar, salinan tersebut tidak dapat disalahgunakan untuk pinjaman online atau keperluan lain.', 'Add a safety mark over a photo of your ID card, family card, or payslip before sending it. If it leaks, the copy cannot be reused for loans or anything else.'),
            style: AppTextStyles.body.copyWith(color: sub),
          ),
          const SizedBox(height: AppDimensions.spaceL),
          Text(context.tr('Keperluan', 'Purpose'), style: AppTextStyles.title.copyWith(fontSize: 14, color: text)),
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
            decoration: InputDecoration(
              labelText: context.tr('Atau tulis sendiri', 'Or write your own'),
              hintText: context.tr('contoh: Daftar ulang kampus', 'e.g. Campus re-registration'),
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _apply(),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(context.tr('Tambahkan tanggal hari ini', 'Add today\'s date'), style: AppTextStyles.body.copyWith(color: text)),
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
                  label: Text(context.tr('Pilih foto', 'Choose photo')),
                ),
              ),
              const SizedBox(width: AppDimensions.spaceS),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => _pick(pdf: true),
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  label: Text(context.tr('Pilih PDF', 'Choose PDF')),
                ),
              ),
            ],
          ),
          if (_inputs.isNotEmpty && _custom.text.trim().isNotEmpty) ...[
            const SizedBox(height: AppDimensions.spaceS),
            TextButton(onPressed: _busy ? null : _apply, child: Text(context.tr('Terapkan tulisan', 'Apply mark'))),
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
                label: Text(_isPdf ? context.tr('Simpan PDF', 'Save PDF') : context.tr('Simpan ${_outputs.length} foto', 'Save ${_outputs.length} photo(s)')),
              )
            else
              FilledButton.icon(
                onPressed: () => FileSharingService.shareFiles(_isPdf ? [_saved!.outputPath] : _outputs),
                icon: const Icon(Icons.share_rounded),
                label: Text(context.tr('Bagikan', 'Share')),
              ),
          ],
        ],
      ),
    );
  }
}
