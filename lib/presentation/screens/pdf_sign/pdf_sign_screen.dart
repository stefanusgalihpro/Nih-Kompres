import '../../../core/l10n/app_lang.dart';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/theme/text_styles.dart';
import '../../../data/models/processed_file_item.dart';
import '../../../services/pdf/pdf_sign_service.dart';
import '../../../services/pdf/pdf_to_image_service.dart';
import '../../../services/storage/file_saver_service.dart';
import '../../../services/storage/file_sharing_service.dart';
import '../../shared_widgets/custom_app_bar.dart';
import 'signature_pad_screen.dart';

/// Tempel tanda tangan ke PDF. Isi PDF lain tidak diubah.
class PdfSignScreen extends StatefulWidget {
  /// PDF yang langsung dibuka, misalnya dari tombol "Lanjut" di alat lain.
  final String? initialPath;
  const PdfSignScreen({super.key, this.initialPath});

  @override
  State<PdfSignScreen> createState() => _PdfSignScreenState();
}

class _PdfSignScreenState extends State<PdfSignScreen> {
  String? _pdf;
  String _name = '';
  List<String> _pages = [];
  int _page = 0;
  Uint8List? _sig;
  double _sigAspect = 3; // lebar / tinggi
  // Posisi relatif terhadap halaman (kiri atas) dan lebar relatif.
  Offset _pos = const Offset(0.55, 0.78);
  double _width = 0.3;
  Size _pageAspect = const Size(1, 1.414);
  bool _busy = false;
  bool _allPages = false;
  bool _withDate = false;
  ProcessedFileItem? _saved;

  void _snack(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  @override
  void initState() {
    super.initState();
    final p = widget.initialPath;
    if (p != null) WidgetsBinding.instance.addPostFrameCallback((_) => _open(p, p.split(RegExp(r'[\\/]')).last));
  }

  Future<void> _pickPdf() async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
    final path = files.isEmpty ? null : files.first.path;
    if (path == null || !mounted) return;
    await _open(path, files.first.name);
  }

