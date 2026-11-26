import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_dimensions.dart';
import '../../core/theme/text_styles.dart';

class PresetSelectorChip<T> extends StatelessWidget {
  final T value;
  final T groupValue;
  final String title;
  final String? subtitle;
  final ValueChanged<T> onSelected;

  const PresetSelectorChip({
    super.key,
    required this.value,
    required this.groupValue,
    required this.title,
    this.subtitle,
    required this.onSelected,
  });

  bool get _isSelected => value == groupValue;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: AppDimensions.roundedMedium,
      child: InkWell(
        onTap: () => onSelected(value),
        borderRadius: AppDimensions.roundedMedium,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(
            horizontal: AppDimensions.spaceM,
            vertical: AppDimensions.spaceS + 2,
          ),
          decoration: BoxDecoration(
            color: _isSelected ? AppColors.lavender : AppColors.white,
            borderRadius: AppDimensions.roundedMedium,
            border: Border.all(
              color: _isSelected ? AppColors.mediumPurple : AppColors.divider,
              width: _isSelected ? 1.5 : 1.0,
            ),
            boxShadow: _isSelected
                ? [
                    BoxShadow(
                      color: AppColors.mediumPurple.withValues(alpha: 0.15),
                      blurRadius: 8.0,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 14.0,
                    height: 14.0,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _isSelected ? AppColors.deepMauve : AppColors.textMuted,
                        width: 1.5,
                      ),
                      color: _isSelected ? AppColors.deepMauve : Colors.transparent,
                    ),
                    child: _isSelected
                        ? const Center(
                            child: Icon(
                              Icons.check,
                              size: 10.0,
                              color: AppColors.white,
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(width: AppDimensions.spaceS),
                  Text(
                    title,
                    style: AppTextStyles.chip.copyWith(
                      fontWeight: _isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: AppColors.deepMauve,
                    ),
                  ),
                ],
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2.0),
                Padding(
                  padding: const EdgeInsets.only(left: 22.0),
                  child: Text(
                    subtitle!,
                    style: AppTextStyles.bodySmall.copyWith(fontSize: 11.0),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
