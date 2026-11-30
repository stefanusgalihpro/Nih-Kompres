import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/theme/text_styles.dart';

class QuickCompressCard extends StatelessWidget {
  final String title;
  final String description;
  final IconData icon;
  final Color lightBackgroundColor;
  final Color darkBackgroundColor;
  final VoidCallback onTap;

  const QuickCompressCard({
    super.key,
    required this.title,
    required this.description,
    required this.icon,
    required this.lightBackgroundColor,
    required this.darkBackgroundColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final bgColor = isDark ? darkBackgroundColor : lightBackgroundColor;
    final textColor = AppColors.textPrimary(context);
    final subColor = AppColors.textSub(context);

    return Material(
      color: Colors.transparent,
      borderRadius: AppDimensions.roundedLarge,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppDimensions.roundedLarge,
        child: Ink(
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: AppDimensions.roundedLarge,
            border: Border.all(
              color: isDark
                  ? AppColors.darkDivider
                  : AppColors.white.withValues(alpha: 0.85),
              width: 1.2,
            ),
            boxShadow: isDark
                ? null
                : const [
                    BoxShadow(
                      color: AppColors.cardShadow,
                      blurRadius: 14.0,
                      offset: Offset(0, 5),
                    ),
                  ],
          ),
          padding: const EdgeInsets.all(AppDimensions.spaceM),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 44.0,
                    height: 44.0,
                    decoration: BoxDecoration(
                      color: AppColors.card(context),
                      borderRadius: AppDimensions.roundedMedium,
                    ),
                    child: Icon(icon, size: 24.0, color: textColor),
                  ),
                  Container(
                    width: 32.0,
                    height: 32.0,
                    decoration: BoxDecoration(
                      color: AppColors.card(context).withValues(alpha: 0.75),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.arrow_forward_rounded,
                      size: 16.0,
                      color: textColor,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppDimensions.spaceM),
              Text(
                title,
                style: AppTextStyles.title.copyWith(
                  fontSize: 16.0,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 3.0),
              Text(
                description,
                style: AppTextStyles.bodySmall.copyWith(
                  fontSize: 11.5,
                  color: subColor,
                  height: 1.3,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
