import '../../../core/l10n/app_lang.dart';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/theme/text_styles.dart';
import '../../../data/models/processed_file_item.dart';
import '../../../services/pdf/pdf_organize_service.dart';
import '../../../services/pdf/pdf_to_image_service.dart';
import '../../../services/storage/file_saver_service.dart';
import '../../../services/storage/file_sharing_service.dart';
import '../../shared_widgets/custom_app_bar.dart';

class _Page {
  final int number; // nomor asli, mulai 1
  final String thumb;
  int turns = 0;
  _Page(this.number, this.thumb);
}

/// Atur halaman PDF: putar, hapus, urutkan ulang, beri nomor halaman.
class PdfOrganizeScreen extends StatefulWidget {
  const PdfOrganizeScreen({super.key});

  @override
  State<PdfOrganizeScreen> createState() => _PdfOrganizeScreenState();
}

class _PdfOrganizeScreenState extends State<PdfOrganizeScreen> {
  String? _pdf;
  String _name = '';
  List<_Page> _pages = [];
  bool _numbers = false;
  bool _busy = false;
  ProcessedFileItem? _saved;

  void _snack(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _pick() async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
    final path = files.isEmpty ? null : files.first.path;
    if (path == null || !mounted) return;
    setState(() {
      _busy = true;
      _pdf = path;
      _name = files.first.name;
      _saved = null;
      _pages = [];
    });
    try {
      final tmp = await getTemporaryDirectory();
      final thumbs = await PdfToImageService()
          .render(path, '${tmp.path}/org_${DateTime.now().millisecondsSinceEpoch}', dpi: 40, quality: 70);
      if (mounted) setState(() => _pages = [for (var i = 0; i < thumbs.length; i++) _Page(i + 1, thumbs[i])]);
    } on UnsupportedError catch (e) {
      _snack(e.message ?? context.tr('Fitur ini butuh HP Android.', 'This feature needs an Android phone.'));
    } catch (_) {
      _snack(context.tr('PDF tidak bisa dibuka. Kalau terkunci, buka dulu lewat Kunci PDF.', 'This PDF cannot be opened. If it is locked, unlock it first with PDF Password.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final pdf = _pdf;
    if (pdf == null || _pages.isEmpty) return;
    setState(() => _busy = true);
    try {
      final tmp = await getTemporaryDirectory();
      final out = '${tmp.path}/atur_${DateTime.now().millisecondsSinceEpoch}.pdf';
      await PdfOrganizeService().organize(
        input: pdf,
        output: out,
        order: [for (final p in _pages) p.number],
        rotations: [for (final p in _pages) p.turns * 90],
        pageNumbers: _numbers,
      );
      _saved = await FileSaverService().saveProcessedFile(
        tempSourcePath: out,
        originalFileName: _name,
        fileType: ProcessedFileType.organizedPdf,
        originalBytes: File(pdf).lengthSync(),
      );
      _snack(context.tr('PDF tersimpan.', 'PDF saved.'));
    } catch (_) {
      _snack(context.tr('Gagal menyimpan PDF.', 'Could not save the PDF.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _changed() => _saved = null;

  @override
  Widget build(BuildContext context) {
    final sub = AppColors.textSub(context);
    final text = AppColors.textPrimary(context);
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: CustomAppBar(title: context.tr('Atur Halaman PDF', 'Organize PDF Pages')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: OutlinedButton.icon(
              onPressed: _busy ? null : _pick,
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: Text(_pdf == null ? context.tr('Pilih PDF', 'Choose PDF') : context.tr('Ganti PDF', 'Change PDF')),
            ),
          ),
          if (_pages.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Text(context.tr('${_pages.length} halaman. Tahan & geser untuk ubah urutan.', '${_pages.length} pages. Press and drag to reorder.'),
                  style: AppTextStyles.bodySmall.copyWith(color: sub)),
            ),
          Expanded(
            child: _busy && _pages.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : ReorderableListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                    itemCount: _pages.length,
                    onReorder: (a, b) => setState(() {
                      if (b > a) b--;
                      _pages.insert(b, _pages.removeAt(a));
                      _changed();
                    }),
                    itemBuilder: (_, i) {
                      final p = _pages[i];
                      return Card(
                        key: ValueKey(p.number),
                        color: AppColors.card(context),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 56,
                                height: 72,
                                child: RotatedBox(
                                  quarterTurns: p.turns,
                                  child: Image.file(File(p.thumb), fit: BoxFit.contain),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(context.tr('Halaman ${i + 1}${p.number != i + 1 ? '  (asli ${p.number})' : ''}', 'Page ${i + 1}${p.number != i + 1 ? '  (was ${p.number})' : ''}'),
                                    style: AppTextStyles.body.copyWith(color: text)),
                              ),
                              IconButton(
                                tooltip: context.tr('Putar', 'Rotate'),
                                icon: const Icon(Icons.rotate_right_rounded),
                                onPressed: () => setState(() {
                                  p.turns = (p.turns + 1) % 4;
                                  _changed();
                                }),
                              ),
                              IconButton(
                                tooltip: context.tr('Hapus', 'Delete'),
                                icon: const Icon(Icons.delete_outline_rounded),
                                onPressed: _pages.length <= 1
                                    ? null
                                    : () => setState(() {
                                          _pages.removeAt(i);
                                          _changed();
                                        }),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          if (_pages.isNotEmpty)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.tr('Tambah nomor halaman', 'Add page numbers'), style: AppTextStyles.body.copyWith(color: text)),
                      subtitle: Text(context.tr('Di tengah bawah, contoh "2 / 5"', 'Bottom center, e.g. "2 / 5"'), style: AppTextStyles.bodySmall.copyWith(color: sub)),
                      value: _numbers,
                      onChanged: (v) => setState(() {
                        _numbers = v;
                        _changed();
                      }),
                    ),
                    SizedBox(
                      width: double.infinity,
                      child: _busy
                          ? const Center(child: CircularProgressIndicator())
                          : _saved == null
                              ? FilledButton.icon(
                                  onPressed: _save,
                                  icon: const Icon(Icons.save_alt_rounded),
                                  label: Text(context.tr('Simpan PDF', 'Save PDF')),
                                )
                              : FilledButton.icon(
                                  onPressed: () => FileSharingService.shareFiles([_saved!.outputPath]),
                                  icon: const Icon(Icons.share_rounded),
                                  label: Text(context.tr('Bagikan', 'Share')),
                                ),
                    ),
                    const SizedBox(height: AppDimensions.spaceS),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
