import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_dimensions.dart';
import '../../core/l10n/app_lang.dart';
import '../../core/theme/text_styles.dart';

class CustomAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final List<Widget>? actions;
  /// null = otomatis: tampil bila layar ini bisa ditutup.
  final bool? showBackButton;
  final VoidCallback? onBackTap;

  const CustomAppBar({
    super.key,
    required this.title,
    this.actions,
    this.showBackButton,
    this.onBackTap,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.textPrimary(context);
    final showBack = showBackButton ?? (ModalRoute.of(context)?.canPop ?? false);
    return SafeArea(
      child: Container(
        height: preferredSize.height,
        padding: const EdgeInsets.symmetric(horizontal: AppDimensions.spaceM),
        child: Row(
          children: [
            if (showBack)
              IconButton(
                tooltip: context.tr('Kembali', 'Back'),
                icon: Icon(
                  Icons.arrow_back_ios_new_rounded,
                  size: 20.0,
                  color: textColor,
                ),
                onPressed: onBackTap ?? () => Navigator.of(context).maybePop(),
              )
            else
              const SizedBox(width: AppDimensions.spaceXS),
            Expanded(
              // Judul panjang diperkecil, tidak dipotong.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  title,
                  maxLines: 1,
                  style: AppTextStyles.headline.copyWith(color: textColor),
                ),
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
