import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/theme/text_styles.dart';
import '../ktp_combine/ktp_combine_screen.dart';
import '../ocr/ocr_screen.dart';
import '../pas_foto/pas_foto_background_screen.dart';
import '../pdf_organize/pdf_organize_screen.dart';
import '../pdf_password/pdf_password_screen.dart';
import '../pdf_sign/pdf_sign_screen.dart';
import '../stamp/stamp_screen.dart';
import '../watermark_clean/watermark_clean_screen.dart';
import '../pdf_to_image/pdf_to_image_screen.dart';
import '../portal/portal_presets_screen.dart';
import 'home_shortcuts.dart';
import 'widgets/quick_compress_card.dart';
import 'widgets/soft_tool_tile.dart';

class HomeScreen extends ConsumerWidget {
  final VoidCallback? onSettingsTap;
  final VoidCallback? onCompressImageTap;
  final VoidCallback? onCompressPdfTap;
  final VoidCallback? onConvertImageTap;
  final VoidCallback? onCropRotateTap;
  final VoidCallback? onExifCleanerTap;
  final VoidCallback? onScanDocumentTap;
  final VoidCallback? onImageToPdfTap;
  final VoidCallback? onMergePdfTap;
  final VoidCallback? onSplitPdfTap;

  const HomeScreen({
    super.key,
    this.onSettingsTap,
    this.onCompressImageTap,
    this.onCompressPdfTap,
    this.onConvertImageTap,
    this.onCropRotateTap,
    this.onExifCleanerTap,
    this.onScanDocumentTap,
    this.onImageToPdfTap,
    this.onMergePdfTap,
    this.onSplitPdfTap,
  });

