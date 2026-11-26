import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_dimensions.dart';
import '../../core/theme/text_styles.dart';

class CustomAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final List<Widget>? actions;
  final bool showBackButton;
  final VoidCallback? onBackTap;

  const CustomAppBar({
    super.key,
    required this.title,
    this.actions,
    this.showBackButton = false,
    this.onBackTap,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        height: preferredSize.height,
        padding: const EdgeInsets.symmetric(horizontal: AppDimensions.spaceM),
        child: Row(
          children: [
            if (showBackButton)
              IconButton(
                icon: const Icon(
                  Icons.arrow_back_ios_new_rounded,
                  size: AppDimensions.iconM,
                  color: AppColors.deepMauve,
                ),
                onPressed: onBackTap ?? () => Navigator.of(context).maybePop(),
              )
            else
              const SizedBox(width: AppDimensions.spaceXS),
            Expanded(
              child: Text(
                title,
                style: AppTextStyles.headline,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (actions != null) ...actions!,
          ],
        ),
      ),
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(60.0);
}
