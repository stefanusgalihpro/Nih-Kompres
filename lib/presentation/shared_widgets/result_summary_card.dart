import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_dimensions.dart';
import '../../core/constants/app_strings.dart';
import '../../core/theme/text_styles.dart';
import '../../core/utils/file_size_formatter.dart';
import 'rounded_card.dart';

class ResultSummaryCard extends StatelessWidget {
  final String fileName;
  final int originalBytes;
  final int resultBytes;
  final String? qualityNotice;
  final VoidCallback? onOpen;
  final VoidCallback? onShare;

  const ResultSummaryCard({
    super.key,
    required this.fileName,
    required this.originalBytes,
    required this.resultBytes,
    this.qualityNotice,
    this.onOpen,
    this.onShare,
  });

  @override
  Widget build(BuildContext context) {
    final reduction = FileSizeFormatter.calculateReductionPercentage(
      originalBytes,
      resultBytes,
    );

    return RoundedCard(
      padding: const EdgeInsets.all(AppDimensions.spaceL),
      backgroundColor: AppColors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  fileName,
                  style: AppTextStyles.title.copyWith(fontSize: 15.0),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (reduction > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppDimensions.spaceS + 2,
                    vertical: AppDimensions.spaceXS,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.softPink,
                    borderRadius: AppDimensions.roundedSmall,
                    border: Border.all(color: AppColors.mediumPurple.withValues(alpha: 0.3)),
                  ),
                  child: Text(
                    '${AppStrings.savedSpace} ${reduction.toStringAsFixed(0)}%',
                    style: AppTextStyles.badge.copyWith(
                      color: AppColors.deepMauve,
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
              color: AppColors.blushWhite,
              borderRadius: AppDimensions.roundedMedium,
              border: Border.all(color: AppColors.divider),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Column(
                  children: [
                    Text(
                      AppStrings.originalSize,
                      style: AppTextStyles.bodySmall,
                    ),
                    const SizedBox(height: 2.0),
                    Text(
                      FileSizeFormatter.formatBytes(originalBytes),
                      style: AppTextStyles.title.copyWith(
                        fontSize: 14.5,
                        color: AppColors.textSecondary,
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
                      AppStrings.resultSize,
                      style: AppTextStyles.bodySmall.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.deepMauve,
                      ),
                    ),
                    const SizedBox(height: 2.0),
                    Text(
                      FileSizeFormatter.formatBytes(resultBytes),
                      style: AppTextStyles.headline.copyWith(
                        fontSize: 15.5,
                        color: AppColors.deepMauve,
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
                    style: AppTextStyles.bodySmall.copyWith(fontSize: 11.0),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: AppDimensions.spaceM),
          Row(
            children: [
              if (onOpen != null)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onOpen,
                    icon: const Icon(Icons.visibility_outlined, size: 16.0),
                    label: const Text(AppStrings.open),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.deepMauve,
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
                    onPressed: onShare,
                    icon: const Icon(Icons.share_outlined, size: 16.0),
                    label: const Text(AppStrings.share),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.deepMauve,
                      foregroundColor: AppColors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: AppDimensions.roundedSmall,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
