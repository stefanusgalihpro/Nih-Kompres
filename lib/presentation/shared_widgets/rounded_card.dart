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
    final isDark = AppColors.isDark(context);
    final bgColor = backgroundColor ?? AppColors.card(context);

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: AppDimensions.roundedLarge,
        boxShadow: isDark
            ? null
            : const [
                BoxShadow(
                  color: AppColors.cardShadow,
                  blurRadius: 16.0,
                  offset: Offset(0, 4),
                ),
              ],
      ),
      child: Material(
        color: bgColor,
        shape: RoundedRectangleBorder(
          borderRadius: AppDimensions.roundedLarge,
          side: border != null
              ? border!.top
              : BorderSide(color: AppColors.border(context), width: 1.0),
        ),
        clipBehavior: Clip.antiAlias,
        child: onTap != null
            ? InkWell(
                onTap: onTap,
                splashColor: AppColors.accentLavender(context).withValues(alpha: 0.4),
                highlightColor: AppColors.accentPink(context).withValues(alpha: 0.2),
                child: Padding(padding: padding, child: child),
              )
            : Padding(padding: padding, child: child),
      ),
    );
  }
}
