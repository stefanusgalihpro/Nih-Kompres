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
        itemCount: tools.length,
        separatorBuilder: (_, __) => const SizedBox(height: AppDimensions.spaceS),
        itemBuilder: (_, i) => ToolRow(tool: tools[i], index: i, onTap: () => onOpen(tools[i])),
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
