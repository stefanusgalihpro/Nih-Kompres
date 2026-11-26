import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/theme/text_styles.dart';

class SoftToolTile extends StatelessWidget {
  final String title;
  final String description;
  final IconData icon;
  final Color pastelColor;
  final VoidCallback onTap;

  const SoftToolTile({
    super.key,
    required this.title,
    required this.description,
    required this.icon,
    required this.pastelColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: AppDimensions.roundedLarge,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppDimensions.roundedLarge,
        splashColor: AppColors.deepMauve.withValues(alpha: 0.06),
        highlightColor: AppColors.deepMauve.withValues(alpha: 0.03),
        child: Ink(
          decoration: BoxDecoration(
            color: pastelColor.withValues(alpha: 0.45),
            borderRadius: AppDimensions.roundedLarge,
            border: Border.all(
              color: pastelColor.withValues(alpha: 0.9),
              width: 1.0,
            ),
            boxShadow: const [
              BoxShadow(
                color: AppColors.cardShadow,
                blurRadius: 10.0,
                offset: Offset(0, 3),
              ),
            ],
          ),
          padding: const EdgeInsets.all(AppDimensions.spaceM),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 38.0,
                    height: 38.0,
                    decoration: BoxDecoration(
                      color: AppColors.white,
                      borderRadius: AppDimensions.roundedSmall,
                    ),
                    child: Icon(
                      icon,
                      size: AppDimensions.iconM,
                      color: AppColors.deepMauve,
                    ),
                  ),
                  const Icon(
                    Icons.arrow_outward_rounded,
                    size: 16.0,
                    color: AppColors.deepMauve,
                  ),
                ],
              ),
              const SizedBox(height: AppDimensions.spaceM),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTextStyles.title.copyWith(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2.0),
                  Text(
                    description,
                    style: AppTextStyles.bodySmall.copyWith(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                      height: 1.25,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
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
