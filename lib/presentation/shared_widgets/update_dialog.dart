import '../../core/l10n/app_lang.dart';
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
      title: Text(context.tr('Versi ${info.version} tersedia', 'Version ${info.version} available')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(info.releaseNotes.isEmpty
                ? context.tr('Ada pembaruan Nih Kompress.', 'A Nih Kompress update is available.')
                : info.releaseNotes),
            if (apk != null && apk.size > 0) ...[
              const SizedBox(height: 12),
              Text(context.tr('Ukuran unduhan: ${FileSizeFormatter.formatBytes(apk.size)}', 'Download size: ${FileSizeFormatter.formatBytes(apk.size)}'),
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
          child: Text(context.tr('Nanti saja', 'Later')),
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
            child: Text(context.tr('Perbarui', 'Update')),
          )
        else
          FilledButton(
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              await launchUrl(Uri.parse(info.releaseUrl), mode: LaunchMode.externalApplication);
            },
            child: Text(context.tr('Lihat & Unduh', 'View & Download')),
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
        setState(() => _error = context.tr('Unduhan gagal. Periksa koneksi internet, lalu coba lagi.', 'Download failed. Check your internet connection and try again.'));
      }
    }
  }

  Future<void> _install() async {
    final file = _file;
    if (file == null) return;
    if (!await UpdateInstaller.canInstall()) {
      setState(() => _hint =
          context.tr('Izinkan Nih Kompress memasang aplikasi di layar berikutnya, lalu kembali dan tekan Pasang.', 'Allow Nih Kompress to install apps on the next screen, then come back and tap Install.'));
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
          ? context.tr('Pembaruan gagal', 'Update failed')
          : ready
              ? context.tr('Siap dipasang', 'Ready to install')
              : context.tr('Mengunduh versi ${widget.info.version}', 'Downloading version ${widget.info.version}')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_error != null)
            Text(_error!)
          else if (ready)
            Text(_hint ??
                context.tr('Android akan menampilkan layar pasang. Tekan "Perbarui" atau "Pasang" di sana. Data dan riwayat Anda tetap aman.', 'Android will show the install screen. Tap "Update" or "Install" there. Your data and history stay safe.'))
          else ...[
            LinearProgressIndicator(value: _progress),
            const SizedBox(height: 8),
            Text(_progress == null ? context.tr('Menyiapkan…', 'Preparing…') : '${(_progress! * 100).round()}%'),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            _installer.cancel();
            Navigator.of(context).pop();
          },
          child: Text(ready || _error != null ? context.tr('Tutup', 'Close') : context.tr('Batal', 'Cancel')),
        ),
        if (_error != null)
          FilledButton(onPressed: _download, child: Text(context.tr('Coba lagi', 'Try again')))
        else if (ready)
          FilledButton(onPressed: _install, child: Text(context.tr('Pasang', 'Install'))),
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
