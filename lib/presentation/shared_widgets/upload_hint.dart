import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/l10n/app_lang.dart';
import '../../core/theme/text_styles.dart';

/// Penanda kecil "Ketuk untuk unggah" di kartu pilih berkas, supaya jelas
/// bahwa kartu itu bisa diketuk.
class UploadHint extends StatelessWidget {
  const UploadHint({super.key});

  @override
  Widget build(BuildContext context) {
    final color = AppColors.textPrimary(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.card(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.file_upload_outlined, size: 16, color: color),
        const SizedBox(width: 6),
        Flexible(
          child: Text(context.tr('Ketuk untuk unggah', 'Tap to upload'),
              textAlign: TextAlign.center,
              style: AppTextStyles.bodySmall.copyWith(color: color, fontWeight: FontWeight.w600)),
        ),
      ]),
    );
  }
}
