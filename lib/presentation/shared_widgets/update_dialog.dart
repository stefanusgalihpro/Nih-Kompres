import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/update/update_prefs.dart';
import '../../services/update/update_service.dart';

/// Memberi tahu ada versi baru. Pengguna bebas memilih: unduh di GitHub
/// atau abaikan. Aplikasi tidak memasang apa pun secara otomatis.
Future<void> showUpdateDialog(BuildContext context, AppUpdateInfo info) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('Versi ${info.version} tersedia'),
      content: SingleChildScrollView(
        child: Text(
          info.releaseNotes.isEmpty
              ? 'Ada pembaruan Nih Kompress. Mau unduh sekarang?'
              : info.releaseNotes,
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

/// Cek otomatis saat aplikasi dibuka (maks. sekali sehari, bisa dimatikan).
Future<void> autoCheckForUpdate(BuildContext context) async {
  if (!await UpdatePrefs.shouldAutoCheck()) return;
  final info = await UpdateService().checkForUpdate();
  await UpdatePrefs.markChecked();
  if (info == null || await UpdatePrefs.isDismissed(info.version)) return;
  if (context.mounted) await showUpdateDialog(context, info);
}
