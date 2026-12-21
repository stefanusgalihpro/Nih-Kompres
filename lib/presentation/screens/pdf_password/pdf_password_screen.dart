import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/theme/text_styles.dart';
import '../../../data/models/processed_file_item.dart';
import '../../../services/pdf/pdf_password_service.dart';
import '../../../services/storage/file_saver_service.dart';
import '../../../services/storage/file_sharing_service.dart';
import '../../shared_widgets/custom_app_bar.dart';
import '../../shared_widgets/rounded_card.dart';

/// Kunci PDF dengan password, atau buka PDF yang password-nya kamu tahu
/// (misalnya rekening koran atau slip gaji).
class PdfPasswordScreen extends StatefulWidget {
  /// PDF yang langsung dibuka, misalnya dari tombol "Lanjut" di alat lain.
  final String? initialPath;
  const PdfPasswordScreen({super.key, this.initialPath});

  @override
  State<PdfPasswordScreen> createState() => _PdfPasswordScreenState();
}

class _PdfPasswordScreenState extends State<PdfPasswordScreen> {
  final _service = PdfPasswordService();
  final _pass = TextEditingController();
  final _pass2 = TextEditingController();
  String? _path;
  String _name = '';
  bool? _locked;
  bool _busy = false;
  bool _hide = true;
  String? _error;
  ProcessedFileItem? _saved;

  @override
  void dispose() {
    _pass.dispose();
    _pass2.dispose();
    super.dispose();
  }

  void _snack(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  @override
  void initState() {
    super.initState();
    final p = widget.initialPath;
    if (p != null) WidgetsBinding.instance.addPostFrameCallback((_) => _open(p, p.split(RegExp(r'[\\/]')).last));
  }

  Future<void> _pick() async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
    final path = files.isEmpty ? null : files.first.path;
    if (path == null || !mounted) return;
    await _open(path, files.first.name);
  }

  Future<void> _open(String path, String name) async {
    if (!mounted) return;
    setState(() {
      _path = path;
      _name = name;
      _locked = null;
      _saved = null;
      _error = null;
      _pass.clear();
      _pass2.clear();
    });
    try {
      final locked = await _service.isLocked(path);
      if (mounted) setState(() => _locked = locked);
    } on UnsupportedError catch (e) {
      _snack(e.message ?? 'Fitur ini butuh HP Android.');
    }
  }

  Future<void> _run() async {
    final path = _path;
    final locked = _locked;
    if (path == null || locked == null) return;
    final pass = _pass.text;
    if (pass.isEmpty) {
      setState(() => _error = 'Isi password dulu.');
      return;
    }
    if (!locked && pass != _pass2.text) {
      setState(() => _error = 'Password dan ulangi password beda.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final tmp = await getTemporaryDirectory();
      final out = '${tmp.path}/pw_${DateTime.now().millisecondsSinceEpoch}.pdf';
      if (locked) {
        await _service.unlock(path, out, pass);
      } else {
        await _service.lock(path, out, pass);
      }
      _saved = await FileSaverService().saveProcessedFile(
        tempSourcePath: out,
        originalFileName: _name,
        fileType: locked ? ProcessedFileType.unlockedPdf : ProcessedFileType.lockedPdf,
        originalBytes: File(path).lengthSync(),
      );
      _pass.clear();
      _pass2.clear();
      _snack(locked ? 'Password dihapus. PDF tersimpan.' : 'PDF terkunci dan tersimpan.');
    } on WrongPasswordException {
      setState(() => _error = 'Password salah. Coba lagi.');
    } catch (_) {
      _snack('Gagal memproses PDF.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = AppColors.textPrimary(context);
    final sub = AppColors.textSub(context);
    final locked = _locked;
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: const CustomAppBar(title: 'Kunci PDF'),
      body: ListView(
        padding: const EdgeInsets.all(AppDimensions.spaceL),
        children: [
          Text(
            'Kunci PDF sebelum dikirim, atau hapus password PDF yang kamu tahu password-nya '
            '(rekening koran, slip gaji) biar bisa diunggah ke portal.',
            style: AppTextStyles.body.copyWith(color: sub),
          ),
          const SizedBox(height: AppDimensions.spaceL),
          OutlinedButton.icon(
            onPressed: _busy ? null : _pick,
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: Text(_path == null ? 'Pilih PDF' : 'Ganti PDF'),
          ),
          if (_path != null) ...[
            const SizedBox(height: AppDimensions.spaceL),
            RoundedCard(
              child: Row(
                children: [
                  Icon(locked == true ? Icons.lock_rounded : Icons.lock_open_rounded, color: text),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_name, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.title.copyWith(fontSize: 14, color: text)),
                        Text(
                          locked == null
                              ? 'Memeriksa…'
                              : locked
                                  ? 'Terkunci. Masukkan password untuk membukanya.'
                                  : 'Belum terkunci. Buat password baru.',
                          style: AppTextStyles.bodySmall.copyWith(color: sub),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (locked != null) ...[
            const SizedBox(height: AppDimensions.spaceL),
            TextField(
              controller: _pass,
              obscureText: _hide,
              decoration: InputDecoration(
                labelText: locked ? 'Password PDF' : 'Password baru',
                suffixIcon: IconButton(
                  icon: Icon(_hide ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                  onPressed: () => setState(() => _hide = !_hide),
                ),
              ),
            ),
            if (!locked) ...[
              const SizedBox(height: AppDimensions.spaceS),
              TextField(
                controller: _pass2,
                obscureText: _hide,
                decoration: const InputDecoration(labelText: 'Ulangi password'),
              ),
              const SizedBox(height: AppDimensions.spaceS),
              Text('Simpan password-nya baik-baik. Kalau lupa, PDF tidak bisa dibuka.',
                  style: AppTextStyles.bodySmall.copyWith(color: sub)),
            ],
            if (_error != null) ...[
              const SizedBox(height: AppDimensions.spaceS),
              Text(_error!, style: AppTextStyles.bodySmall.copyWith(color: Theme.of(context).colorScheme.error)),
            ],
            const SizedBox(height: AppDimensions.spaceL),
            if (_busy)
              const Center(child: CircularProgressIndicator())
            else if (_saved == null)
              FilledButton.icon(
                onPressed: _run,
                icon: Icon(locked ? Icons.lock_open_rounded : Icons.lock_rounded),
                label: Text(locked ? 'Hapus password' : 'Kunci PDF'),
              )
            else
              FilledButton.icon(
                onPressed: () => FileSharingService.shareFiles([_saved!.outputPath]),
                icon: const Icon(Icons.share_rounded),
                label: const Text('Bagikan'),
              ),
          ],
        ],
      ),
    );
  }
}
