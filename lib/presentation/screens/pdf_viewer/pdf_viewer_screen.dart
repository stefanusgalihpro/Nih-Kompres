import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/theme/text_styles.dart';
import '../../../services/pdf/pdf_to_image_service.dart';
import '../../../services/storage/file_sharing_service.dart';
import '../../shared_widgets/custom_app_bar.dart';

/// Penampil PDF di dalam aplikasi. Halaman digambar di HP,
/// cubit untuk memperbesar.
class PdfViewerScreen extends StatefulWidget {
  /// PDF yang dibuka; kosong = pilih dari HP.
  final String? path;
  const PdfViewerScreen({super.key, this.path});

  @override
  State<PdfViewerScreen> createState() => _PdfViewerScreenState();
}

class _PdfViewerScreenState extends State<PdfViewerScreen> {
  String? _path;
  List<String> _pages = [];
  bool _busy = false;
  String? _error;
  int _current = 0;
  final _controller = PageController();

  @override
  void initState() {
    super.initState();
    final p = widget.path;
    if (p != null) WidgetsBinding.instance.addPostFrameCallback((_) => _open(p));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
    final p = files.isEmpty ? null : files.first.path;
    if (p != null) await _open(p);
  }

  Future<void> _open(String path) async {
    setState(() {
      _busy = true;
      _error = null;
      _path = path;
      _pages = [];
      _current = 0;
    });
    try {
      final tmp = await getTemporaryDirectory();
      final pages = await PdfToImageService()
          .render(path, '${tmp.path}/view_${DateTime.now().millisecondsSinceEpoch}', dpi: 130, quality: 85);
      if (mounted) setState(() => _pages = pages);
      if (pages.isEmpty && mounted) setState(() => _error = 'PDF ini tidak punya halaman.');
    } on UnsupportedError catch (e) {
      if (mounted) setState(() => _error = e.message ?? 'Fitur ini butuh HP Android.');
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'PDF tidak bisa dibuka. Kalau terkunci, buka dulu lewat Kunci PDF.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sub = AppColors.textSub(context);
    final path = _path;
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: CustomAppBar(
        title: path == null ? 'Lihat PDF' : path.split(RegExp(r'[\\/]')).last,
        actions: [
          if (path != null) ...[
            IconButton(
              tooltip: 'Buka di aplikasi lain',
              icon: const Icon(Icons.open_in_new_rounded),
              onPressed: () => FileSharingService.openFile(path),
            ),
            IconButton(
              tooltip: 'Bagikan',
              icon: const Icon(Icons.share_rounded),
              onPressed: () => FileSharingService.shareFile(path),
            ),
          ],
        ],
      ),
      body: Builder(builder: (context) {
        if (_busy) {
          return Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const CircularProgressIndicator(),
              const SizedBox(height: AppDimensions.spaceM),
              Text('Menyiapkan halaman…', style: AppTextStyles.body.copyWith(color: sub)),
            ]),
          );
        }
        if (_pages.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppDimensions.spaceL),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.chrome_reader_mode_outlined, size: 48, color: sub),
                const SizedBox(height: AppDimensions.spaceM),
                Text(_error ?? 'Buka PDF dari HP untuk dibaca di sini.',
                    textAlign: TextAlign.center, style: AppTextStyles.body.copyWith(color: sub)),
                const SizedBox(height: AppDimensions.spaceL),
                FilledButton.icon(
                  onPressed: _pick,
                  icon: const Icon(Icons.folder_open_rounded),
                  label: const Text('Pilih PDF'),
                ),
              ]),
            ),
          );
        }
        return Stack(children: [
          PageView.builder(
            controller: _controller,
            scrollDirection: Axis.vertical,
            itemCount: _pages.length,
            onPageChanged: (i) => setState(() => _current = i),
            itemBuilder: (_, i) => InteractiveViewer(
              maxScale: 5,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppDimensions.spaceS),
                  child: DecoratedBox(
                    decoration: BoxDecoration(boxShadow: [
                      BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 8),
                    ]),
                    child: Image.file(File(_pages[i]), semanticLabel: 'Halaman ${i + 1}'),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: AppDimensions.spaceM,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text('Halaman ${_current + 1} dari ${_pages.length}',
                    style: AppTextStyles.bodySmall.copyWith(color: Colors.white)),
              ),
            ),
          ),
        ]);
      }),
    );
  }
}
