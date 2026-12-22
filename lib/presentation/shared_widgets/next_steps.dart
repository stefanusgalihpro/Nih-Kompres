import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_dimensions.dart';
import '../../core/l10n/app_lang.dart';
import '../../core/theme/text_styles.dart';
import '../screens/crop_rotate/crop_rotate_screen.dart';
import '../screens/image_compress/image_compress_screen.dart';
import '../screens/pdf_compress/pdf_compress_screen.dart';
import '../screens/pdf_password/pdf_password_screen.dart';
import '../screens/pdf_sign/pdf_sign_screen.dart';
import '../screens/pdf_viewer/pdf_viewer_screen.dart';

/// Langkah lanjutan yang umum setelah sebuah alat selesai.
enum NextStep {
  viewPdf('Lihat PDF', 'View PDF', Icons.chrome_reader_mode_outlined),
  compressPdf('Kompres PDF', 'Compress PDF', Icons.picture_as_pdf_rounded),
  signPdf('Tanda Tangan', 'Sign', Icons.draw_outlined),
  lockPdf('Kunci PDF', 'Protect PDF', Icons.lock_outline_rounded),
  compressImage('Kompres Foto', 'Compress Photo', Icons.photo_size_select_small_rounded),
  cropImage('Potong & Putar', 'Crop & Rotate', Icons.crop_rotate_rounded);

  final String label;
  final String labelEn;
  final IconData icon;
  const NextStep(this.label, this.labelEn, this.icon);

  Widget screen(String path) => switch (this) {
        NextStep.viewPdf => PdfViewerScreen(path: path),
        NextStep.compressPdf => PdfCompressScreen(initialPath: path),
        NextStep.signPdf => PdfSignScreen(initialPath: path),
        NextStep.lockPdf => PdfPasswordScreen(initialPath: path),
        NextStep.compressImage => ImageCompressScreen(initialPaths: [path]),
        NextStep.cropImage => CropRotateScreen(initialImagePath: path),
      };

  static List<NextStep> forPath(String path, {NextStep? except}) {
    final pdf = path.toLowerCase().endsWith('.pdf');
    final list = pdf
        ? const [NextStep.compressPdf, NextStep.signPdf, NextStep.lockPdf]
        : const [NextStep.compressImage, NextStep.cropImage];
    return [for (final s in list) if (s != except) s];
  }
}

/// Baris "Lanjutkan dengan" di bawah hasil, membawa berkas hasil ke alat berikutnya.
class NextSteps extends StatelessWidget {
  final String path;
  final NextStep? except;
  const NextSteps({super.key, required this.path, this.except});

  @override
  Widget build(BuildContext context) {
    final steps = NextStep.forPath(path, except: except);
    if (steps.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppDimensions.spaceM),
        Text(context.tr('Lanjutkan dengan', 'Continue with'),
            style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSub(context), fontWeight: FontWeight.w600)),
        const SizedBox(height: AppDimensions.spaceXS),
        Wrap(
          spacing: AppDimensions.spaceS,
          runSpacing: AppDimensions.spaceXS,
          children: [
            for (final s in steps)
              ActionChip(
                avatar: Icon(s.icon, size: 16, color: AppColors.textPrimary(context)),
                label: Text(context.tr(s.label, s.labelEn)),
                onPressed: () =>
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => s.screen(path))),
              ),
          ],
        ),
      ],
    );
  }
}
