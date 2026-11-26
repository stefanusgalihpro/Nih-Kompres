import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/theme/text_styles.dart';
import 'widgets/quick_compress_card.dart';
import 'widgets/soft_tool_tile.dart';
import 'widgets/welcome_banner.dart';

class HomeScreen extends StatelessWidget {
  final VoidCallback? onSettingsTap;
  final VoidCallback? onCompressImageTap;
  final VoidCallback? onCompressPdfTap;
  final VoidCallback? onConvertImageTap;
  final VoidCallback? onImageToPdfTap;
  final VoidCallback? onMergePdfTap;

  const HomeScreen({
    super.key,
    this.onSettingsTap,
    this.onCompressImageTap,
    this.onCompressPdfTap,
    this.onConvertImageTap,
    this.onImageToPdfTap,
    this.onMergePdfTap,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.blushWhite,
      body: SafeArea(
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            // Header Bar
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.spaceL,
                  AppDimensions.spaceM,
                  AppDimensions.spaceL,
                  AppDimensions.spaceS,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppStrings.appName,
                          style: AppTextStyles.display.copyWith(
                            fontSize: 24.0,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.6,
                          ),
                        ),
                        const SizedBox(height: 2.0),
                        Text(
                          AppStrings.appTagline,
                          style: AppTextStyles.bodySmall.copyWith(
                            color: AppColors.mediumPurple,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    Material(
                      color: Colors.transparent,
                      shape: const CircleBorder(),
                      child: IconButton(
                        icon: Container(
                          padding: const EdgeInsets.all(AppDimensions.spaceS),
                          decoration: BoxDecoration(
                            color: AppColors.white,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppColors.divider,
                              width: 1.0,
                            ),
                          ),
                          child: const Icon(
                            Icons.settings_outlined,
                            color: AppColors.deepMauve,
                            size: AppDimensions.iconM,
                          ),
                        ),
                        onPressed: onSettingsTap,
                        tooltip: AppStrings.settingsTitle,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Welcome Section
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  AppDimensions.spaceL,
                  AppDimensions.spaceM,
                  AppDimensions.spaceL,
                  AppDimensions.spaceM,
                ),
                child: WelcomeBanner(),
              ),
            ),

            // Section: Quick Compress Header
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.spaceL,
                  AppDimensions.spaceL,
                  AppDimensions.spaceL,
                  AppDimensions.spaceM,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 4.0,
                      height: 18.0,
                      decoration: BoxDecoration(
                        color: AppColors.deepMauve,
                        borderRadius: BorderRadius.circular(2.0),
                      ),
                    ),
                    const SizedBox(width: AppDimensions.spaceS),
                    Text(
                      AppStrings.sectionQuickCompress,
                      style: AppTextStyles.headline.copyWith(
                        fontSize: 18.0,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Quick Compress Action Cards (2 Prominent Hero Cards)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppDimensions.spaceL),
                child: Column(
                  children: [
                    // 1. COMPRESS IMAGE (Lavender)
                    QuickCompressCard(
                      title: AppStrings.compressImageTitle,
                      description: AppStrings.compressImageDesc,
                      actionLabel: AppStrings.compressImageAction,
                      icon: Icons.photo_library_outlined,
                      backgroundColor: AppColors.lavender,
                      iconBadgeColor: AppColors.white,
                      onTap: onCompressImageTap ?? () {},
                    ),
                    const SizedBox(height: AppDimensions.spaceM),

                    // 2. COMPRESS PDF (Soft Pink)
                    QuickCompressCard(
                      title: AppStrings.compressPdfTitle,
                      description: AppStrings.compressPdfDesc,
                      actionLabel: AppStrings.compressPdfAction,
                      icon: Icons.picture_as_pdf_outlined,
                      backgroundColor: AppColors.softPink,
                      iconBadgeColor: AppColors.white,
                      onTap: onCompressPdfTap ?? () {},
                    ),
                  ],
                ),
              ),
            ),

            // Section: More Tools Header
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.spaceL,
                  AppDimensions.spaceXL,
                  AppDimensions.spaceL,
                  AppDimensions.spaceM,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 4.0,
                      height: 18.0,
                      decoration: BoxDecoration(
                        color: AppColors.mediumPurple,
                        borderRadius: BorderRadius.circular(2.0),
                      ),
                    ),
                    const SizedBox(width: AppDimensions.spaceS),
                    Text(
                      AppStrings.sectionMoreTools,
                      style: AppTextStyles.headline.copyWith(
                        fontSize: 18.0,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // More Tools: 2-Column Grid of Soft Pastel Tiles
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                AppDimensions.spaceL,
                0.0,
                AppDimensions.spaceL,
                AppDimensions.spaceXL,
              ),
              sliver: SliverGrid.count(
                crossAxisCount: 2,
                mainAxisSpacing: AppDimensions.spaceM,
                crossAxisSpacing: AppDimensions.spaceM,
                childAspectRatio: 1.25,
                children: [
                  SoftToolTile(
                    title: AppStrings.convertImageTitle,
                    description: AppStrings.convertImageDesc,
                    icon: Icons.transform_rounded,
                    pastelColor: AppColors.lilac,
                    onTap: onConvertImageTap ?? () {},
                  ),
                  SoftToolTile(
                    title: AppStrings.imageToPdfTitle,
                    description: AppStrings.imageToPdfDesc,
                    icon: Icons.collections_bookmark_outlined,
                    pastelColor: AppColors.lavender,
                    onTap: onImageToPdfTap ?? () {},
                  ),
                  SoftToolTile(
                    title: AppStrings.mergePdfTitle,
                    description: AppStrings.mergePdfDesc,
                    icon: Icons.call_merge_rounded,
                    pastelColor: AppColors.softPink,
                    onTap: onMergePdfTap ?? () {},
                  ),
                ],
              ),
            ),

            // Bottom Spacing
            const SliverToBoxAdapter(
              child: SizedBox(height: AppDimensions.spaceL),
            ),
          ],
        ),
      ),
    );
  }
}
