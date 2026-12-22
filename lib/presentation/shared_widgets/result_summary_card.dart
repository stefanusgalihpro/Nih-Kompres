import '../../core/l10n/app_lang.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_dimensions.dart';
import '../../core/constants/app_strings.dart';
import '../../core/theme/text_styles.dart';
import 'next_steps.dart';
import '../screens/pdf_viewer/pdf_viewer_screen.dart';
import '../../core/utils/file_size_formatter.dart';
import 'rounded_card.dart';

class ResultSummaryCard extends StatelessWidget {
  final String fileName;
  final int originalBytes;
  final int resultBytes;
  final String? qualityNotice;
  final VoidCallback? onOpen;
  final VoidCallback? onShare;
  final VoidCallback? onCompare;

  /// Berkas hasil; bila diisi, tampil pilihan "Lanjutkan dengan".
  final String? outputPath;
  final NextStep? exceptNext;

  /// Tampilkan lencana penghematan; dimatikan untuk konversi format.
  final bool showSaving;

  const ResultSummaryCard({
    super.key,
    required this.fileName,
    required this.originalBytes,
    required this.resultBytes,
    this.outputPath,
    this.exceptNext,
    this.showSaving = true,
    this.qualityNotice,
    this.onOpen,
    this.onShare,
    this.onCompare,
  });

  @override
  Widget build(BuildContext context) {
    final reduction = FileSizeFormatter.calculateReductionPercentage(
      originalBytes,
      resultBytes,
    );
    final textColor = AppColors.textPrimary(context);
    final subColor = AppColors.textSub(context);

    return RoundedCard(
      padding: const EdgeInsets.all(AppDimensions.spaceL),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  fileName,
                  style: AppTextStyles.title.copyWith(
                    fontSize: 15.0,
                    color: textColor,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (showSaving && reduction > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppDimensions.spaceS + 2,
                    vertical: AppDimensions.spaceXS,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.accentPink(context),
                    borderRadius: AppDimensions.roundedSmall,
                    border: Border.all(
                      color: AppColors.mediumPurple.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    '${context.tr(AppStrings.savedSpace, 'Saved')} ${reduction.toStringAsFixed(0)}%',
                    style: AppTextStyles.badge.copyWith(
                      color: textColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppDimensions.spaceM),
          Container(
            padding: const EdgeInsets.all(AppDimensions.spaceM),
            decoration: BoxDecoration(
              color: AppColors.bg(context),
              borderRadius: AppDimensions.roundedMedium,
              border: Border.all(color: AppColors.border(context)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Column(
                  children: [
                    Text(
                      context.tr(AppStrings.originalSize, 'Original'),
                      style: AppTextStyles.bodySmall.copyWith(color: subColor),
                    ),
                    const SizedBox(height: 2.0),
                    Text(
                      FileSizeFormatter.formatBytes(originalBytes),
                      style: AppTextStyles.title.copyWith(
                        fontSize: 14.5,
                        color: subColor,
                      ),
                    ),
                  ],
                ),
                const Icon(
                  Icons.arrow_forward_rounded,
                  color: AppColors.mediumPurple,
                  size: AppDimensions.iconS,
                ),
                Column(
                  children: [
                    Text(
                      context.tr(AppStrings.resultSize, 'Result'),
                      style: AppTextStyles.bodySmall.copyWith(
                        fontWeight: FontWeight.w600,
                        color: textColor,
                      ),
                    ),
                    const SizedBox(height: 2.0),
                    Text(
                      FileSizeFormatter.formatBytes(resultBytes),
                      style: AppTextStyles.headline.copyWith(
                        fontSize: 15.5,
                        color: textColor,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (qualityNotice != null) ...[
            const SizedBox(height: AppDimensions.spaceS),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  size: 14.0,
                  color: AppColors.mediumPurple,
                ),
                const SizedBox(width: AppDimensions.spaceXS),
                Expanded(
                  child: Text(
                    qualityNotice!,
                    style: AppTextStyles.bodySmall.copyWith(
                      fontSize: 11.0,
                      color: subColor,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (onCompare != null) ...[
            const SizedBox(height: AppDimensions.spaceS),
            SizedBox(
              width: double.infinity,
              child: TextButton.icon(
                onPressed: onCompare,
                icon: const Icon(Icons.compare_rounded, size: 16.0),
                label: Text(context.tr('Bandingkan Sebelum & Sesudah', 'Compare Before & After')),
                style: TextButton.styleFrom(foregroundColor: textColor),
              ),
            ),
          ],
          const SizedBox(height: AppDimensions.spaceM),
          Row(
            children: [
              if (onOpen != null)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      // PDF dibuka di penampil bawaan Nih Kompress.
                      final p = outputPath;
                      if (p != null && p.toLowerCase().endsWith('.pdf')) {
                        Navigator.of(context).push(MaterialPageRoute(builder: (_) => PdfViewerScreen(path: p)));
                      } else {
                        onOpen!();
                      }
                    },
                    icon: const Icon(Icons.visibility_outlined, size: 16.0),
                    label: Text(context.tr(AppStrings.open, 'Open')),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: textColor,
                      side: const BorderSide(color: AppColors.mediumPurple),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppDimensions.roundedSmall,
                      ),
                    ),
                  ),
                ),
              if (onOpen != null && onShare != null)
                const SizedBox(width: AppDimensions.spaceS),
              if (onShare != null)
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      onShare!();
                    },
                    icon: const Icon(Icons.share_outlined, size: 16.0),
                    label: Text(context.tr(AppStrings.share, 'Share')),
                    style: ElevatedButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: AppDimensions.roundedSmall,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (outputPath != null) NextSteps(path: outputPath!, except: exceptNext),
        ],
      ),
    );
  }
}