  Future<void> _open(String path, String name) async {
    if (!mounted) return;
    setState(() {
      _busy = true;
      _pdf = path;
      _name = name;
      _saved = null;
    });
    try {
      final tmp = await getTemporaryDirectory();
      final dir = '${tmp.path}/sign_${DateTime.now().millisecondsSinceEpoch}';
      final pages = await PdfToImageService().render(path, dir, dpi: 90, quality: 80);
      if (pages.isNotEmpty) {
        final decoded = await decodeImageFromList(File(pages.last).readAsBytesSync());
        _pageAspect = Size(decoded.width.toDouble(), decoded.height.toDouble());
      }
      if (mounted) {
        setState(() {
          _pages = pages;
          _page = pages.isEmpty ? 0 : pages.length - 1; // tanda tangan biasanya di halaman terakhir
        });
      }
    } on UnsupportedError catch (e) {
      _snack(e.message ?? context.tr('Fitur ini butuh HP Android.', 'This feature needs an Android phone.'));
    } catch (_) {
      _snack(context.tr('PDF tidak bisa dibuka. Kalau terkunci, buka dulu lewat Kunci PDF.', 'This PDF cannot be opened. If it is locked, unlock it first with PDF Password.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setSig(Uint8List png) async {
    final im = await decodeImageFromList(png);
    if (!mounted) return;
    setState(() {
      _sig = png;
      _sigAspect = im.width / im.height;
      _saved = null;
    });
  }

  Future<void> _draw() async {
    final png = await Navigator.of(context).push<Uint8List>(
      MaterialPageRoute(builder: (_) => const SignaturePadScreen()),
    );
    if (png != null) _setSig(png);
  }

  Future<void> _photo() async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['jpg', 'jpeg', 'png']);
    final path = files.isEmpty ? null : files.first.path;
    if (path == null) return;
    try {
      _setSig(await PdfSignService.signatureFromPhoto(path));
    } on FormatException catch (e) {
      _snack(e.message);
    }
  }

  Future<void> _save() async {
    final pdf = _pdf, sig = _sig;
    if (pdf == null || sig == null) return;
    setState(() => _busy = true);
    try {
      final tmp = await getTemporaryDirectory();
      var bytes = sig;
      var aspect = _sigAspect;
      if (_withDate) {
        final now = DateTime.now();
        bytes = await PdfSignService.withDate(
            sig, '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}');
        final im = await decodeImageFromList(bytes);
        aspect = im.width / im.height;
      }
      final png = File('${tmp.path}/ttd_${DateTime.now().millisecondsSinceEpoch}.png')..writeAsBytesSync(bytes);
      final out = '${tmp.path}/ttd_${DateTime.now().millisecondsSinceEpoch}.pdf';
      final pageRatio = _pageAspect.width / _pageAspect.height;
      final h = _width / aspect * pageRatio;
      await PdfSignService().stamp(
        pdfPath: pdf,
        outputPath: out,
        pngPath: png.path,
        page: _page + 1,
        pages: _allPages ? [for (var i = 1; i <= _pages.length; i++) i] : null,
        x: _pos.dx,
        y: _pos.dy,
        w: _width,
        h: h,
      );
      _saved = await FileSaverService().saveProcessedFile(
        tempSourcePath: out,
        originalFileName: _name,
        fileType: ProcessedFileType.signedPdf,
        originalBytes: File(pdf).lengthSync(),
      );
      _snack(context.tr('PDF bertanda tangan tersimpan.', 'Signed PDF saved.'));
    } catch (_) {
      _snack(context.tr('Gagal menempel tanda tangan.', 'Could not place the signature.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sub = AppColors.textSub(context);
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: CustomAppBar(title: context.tr('Tanda Tangan PDF', 'Sign PDF')),
      body: ListView(
        padding: const EdgeInsets.all(AppDimensions.spaceL),
        children: [
          OutlinedButton.icon(
            onPressed: _busy ? null : _pickPdf,
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: Text(_pdf == null ? context.tr('Pilih PDF', 'Choose PDF') : context.tr('Ganti PDF', 'Change PDF')),
          ),
          const SizedBox(height: AppDimensions.spaceS),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _draw,
                  icon: const Icon(Icons.gesture_rounded),
                  label: Text(context.tr('Gambar', 'Draw')),
                ),
              ),
              const SizedBox(width: AppDimensions.spaceS),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _photo,
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: Text(context.tr('Dari foto', 'From photo')),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(context.tr('Dari foto: tanda tangan di kertas putih, latarnya dibuang otomatis.', 'From photo: sign on white paper; the background is removed automatically.'),
              style: AppTextStyles.bodySmall.copyWith(color: sub)),
          if (_busy) ...[
            const SizedBox(height: AppDimensions.spaceL),
            const Center(child: CircularProgressIndicator()),
          ],
          if (_pages.isNotEmpty && !_busy) ...[
            const SizedBox(height: AppDimensions.spaceL),
            if (_pages.length > 1)
              SizedBox(
                height: 40,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _pages.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 6),
                  itemBuilder: (_, i) => ChoiceChip(
                    label: Text(context.tr('Hal. ${i + 1}', 'Pg. ${i + 1}')),
                    selected: _page == i,
                    onSelected: (_) => setState(() {
                      _page = i;
                      _saved = null;
                    }),
                  ),
                ),
              ),
            const SizedBox(height: AppDimensions.spaceS),
            Text(_sig == null ? context.tr('Buat tanda tangan dulu.', 'Create a signature first.') : context.tr('Geser tanda tangan ke tempatnya.', 'Drag the signature into place.'),
                style: AppTextStyles.bodySmall.copyWith(color: sub)),
            const SizedBox(height: AppDimensions.spaceS),
            AspectRatio(
              aspectRatio: _pageAspect.width / _pageAspect.height,
              child: LayoutBuilder(builder: (context, c) {
                final pw = c.maxWidth, ph = c.maxHeight;
                final sw = _width * pw, sh = sw / _sigAspect;
                return Stack(
                  children: [
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(border: Border.all(color: AppColors.border(context))),
                        child: Image.file(File(_pages[_page]), fit: BoxFit.fill, key: ValueKey(_page)),
                      ),
                    ),
                    if (_sig != null)
                      Positioned(
                        left: _pos.dx * pw,
                        top: _pos.dy * ph,
                        child: GestureDetector(
                          onPanUpdate: (d) => setState(() {
                            _saved = null;
                            _pos = Offset(
                              (_pos.dx + d.delta.dx / pw).clamp(0.0, 1 - _width),
                              (_pos.dy + d.delta.dy / ph).clamp(0.0, 1 - sh / ph),
                            );
                          }),
                          child: Container(
                            width: sw,
                            height: sh,
                            decoration: BoxDecoration(
                              border: Border.all(color: AppColors.lavender, width: 1.5),
                            ),
                            child: Image.memory(_sig!, fit: BoxFit.fill),
                          ),
                        ),
                      ),
                  ],
                );
              }),
            ),
            if (_sig != null) ...[
              Row(
                children: [
                  Text(context.tr('Ukuran', 'Size'), style: AppTextStyles.bodySmall.copyWith(color: sub)),
                  Expanded(
                    child: Slider(
                      value: _width,
                      min: 0.12,
                      max: 0.6,
                      onChanged: (v) => setState(() {
                        _saved = null;
                        _width = v;
                        _pos = Offset(_pos.dx.clamp(0.0, 1 - v), _pos.dy);
                      }),
                    ),
                  ),
                ],
              ),
              if (_pages.length > 1)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(context.tr('Tempel di semua halaman', 'Place on every page')),
                  subtitle: Text(context.tr('Posisi sama di tiap halaman, cocok untuk paraf', 'Same position on each page, good for initials'),
                      style: AppTextStyles.bodySmall.copyWith(color: sub)),
                  value: _allPages,
                  onChanged: (v) => setState(() {
                    _allPages = v;
                    _saved = null;
                  }),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(context.tr('Tambah tanggal hari ini', 'Add today\'s date')),
                subtitle: Text(context.tr('Di bawah tanda tangan', 'Below the signature'), style: AppTextStyles.bodySmall.copyWith(color: sub)),
                value: _withDate,
                onChanged: (v) => setState(() {
                  _withDate = v;
                  _saved = null;
                }),
              ),
              const SizedBox(height: AppDimensions.spaceS),
              if (_saved == null)
                FilledButton.icon(
                  onPressed: _save,
                  icon: const Icon(Icons.draw_rounded),
                  label: Text(context.tr('Tempel & simpan PDF', 'Place & save PDF')),
                )
              else
                FilledButton.icon(
                  onPressed: () => FileSharingService.shareFiles([_saved!.outputPath]),
                  icon: const Icon(Icons.share_rounded),
                  label: Text(context.tr('Bagikan', 'Share')),
                ),
            ],
          ],
        ],
      ),
    );
  }
}
