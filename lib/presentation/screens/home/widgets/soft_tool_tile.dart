import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/theme/text_styles.dart';

class SoftToolTile extends StatelessWidget {
  final String title;
  final String description;
  final IconData icon;
  final Color lightTint;
  final Color darkTint;
  final VoidCallback onTap;

  const SoftToolTile({
    super.key,
    required this.title,
    required this.description,
    required this.icon,
    required this.lightTint,
    required this.darkTint,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final tint = isDark ? darkTint : lightTint;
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
            color: AppColors.card(context),
            borderRadius: AppDimensions.roundedLarge,
            border: Border.all(color: AppColors.border(context), width: 1.0),
            boxShadow: isDark
                ? null
                : const [
                    BoxShadow(
                      color: AppColors.cardShadow,
                      blurRadius: 10.0,
                      offset: Offset(0, 3),
                    ),
                  ],
          ),
          padding: const EdgeInsets.all(AppDimensions.spaceM),
          child: Row(
            children: [
              Container(
                width: 42.0,
                height: 42.0,
                decoration: BoxDecoration(
                  color: tint,
                  borderRadius: AppDimensions.roundedSmall,
                ),
                child: Icon(icon, size: 22.0, color: textColor),
              ),
              const SizedBox(width: AppDimensions.spaceM),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      style: AppTextStyles.title.copyWith(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2.0),
                    Text(
                      description,
                      style: AppTextStyles.bodySmall.copyWith(
                        fontSize: 11.0,
                        color: subColor,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