  void _push(BuildContext context, Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

  void _openTool(BuildContext context, HomeTool tool) {
    final VoidCallback? action = switch (tool) {
      HomeTool.compressImage => onCompressImageTap,
      HomeTool.compressPdf => onCompressPdfTap,
      HomeTool.portal => () => _push(context, const PortalPresetsScreen()),
      HomeTool.scan => onScanDocumentTap,
      HomeTool.convert => onConvertImageTap,
      HomeTool.crop => onCropRotateTap,
      HomeTool.exif => onExifCleanerTap,
      HomeTool.ktp => () => _push(context, const KtpCombineScreen()),
      HomeTool.imageToPdf => onImageToPdfTap,
      HomeTool.merge => onMergePdfTap,
      HomeTool.split => onSplitPdfTap,
      HomeTool.pdfToImage => () => _push(context, const PdfToImageScreen()),
      HomeTool.stamp => () => _push(context, const StampScreen()),
      HomeTool.cleanMark => () => _push(context, const WatermarkCleanScreen()),
      HomeTool.sign => () => _push(context, const PdfSignScreen()),
      HomeTool.password => () => _push(context, const PdfPasswordScreen()),
      HomeTool.organize => () => _push(context, const PdfOrganizeScreen()),
      HomeTool.ocr => () => _push(context, const OcrScreen()),
      HomeTool.pasFotoBg => () => _push(context, const PasFotoBackgroundScreen()),
    };
    action?.call();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shortcuts = ref.watch(homeShortcutsProvider);
    final textColor = AppColors.textPrimary(context);
    final subColor = AppColors.textSub(context);

    return Scaffold(
      backgroundColor: AppColors.bg(context),
      body: SafeArea(
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            // Compact Brand Header with Custom Logo
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.spaceL,
                  AppDimensions.spaceM,
                  AppDimensions.spaceL,
                  AppDimensions.spaceS,
                ),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12.0),
                      child: Image.asset(
                        'assets/icon/app_logo.png',
                        width: 40.0,
                        height: 40.0,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          width: 40.0,
                          height: 40.0,
                          decoration: BoxDecoration(
                            color: AppColors.accentLavender(context),
                            borderRadius: BorderRadius.circular(12.0),
                          ),
                          child: Icon(Icons.compress_rounded, color: textColor),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppDimensions.spaceM),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppStrings.appName,
                            style: AppTextStyles.headline.copyWith(
                              fontSize: 20.0,
                              fontWeight: FontWeight.w800,
                              color: textColor,
                            ),
                          ),
                          Text(
                            AppStrings.appTagline,
                            style: AppTextStyles.bodySmall.copyWith(
                              fontSize: 11.5,
                              color: subColor,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: onSettingsTap,
                      tooltip: AppStrings.settingsTitle,
                      icon: Container(
                        padding: const EdgeInsets.all(8.0),
                        decoration: BoxDecoration(
                          color: AppColors.card(context),
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.border(context)),
                        ),
                        child: Icon(
                          Icons.tune_rounded,
                          size: 20.0,
                          color: textColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Section: Utama (2-Column Side-by-Side Hero Cards)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.spaceL,
                  AppDimensions.spaceM,
                  AppDimensions.spaceL,
                  AppDimensions.spaceS,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        AppStrings.sectionQuickCompress,
                        style: AppTextStyles.title.copyWith(
                          fontSize: 15.0,
                          fontWeight: FontWeight.w700,
                          color: textColor,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => ShortcutEditorSheet.show(context),
                      icon: Icon(Icons.edit_outlined, size: 16.0, color: subColor),
                      label: Text('Atur', style: AppTextStyles.bodySmall.copyWith(color: subColor, fontWeight: FontWeight.w600)),
                      style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppDimensions.spaceL),
                child: _ShortcutGrid(
                  tools: shortcuts,
                  onTap: (t) => _openTool(context, t),
                ),
              ),
            ),

            // Section: Siapin Berkas (pendaftaran & dokumen)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.spaceL,
                  AppDimensions.spaceL,
                  AppDimensions.spaceL,
                  AppDimensions.spaceS,
                ),
                child: Text(
                  'Siapin Berkas',
                  style: AppTextStyles.title.copyWith(
                    fontSize: 15.0,
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: AppDimensions.spaceL),
              sliver: SliverGrid.count(
                crossAxisCount: 2,
                mainAxisSpacing: AppDimensions.spaceS + 2,
                crossAxisSpacing: AppDimensions.spaceS + 2,
                childAspectRatio: 1.85,
                children: [
                  SoftToolTile(
                    title: 'Berkas Portal',
                    description: 'CPNS, Prakerja, lamaran',
                    icon: Icons.assignment_turned_in_outlined,
                    lightTint: AppColors.softPink,
                    darkTint: AppColors.darkPink,
                    onTap: () => _push(context, const PortalPresetsScreen()),
                  ),
                  SoftToolTile(
                    title: AppStrings.scanDocumentTitle,
                    description: AppStrings.scanDocumentDesc,
                    icon: Icons.document_scanner_outlined,
                    lightTint: AppColors.lavender,
                    darkTint: AppColors.darkLavender,
                    onTap: onScanDocumentTap ?? () {},
                  ),
                  SoftToolTile(
                    title: HomeTool.stamp.title,
                    description: HomeTool.stamp.description,
                    icon: HomeTool.stamp.icon,
                    lightTint: AppColors.lavender,
                    darkTint: AppColors.darkLavender,
                    onTap: () => _push(context, const StampScreen()),
                  ),
                  SoftToolTile(
                    title: HomeTool.cleanMark.title,
                    description: HomeTool.cleanMark.description,
                    icon: HomeTool.cleanMark.icon,
                    lightTint: AppColors.softPink,
                    darkTint: AppColors.darkPink,
                    onTap: () => _push(context, const WatermarkCleanScreen()),
                  ),
                ],
              ),
            ),

            // Section: Alat Gambar
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.spaceL,
                  AppDimensions.spaceL,
                  AppDimensions.spaceL,
                  AppDimensions.spaceS,
                ),
                child: Text(
                  AppStrings.sectionImageTools,
                  style: AppTextStyles.title.copyWith(
                    fontSize: 15.0,
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: AppDimensions.spaceL),
              sliver: SliverGrid.count(
                crossAxisCount: 2,
                mainAxisSpacing: AppDimensions.spaceS + 2,
                crossAxisSpacing: AppDimensions.spaceS + 2,
                childAspectRatio: 1.85,
                children: [
                  SoftToolTile(
                    title: AppStrings.convertImageTitle,
                    description: AppStrings.convertImageDesc,
                    icon: Icons.transform_rounded,
                    lightTint: AppColors.lilac.withValues(alpha: 0.6),
                    darkTint: AppColors.darkLilac,
                    onTap: onConvertImageTap ?? () {},
                  ),
                  SoftToolTile(
                    title: AppStrings.cropRotateTitle,
                    description: AppStrings.cropRotateDesc,
                    icon: Icons.crop_rotate_rounded,
                    lightTint: AppColors.lavender,
                    darkTint: AppColors.darkLavender,
                    onTap: onCropRotateTap ?? () {},
                  ),
                  SoftToolTile(
                    title: AppStrings.exifCleanerTitle,
                    description: AppStrings.exifCleanerDesc,
                    icon: Icons.privacy_tip_outlined,
                    lightTint: AppColors.softPink,
                    darkTint: AppColors.darkPink,
                    onTap: onExifCleanerTap ?? () {},
                  ),
                  SoftToolTile(
                    title: 'KTP Depan-Belakang',
                    description: 'Satu halaman siap unggah',
                    icon: Icons.badge_outlined,
                    lightTint: AppColors.lavender,
                    darkTint: AppColors.darkLavender,
                    onTap: () => _push(context, const KtpCombineScreen()),
                  ),
                  SoftToolTile(
                    title: HomeTool.pasFotoBg.title,
                    description: HomeTool.pasFotoBg.description,
                    icon: HomeTool.pasFotoBg.icon,
                    lightTint: AppColors.softPink,
                    darkTint: AppColors.darkPink,
                    onTap: () => _push(context, const PasFotoBackgroundScreen()),
                  ),
                  SoftToolTile(
                    title: HomeTool.ocr.title,
                    description: HomeTool.ocr.description,
                    icon: HomeTool.ocr.icon,
                    lightTint: AppColors.lavender,
                    darkTint: AppColors.darkLavender,
                    onTap: () => _push(context, const OcrScreen()),
                  ),
                ],
              ),
            ),

