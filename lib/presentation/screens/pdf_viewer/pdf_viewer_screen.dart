import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/l10n/app_lang.dart';
import '../../../core/theme/text_styles.dart';
import '../../../services/pdf/pdf_to_image_service.dart';
import '../../../services/storage/file_sharing_service.dart';
import '../../shared_widgets/custom_app_bar.dart';

/// Penampil PDF di dalam aplikasi. Halaman digambar di HP satu per satu
/// saat akan terlihat, jadi PDF tebal tetap ringan. Cubit untuk memperbesar.
class PdfViewerScreen extends StatefulWidget {
  /// PDF yang dibuka; kosong = pilih dari HP.
  final String? path;
  const PdfViewerScreen({super.key, this.path});

  @override
  State<PdfViewerScreen> createState() => _PdfViewerScreenState();
}

class _PdfViewerScreenState extends State<PdfViewerScreen> {
  String? _path;
  int _count = 0;
  final Map<int, String> _pages = {};
  final Set<int> _failed = {};
  final List<int> _queue = [];
  bool _rendering = false;

  /// Halaman yang sedang digambar. Tidak boleh diantrekan lagi: berkasnya
  /// akan ditulis ulang saat sedang dibaca, dan halamannya gagal tampil.
  int? _active;
  String? _dir;
  int _session = 0;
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
    _discard(_dir);
    super.dispose();
  }

  /// Hapus gambar halaman sementara supaya isi dokumen tidak tertinggal di cache.
  static Future<void> _discard(String? dir) async {
    if (dir == null) return;
    try {
      await Directory(dir).delete(recursive: true);
    } on FileSystemException {
      // Belum sempat dibuat atau sudah dibersihkan sistem.
    }
  }

  Future<void> _pick() async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
    final p = files.isEmpty ? null : files.first.path;
    if (p != null) await _open(p);
  }

  Future<void> _open(String path) async {
    final session = ++_session;
    setState(() {
      _busy = true;
      _error = null;
      _path = path;
      _count = 0;
      _pages.clear();
      _failed.clear();
      _queue.clear();
      _active = null;
      _current = 0;
    });
    try {
      final tmp = await getTemporaryDirectory();
      _discard(_dir);
      _dir = '${tmp.path}/view_${DateTime.now().millisecondsSinceEpoch}';
      final count = await PdfToImageService().pageCount(path);
      if (!mounted || session != _session) return;
      setState(() => _count = count);
      if (count == 0) {
        setState(() => _error = context.tr('PDF ini tidak punya halaman.', 'This PDF has no pages.'));
      } else {
        _want(0);
      }
    } on UnsupportedError catch (e) {
      if (mounted) {
        setState(() => _error = e.message ?? context.tr('Fitur ini butuh HP Android.', 'This feature needs an Android phone.'));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = context.tr('PDF tidak bisa dibuka. Kalau terkunci, buka dulu lewat Kunci PDF.',
            'This PDF cannot be opened. If it is locked, unlock it first with PDF Password.'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Minta halaman [i] beserta tetangganya digambar, satu per satu.
  void _want(int i) {
    for (final p in [i, i + 1, i - 1]) {
      if (p < 0 || p >= _count || _pages.containsKey(p) || _failed.contains(p) || _queue.contains(p) || p == _active) {
        continue;
      }
      _queue.add(p);
    }
    _pump();
  }

  Future<void> _pump() async {
    if (_rendering) return;
    _rendering = true;
    final session = _session;
    while (_queue.isNotEmpty && mounted && session == _session) {
      // Dahulukan halaman yang paling dekat dengan yang sedang dibaca.
      _queue.sort((a, b) => (a - _current).abs().compareTo((b - _current).abs()));
      final i = _queue.removeAt(0);
      _active = i;
      try {
        final out = await PdfToImageService().render(_path!, _dir!, dpi: 130, quality: 85, from: i, to: i + 1);
        if (!mounted) _discard(_dir);
        if (!mounted || session != _session) break;
        setState(() => out.isEmpty ? _failed.add(i) : _pages[i] = out.first);
      } catch (_) {
        if (!mounted || session != _session) break;
        setState(() => _failed.add(i));
      }
    }
    if (session == _session) _active = null;
    _rendering = false;
    // Sesi berganti saat menggambar: lanjutkan antrean sesi baru.
    if (mounted && session != _session && _queue.isNotEmpty) _pump();
  }

  @override
  Widget build(BuildContext context) {
    final sub = AppColors.textSub(context);
    final path = _path;
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: CustomAppBar(
        title: path == null ? context.tr('Lihat PDF', 'View PDF') : path.split(RegExp(r'[\\/]')).last,
        actions: [
          if (path != null) ...[
            IconButton(
              tooltip: context.tr('Buka di aplikasi lain', 'Open in another app'),
              icon: const Icon(Icons.open_in_new_rounded),
              onPressed: () => FileSharingService.openFile(path),
            ),
            IconButton(
              tooltip: context.tr('Bagikan', 'Share'),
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
              Text(context.tr('Menyiapkan halaman…', 'Preparing pages…'), style: AppTextStyles.body.copyWith(color: sub)),
            ]),
          );
        }
        if (_count == 0) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppDimensions.spaceL),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.chrome_reader_mode_outlined, size: 48, color: sub),
                const SizedBox(height: AppDimensions.spaceM),
                Text(_error ?? context.tr('Buka PDF dari HP untuk dibaca di sini.', 'Open a PDF from your phone to read it here.'),
                    textAlign: TextAlign.center, style: AppTextStyles.body.copyWith(color: sub)),
                const SizedBox(height: AppDimensions.spaceL),
                FilledButton.icon(
                  onPressed: _pick,
                  icon: const Icon(Icons.folder_open_rounded),
                  label: Text(context.tr('Pilih PDF', 'Choose PDF')),
                ),
              ]),
            ),
          );
        }
        return Stack(children: [
          PageView.builder(
            controller: _controller,
            scrollDirection: Axis.vertical,
            itemCount: _count,
            onPageChanged: (i) {
              setState(() => _current = i);
              _want(i);
            },
            itemBuilder: (_, i) => _pageView(context, i),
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
                child: Text(context.tr('Halaman ${_current + 1} dari $_count', 'Page ${_current + 1} of $_count'),
                    style: AppTextStyles.bodySmall.copyWith(color: Colors.white)),
              ),
            ),
          ),
        ]);
      }),
    );
  }

  Widget _failedPage(BuildContext context, int i) {
    final sub = AppColors.textSub(context);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.broken_image_outlined, size: 40, color: sub),
      const SizedBox(height: AppDimensions.spaceS),
      Text(context.tr('Halaman ini gagal ditampilkan.', 'This page could not be shown.'),
          textAlign: TextAlign.center, style: AppTextStyles.body.copyWith(color: sub)),
      TextButton(
        onPressed: () async {
          final old = _pages[i];
          if (old != null) await FileImage(File(old)).evict();
          if (!mounted) return;
          setState(() {
            _pages.remove(i);
            _failed.remove(i);
          });
          _want(i);
        },
        child: Text(context.tr('Coba lagi', 'Try again')),
      ),
    ]);
  }

  Widget _pageView(BuildContext context, int i) {
    final file = _pages[i];
    if (file == null) {
      if (!_failed.contains(i)) _want(i);
      return Center(
        child: _failed.contains(i)
            ? _failedPage(context, i)
            : const CircularProgressIndicator(),
      );
    }
    return InteractiveViewer(
      maxScale: 5,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppDimensions.spaceS),
          child: DecoratedBox(
            decoration: BoxDecoration(boxShadow: [
              BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 8),
            ]),
            child: Image.file(
              File(file),
              semanticLabel: context.tr('Halaman ${i + 1}', 'Page ${i + 1}'),
              errorBuilder: (context, _, __) => _failedPage(context, i),
            ),
          ),
        ),
      ),
    );
  }
}
