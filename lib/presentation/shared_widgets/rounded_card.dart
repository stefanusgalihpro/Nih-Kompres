import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_dimensions.dart';

class RoundedCard extends StatelessWidget {
  final Widget child;
  final Color? backgroundColor;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Border? border;
  final double? width;
  final double? height;

  const RoundedCard({
    super.key,
    required this.child,
    this.backgroundColor,
    this.padding = const EdgeInsets.all(AppDimensions.spaceM),
    this.onTap,
    this.border,
    this.width,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    final cardContent = Container(
      width: width,
      height: height,
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor ?? AppColors.white,
        borderRadius: AppDimensions.roundedLarge,
        border: border ?? Border.all(color: AppColors.divider, width: 1.0),
        boxShadow: const [
          BoxShadow(
            color: AppColors.cardShadow,
            blurRadius: 16.0,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );

    if (onTap != null) {
      return Material(
        color: Colors.transparent,
        borderRadius: AppDimensions.roundedLarge,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppDimensions.roundedLarge,
          splashColor: AppColors.lavender.withValues(alpha: 0.4),
          highlightColor: AppColors.softPink.withValues(alpha: 0.2),
          child: cardContent,
        ),
      );
    }

    return cardContent;
  }
}