            // Section: Alat Dokumen PDF
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.spaceL,
                  AppDimensions.spaceL,
                  AppDimensions.spaceL,
                  AppDimensions.spaceS,
                ),
                child: Text(
                  AppStrings.sectionPdfTools,
                  style: AppTextStyles.title.copyWith(
                    fontSize: 15.0,
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                AppDimensions.spaceL,
                0.0,
                AppDimensions.spaceL,
                AppDimensions.spaceXL,
              ),
              sliver: SliverGrid.count(
                crossAxisCount: 2,
                mainAxisSpacing: AppDimensions.spaceS + 2,
                crossAxisSpacing: AppDimensions.spaceS + 2,
                childAspectRatio: 1.85,
                children: [
                  SoftToolTile(
                    title: AppStrings.imageToPdfTitle,
                    description: AppStrings.imageToPdfDesc,
                    icon: Icons.collections_bookmark_outlined,
                    lightTint: AppColors.softPink,
                    darkTint: AppColors.darkPink,
                    onTap: onImageToPdfTap ?? () {},
                  ),
                  SoftToolTile(
                    title: AppStrings.mergePdfTitle,
                    description: AppStrings.mergePdfDesc,
                    icon: Icons.call_merge_rounded,
                    lightTint: AppColors.lilac.withValues(alpha: 0.6),
                    darkTint: AppColors.darkLilac,
                    onTap: onMergePdfTap ?? () {},
                  ),
                  SoftToolTile(
                    title: AppStrings.splitPdfTitle,
                    description: AppStrings.splitPdfDesc,
                    icon: Icons.content_cut_rounded,
                    lightTint: AppColors.lavender,
                    darkTint: AppColors.darkLavender,
                    onTap: onSplitPdfTap ?? () {},
                  ),
                  SoftToolTile(
                    title: 'PDF ke Gambar',
                    description: 'Tiap halaman jadi JPG',
                    icon: Icons.image_outlined,
                    lightTint: AppColors.softPink,
                    darkTint: AppColors.darkPink,
                    onTap: () => _push(context, const PdfToImageScreen()),
                  ),
                  SoftToolTile(
                    title: HomeTool.sign.title,
                    description: HomeTool.sign.description,
                    icon: HomeTool.sign.icon,
                    lightTint: AppColors.lavender,
                    darkTint: AppColors.darkLavender,
                    onTap: () => _push(context, const PdfSignScreen()),
                  ),
                  SoftToolTile(
                    title: HomeTool.password.title,
                    description: HomeTool.password.description,
                    icon: HomeTool.password.icon,
                    lightTint: AppColors.softPink,
                    darkTint: AppColors.darkPink,
                    onTap: () => _push(context, const PdfPasswordScreen()),
                  ),
                  SoftToolTile(
                    title: HomeTool.organize.title,
                    description: HomeTool.organize.description,
                    icon: HomeTool.organize.icon,
                    lightTint: AppColors.lavender,
                    darkTint: AppColors.darkLavender,
                    onTap: () => _push(context, const PdfOrganizeScreen()),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kartu shortcut: dua per baris, warna lavender dan pink bergantian
/// (palet terkunci). Baris ganjil terakhir melebar penuh.
class _ShortcutGrid extends StatelessWidget {
  final List<HomeTool> tools;
  final ValueChanged<HomeTool> onTap;
  const _ShortcutGrid({required this.tools, required this.onTap});

  Widget _card(int i) {
    final t = tools[i];
    // Pola papan catur: tetangga selalu beda warna.
    final pink = ((i ~/ 2) + i % 2).isOdd;
    return QuickCompressCard(
      title: t.cardTitle,
      description: t.description,
      icon: t.icon,
      lightBackgroundColor: pink ? AppColors.softPink : AppColors.lavender,
      darkBackgroundColor: pink ? AppColors.darkPink : AppColors.darkLavender,
      onTap: () => onTap(t),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < tools.length; i += 2) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: AppDimensions.spaceM));
      rows.add(IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _card(i)),
            if (i + 1 < tools.length) ...[
              const SizedBox(width: AppDimensions.spaceM),
              Expanded(child: _card(i + 1)),
            ],
          ],
        ),
      ));
    }
    return Column(children: rows);
  }
}
