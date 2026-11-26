import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/theme/text_styles.dart';

class QuickCompressCard extends StatelessWidget {
  final String title;
  final String description;
  final String actionLabel;
  final IconData icon;
  final Color backgroundColor;
  final Color iconBadgeColor;
  final VoidCallback onTap;

  const QuickCompressCard({
    super.key,
    required this.title,
    required this.description,
    required this.actionLabel,
    required this.icon,
    required this.backgroundColor,
    required this.iconBadgeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: AppDimensions.roundedExtraLarge,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppDimensions.roundedExtraLarge,
        splashColor: AppColors.deepMauve.withValues(alpha: 0.08),
        highlightColor: AppColors.deepMauve.withValues(alpha: 0.04),
        child: Ink(
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: AppDimensions.roundedExtraLarge,
            boxShadow: const [
              BoxShadow(
                color: AppColors.cardShadow,
                blurRadius: 18.0,
                offset: Offset(0, 6),
              ),
            ],
            border: Border.all(
              color: AppColors.white.withValues(alpha: 0.8),
              width: 1.5,
            ),
          ),
          padding: const EdgeInsets.all(AppDimensions.spaceL),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 54.0,
                    height: 54.0,
                    decoration: BoxDecoration(
                      color: iconBadgeColor,
                      borderRadius: AppDimensions.roundedMedium,
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.cardShadow.withValues(alpha: 0.08),
                          blurRadius: 8.0,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Icon(
                      icon,
                      size: AppDimensions.iconL,
                      color: AppColors.deepMauve,
                    ),
                  ),
                  Container(
                    width: 40.0,
                    height: 40.0,
                    decoration: BoxDecoration(
                      color: AppColors.white.withValues(alpha: 0.85),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.arrow_forward_rounded,
                      size: AppDimensions.iconM,
                      color: AppColors.deepMauve,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppDimensions.spaceL),
              Text(
                title,
                style: AppTextStyles.headline.copyWith(
                  fontSize: 19.0,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppDimensions.spaceXS),
              Text(
                description,
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.deepMauve.withValues(alpha: 0.75),
                  height: 1.35,
                ),
              ),
              const SizedBox(height: AppDimensions.spaceM),
              Row(
                children: [
                  Text(
                    actionLabel,
                    style: AppTextStyles.button.copyWith(
                      color: AppColors.deepMauve,
                      fontSize: 13.0,
                    ),
                  ),
                  const SizedBox(width: AppDimensions.spaceXS),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 18.0,
                    color: AppColors.deepMauve,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
