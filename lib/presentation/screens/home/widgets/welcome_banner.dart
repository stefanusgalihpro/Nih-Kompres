import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/theme/text_styles.dart';

class WelcomeBanner extends StatelessWidget {
  const WelcomeBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppDimensions.spaceL),
      decoration: BoxDecoration(
        color: AppColors.lavender.withValues(alpha: 0.35),
        borderRadius: AppDimensions.roundedLarge,
        border: Border.all(
          color: AppColors.lavender.withValues(alpha: 0.7),
          width: 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(AppDimensions.spaceS),
                decoration: BoxDecoration(
                  color: AppColors.lavender,
                  borderRadius: AppDimensions.roundedSmall,
                ),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  color: AppColors.deepMauve,
                  size: AppDimensions.iconS,
                ),
              ),
              const SizedBox(width: AppDimensions.spaceM),
              Text(
                AppStrings.welcomeGreeting,
                style: AppTextStyles.title.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDimensions.spaceM),
          Text(
            AppStrings.welcomeMessage,
            style: AppTextStyles.subtitle.copyWith(
              color: AppColors.deepMauve.withValues(alpha: 0.85),
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}
