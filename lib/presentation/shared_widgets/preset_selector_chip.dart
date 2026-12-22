import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_dimensions.dart';
import '../../core/theme/text_styles.dart';

class PresetSelectorChip<T> extends StatelessWidget {
  final T value;
  final T groupValue;
  final String title;
  final String? subtitle;
  /// Bila diisi, chip tampil sebagai ikon besar dengan label di bawahnya.
  final IconData? icon;
  final ValueChanged<T> onSelected;

  const PresetSelectorChip({
    super.key,
    required this.value,
    required this.groupValue,
    required this.title,
    this.subtitle,
    this.icon,
    required this.onSelected,
  });

  bool get _isSelected => value == groupValue;

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.textPrimary(context);
    final subColor = AppColors.textSub(context);
    final selectedBg = AppColors.accentLavender(context);
    final unselectedBg = AppColors.card(context);

    return Material(
      color: Colors.transparent,
      borderRadius: AppDimensions.roundedMedium,
      child: InkWell(
        onTap: () => onSelected(value),
        borderRadius: AppDimensions.roundedMedium,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: EdgeInsets.symmetric(
            horizontal: icon != null ? AppDimensions.spaceXS : AppDimensions.spaceM,
            vertical: AppDimensions.spaceS + 2,
          ),
          decoration: BoxDecoration(
            color: _isSelected ? selectedBg : unselectedBg,
            borderRadius: AppDimensions.roundedMedium,
            border: Border.all(
              color: _isSelected ? AppColors.mediumPurple : AppColors.border(context),
              width: _isSelected ? 1.5 : 1.0,
            ),
          ),
          child: icon != null
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 28, color: _isSelected ? textColor : subColor),
                    const SizedBox(height: 4),
                    // Satu baris; di layar sempit huruf mengecil, tidak terpotong.
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        title,
                        maxLines: 1,
                        style: AppTextStyles.chip.copyWith(
                          fontSize: 13,
                          fontWeight: _isSelected ? FontWeight.w700 : FontWeight.w500,
                          color: textColor,
                        ),
                      ),
                    ),
                  ],
                )
              : Column(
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
                        color: _isSelected ? textColor : AppColors.textSub(context),
                        width: 1.5,
                      ),
                      color: _isSelected ? textColor : Colors.transparent,
                    ),
                    child: _isSelected
                        ? Center(
                            child: Icon(
                              Icons.check,
                              size: 10.0,
                              color: AppColors.isDark(context)
                                  ? AppColors.darkBackground
                                  : AppColors.white,
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(width: AppDimensions.spaceS),
                  Flexible(
                    child: Text(
                      title,
                      style: AppTextStyles.chip.copyWith(
                        fontWeight: _isSelected ? FontWeight.w700 : FontWeight.w500,
                        color: textColor,
                      ),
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
                    style: AppTextStyles.bodySmall.copyWith(
                      fontSize: 11.0,
                      color: subColor,
                    ),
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
