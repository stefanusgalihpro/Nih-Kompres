import '../../../core/l10n/app_lang.dart';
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
      _snack(e.message ?? context.tr('Fitur ini butuh HP Android.', 'This feature needs an Android phone.'));
    }
  }

  Future<void> _run() async {
    final path = _path;
    final locked = _locked;
    if (path == null || locked == null) return;
    final pass = _pass.text;
    if (pass.isEmpty) {
      setState(() => _error = context.tr('Isi password dulu.', 'Enter a password first.'));
      return;
    }
    if (!locked && pass != _pass2.text) {
      setState(() => _error = context.tr('Password dan ulangi password beda.', 'The passwords do not match.'));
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
      _snack(locked ? context.tr('Password dihapus. PDF tersimpan.', 'Password removed. PDF saved.') : context.tr('PDF terkunci dan tersimpan.', 'PDF locked and saved.'));
    } on WrongPasswordException {
      setState(() => _error = context.tr('Password salah. Coba lagi.', 'Wrong password. Try again.'));
    } catch (_) {
      _snack(context.tr('Gagal memproses PDF.', 'Could not process the PDF.'));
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
      appBar: CustomAppBar(title: context.tr('Kunci PDF', 'PDF Password')),
      body: ListView(
        padding: const EdgeInsets.all(AppDimensions.spaceL),
        children: [
          Text(
            context.tr('Kunci PDF sebelum dikirim, atau hapus password PDF yang Anda ketahui (misalnya rekening koran atau slip gaji) agar dapat diunggah ke portal.', 'Lock a PDF before sending it, or remove a password you know (bank statements, payslips) so it can be uploaded to a portal.'),
            style: AppTextStyles.body.copyWith(color: sub),
          ),
          const SizedBox(height: AppDimensions.spaceL),
          OutlinedButton.icon(
            onPressed: _busy ? null : _pick,
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: Text(_path == null ? context.tr('Pilih PDF', 'Choose PDF') : context.tr('Ganti PDF', 'Change PDF')),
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
                              ? context.tr('Memeriksa…', 'Checking…')
                              : locked
                                  ? context.tr('Terkunci. Masukkan password untuk membukanya.', 'Locked. Enter the password to unlock it.')
                                  : context.tr('Belum terkunci. Buat password baru.', 'Not locked. Create a new password.'),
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
                labelText: locked ? context.tr('Password PDF', 'PDF password') : context.tr('Password baru', 'New password'),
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
                decoration: InputDecoration(labelText: context.tr('Ulangi password', 'Repeat password')),
              ),
              const SizedBox(height: AppDimensions.spaceS),
              Text(context.tr('Simpan password-nya baik-baik. Kalau lupa, PDF tidak bisa dibuka.', 'Keep the password safe. If you forget it, the PDF cannot be opened.'),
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
                label: Text(locked ? context.tr('Hapus password', 'Remove password') : context.tr('Kunci PDF', 'PDF Password')),
              )
            else
              FilledButton.icon(
                onPressed: () => FileSharingService.shareFiles([_saved!.outputPath]),
                icon: const Icon(Icons.share_rounded),
                label: Text(context.tr('Bagikan', 'Share')),
              ),
          ],
        ],
      ),
    );
  }
}
