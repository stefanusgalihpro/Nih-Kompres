import '../../../core/l10n/app_lang.dart';
import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/theme/text_styles.dart';
import '../../../data/models/portal_preset.dart';
import '../../shared_widgets/custom_app_bar.dart';
import '../../shared_widgets/rounded_card.dart';
import '../image_compress/image_compress_screen.dart';
import '../pdf_compress/pdf_compress_screen.dart';

/// Daftar berkas yang biasa diminta portal. Satu ketukan membuka alat
/// kompres yang sudah diatur sesuai syaratnya.
class PortalPresetsScreen extends StatelessWidget {
  const PortalPresetsScreen({super.key});

  void _open(BuildContext context, PortalItem item) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => item.isPdf
          ? PdfCompressScreen(initialPreset: item.pdfLimit, title: item.label)
          : ImageCompressScreen(
              initialSizePreset: item.sizePreset,
              initialMaxKb: item.maxKb,
              title: item.label,
            ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: CustomAppBar(title: context.tr('Berkas Pendaftaran', 'Application Files')),
      body: ListView(
        padding: const EdgeInsets.all(AppDimensions.spaceL),
        children: [
          Text(
            context.tr('Pilih jenis berkas yang akan diunggah. Ukuran dan batas file diatur otomatis dan tetap dapat Anda ubah. Persyaratan dapat berubah setiap periode, jadi periksa juga pengumuman resminya.', 'Choose the file you need to upload. Size and file limits are set for you, and you can still change them. Requirements can change each period, so check the official announcement too.'),
            style: context.text.bodySmall,
          ),
          const SizedBox(height: AppDimensions.spaceL),
          for (final group in portalGroups) ...[
            Text(group.name, style: context.text.title.copyWith(fontSize: 15.0, fontWeight: FontWeight.w700)),
            const SizedBox(height: AppDimensions.spaceXS),
            Text(group.note, style: context.text.bodySmall),
            const SizedBox(height: AppDimensions.spaceS),
            RoundedCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < group.items.length; i++) ...[
                    if (i > 0) Divider(height: 1.0, color: AppColors.border(context)),
                    ListTile(
                      leading: Icon(
                        group.items[i].isPdf ? Icons.picture_as_pdf_outlined : Icons.photo_outlined,
                        color: AppColors.textPrimary(context),
                      ),
                      title: Text(group.items[i].label, style: context.text.title.copyWith(fontSize: 14.0)),
                      subtitle: Text(group.items[i].detail, style: context.text.bodySmall),
                      trailing: Icon(Icons.chevron_right_rounded, color: AppColors.textSub(context)),
                      onTap: () => _open(context, group.items[i]),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppDimensions.spaceL),
          ],
        ],
      ),
    );
  }
}
