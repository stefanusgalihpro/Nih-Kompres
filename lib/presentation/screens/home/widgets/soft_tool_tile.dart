import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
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
                      blurRadius: 8.0,
                      offset: Offset(0, 2),
                    ),
                  ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 10.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 40.0,
                height: 40.0,
                decoration: BoxDecoration(
                  color: tint,
                  borderRadius: AppDimensions.roundedSmall,
                ),
                child: Icon(icon, size: 21.0, color: textColor),
              ),
              const SizedBox(width: 10.0),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      style: AppTextStyles.title.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                        height: 1.2,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2.0),
                    Text(
                      description,
                      style: AppTextStyles.bodySmall.copyWith(
                        fontSize: 10.5,
                        color: subColor,
                        height: 1.15,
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
