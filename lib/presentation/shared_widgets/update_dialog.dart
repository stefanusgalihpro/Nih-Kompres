import 'dart:io';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/update/update_installer.dart';
import '../../services/update/update_prefs.dart';
import '../../services/update/update_service.dart';
import '../../core/utils/file_size_formatter.dart';

/// Memberi tahu ada versi baru. Pengguna yang memutuskan: "Nanti saja",
/// atau "Perbarui" untuk mengunduh lalu membuka layar pasang Android.
Future<void> showUpdateDialog(BuildContext context, AppUpdateInfo info) async {
  final apk = Platform.isAndroid ? info.apkFor(await UpdateInstaller.supportedAbis()) : null;
  if (!context.mounted) return;
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('Versi ${info.version} tersedia'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(info.releaseNotes.isEmpty
                ? 'Ada pembaruan Nih Kompress.'
                : info.releaseNotes),
            if (apk != null && apk.size > 0) ...[
              const SizedBox(height: 12),
              Text('Ukuran unduhan: ${FileSizeFormatter.formatBytes(apk.size)}',
                  style: Theme.of(dialogContext).textTheme.bodySmall),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await UpdatePrefs.dismiss(info.version);
            if (dialogContext.mounted) Navigator.of(dialogContext).pop();
          },
          child: const Text('Nanti saja'),
        ),
        if (apk != null)
          FilledButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              showDialog<void>(
                context: context,
                barrierDismissible: false,
                builder: (_) => _UpdateDownloadDialog(info: info, apk: apk),
              );
            },
            child: const Text('Perbarui'),
          )
        else
          FilledButton(
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              await launchUrl(Uri.parse(info.releaseUrl), mode: LaunchMode.externalApplication);
            },
            child: const Text('Lihat & Unduh'),
          ),
      ],
    ),
  );
}

class _UpdateDownloadDialog extends StatefulWidget {
  final AppUpdateInfo info;
  final ReleaseAsset apk;

  const _UpdateDownloadDialog({required this.info, required this.apk});

  @override
  State<_UpdateDownloadDialog> createState() => _UpdateDownloadDialogState();
}

class _UpdateDownloadDialogState extends State<_UpdateDownloadDialog> {
  final _installer = UpdateInstaller();
  double? _progress;
  File? _file;
  String? _error;
  String? _hint;

  @override
  void initState() {
    super.initState();
    _download();
  }

  Future<void> _download() async {
    setState(() {
      _progress = null;
      _error = null;
    });
    try {
      final file = await _installer.download(
        widget.apk,
        checksums: widget.info.checksums,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );
      if (!mounted) return;
      setState(() => _file = file);
      await _install();
    } on UpdateCancelled {
      // Pengguna membatalkan; dialog sudah ditutup.
    } on FormatException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Unduhan gagal. Periksa koneksi internet, lalu coba lagi.');
      }
    }
  }

  Future<void> _install() async {
    final file = _file;
    if (file == null) return;
    if (!await UpdateInstaller.canInstall()) {
      setState(() => _hint =
          'Izinkan Nih Kompress memasang aplikasi di layar berikutnya, lalu kembali dan tekan Pasang.');
      await UpdateInstaller.openInstallPermission();
      return;
    }
    setState(() => _hint = null);
    await UpdateInstaller.install(file);
  }

  @override
  Widget build(BuildContext context) {
    final ready = _file != null;
    return AlertDialog(
      title: Text(_error != null
          ? 'Pembaruan gagal'
          : ready
              ? 'Siap dipasang'
              : 'Mengunduh versi ${widget.info.version}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_error != null)
            Text(_error!)
          else if (ready)
            Text(_hint ??
                'Android akan menampilkan layar pasang. Tekan "Perbarui" atau "Pasang" di sana. Data dan riwayat kamu tetap aman.')
          else ...[
            LinearProgressIndicator(value: _progress),
            const SizedBox(height: 8),
            Text(_progress == null ? 'Menyiapkan…' : '${(_progress! * 100).round()}%'),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            _installer.cancel();
            Navigator.of(context).pop();
          },
          child: Text(ready || _error != null ? 'Tutup' : 'Batal'),
        ),
        if (_error != null)
          FilledButton(onPressed: _download, child: const Text('Coba lagi'))
        else if (ready)
          FilledButton(onPressed: _install, child: const Text('Pasang')),
      ],
    );
  }
}

/// Cek otomatis saat aplikasi dibuka (maks. sekali sehari, bisa dimatikan).
Future<void> autoCheckForUpdate(BuildContext context) async {
  if (!await UpdatePrefs.shouldAutoCheck()) return;
  final info = await UpdateService().checkForUpdate();
  await UpdatePrefs.markChecked();
  if (info == null || await UpdatePrefs.isDismissed(info.version)) return;
  if (context.mounted) await showUpdateDialog(context, info);
}
