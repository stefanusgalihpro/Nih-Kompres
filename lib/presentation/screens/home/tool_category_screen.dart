import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/theme/text_styles.dart';
import '../../shared_widgets/custom_app_bar.dart';
import 'home_shortcuts.dart';

/// Daftar alat dalam satu kategori.
class ToolCategoryScreen extends StatelessWidget {
  final ToolGroup group;
  final ValueChanged<HomeTool> onOpen;
  const ToolCategoryScreen({super.key, required this.group, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final tools = group.tools;
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: CustomAppBar(title: group.labelOf(context)),
      body: ListView.separated(
        padding: const EdgeInsets.all(AppDimensions.spaceL),
        itemCount: (tools.length + 1) ~/ 2,
        separatorBuilder: (_, __) => const SizedBox(height: AppDimensions.spaceM),
        itemBuilder: (_, row) {
          final i = row * 2;
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: ToolTile(tool: tools[i], index: i, onTap: () => onOpen(tools[i]))),
                const SizedBox(width: AppDimensions.spaceM),
                Expanded(
                  child: i + 1 < tools.length
                      ? ToolTile(tool: tools[i + 1], index: i + 1, onTap: () => onOpen(tools[i + 1]))
                      : const SizedBox(),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Satu baris alat: ikon, nama, dan satu frasa penjelasan.
class ToolRow extends StatelessWidget {
  final HomeTool tool;
  final int index;
  final VoidCallback onTap;
  const ToolRow({super.key, required this.tool, required this.index, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final pink = index.isOdd;
    final tint = pink
        ? (isDark ? AppColors.darkPink : AppColors.softPink)
        : (isDark ? AppColors.darkLavender : AppColors.lavender);
    final text = AppColors.textPrimary(context);
    final sub = AppColors.textSub(context);
    return Material(
      color: AppColors.card(context),
      shape: RoundedRectangleBorder(
        borderRadius: AppDimensions.roundedMedium,
        side: BorderSide(color: AppColors.border(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(color: tint, borderRadius: AppDimensions.roundedSmall),
                child: Icon(tool.icon, size: 22, color: text),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tool.titleOf(context),
                        style: AppTextStyles.title.copyWith(fontSize: 14.5, fontWeight: FontWeight.w700, color: text)),
                    const SizedBox(height: 2),
                    Text(tool.descriptionOf(context),
                        style: AppTextStyles.bodySmall.copyWith(fontSize: 12, color: sub, height: 1.3)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right_rounded, color: sub),
            ],
          ),
        ),
      ),
    );
  }
}

/// Kartu alat untuk kisi kategori: ikon besar, nama, satu frasa penjelasan.
class ToolTile extends StatelessWidget {
  final HomeTool tool;
  final int index;
  final VoidCallback onTap;
  const ToolTile({super.key, required this.tool, required this.index, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    // Pola papan catur, sama seperti Beranda.
    final pink = ((index ~/ 2) + index % 2).isOdd;
    final tint = pink
        ? (isDark ? AppColors.darkPink : AppColors.softPink)
        : (isDark ? AppColors.darkLavender : AppColors.lavender);
    final text = AppColors.textPrimary(context);
    return Material(
      color: AppColors.card(context),
      shape: RoundedRectangleBorder(
        borderRadius: AppDimensions.roundedLarge,
        side: BorderSide(color: AppColors.border(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(color: tint, borderRadius: AppDimensions.roundedMedium),
                child: Icon(tool.icon, size: 26, color: text),
              ),
              const SizedBox(height: 12),
              Text(tool.titleOf(context),
                  style: AppTextStyles.title.copyWith(fontSize: 14, fontWeight: FontWeight.w700, color: text, height: 1.2)),
              const SizedBox(height: 4),
              Text(tool.descriptionOf(context),
                  style: AppTextStyles.bodySmall
                      .copyWith(fontSize: 11.5, color: AppColors.textSub(context), height: 1.3)),
            ],
          ),
        ),
      ),
    );
  }
}
