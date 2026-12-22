import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/l10n/app_lang.dart';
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
import '../word_to_pdf/word_to_pdf_screen.dart';
import '../pdf_viewer/pdf_viewer_screen.dart';
import '../portal/portal_presets_screen.dart';
import 'home_shortcuts.dart';
import 'widgets/quick_compress_card.dart';
import 'tool_category_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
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

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Widget _sectionTitle(String label, Color color, {Widget? trailing}) => SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              AppDimensions.spaceL, AppDimensions.spaceM, AppDimensions.spaceL, AppDimensions.spaceXS),
          child: Row(
            children: [
              Expanded(
                child: Text(label,
                    style: AppTextStyles.title.copyWith(fontSize: 15.0, fontWeight: FontWeight.w700, color: color)),
              ),
              if (trailing != null) trailing,
            ],
          ),
        ),
      );

  void _openGroup(BuildContext context, ToolGroup g) => _push(
        context,
        ToolCategoryScreen(group: g, onOpen: (t) => _openTool(context, t)),
      );

  void _push(BuildContext context, Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

  void _openTool(BuildContext context, HomeTool tool) {
    final VoidCallback? action = switch (tool) {
      HomeTool.compressImage => widget.onCompressImageTap,
      HomeTool.compressPdf => widget.onCompressPdfTap,
      HomeTool.portal => () => _push(context, const PortalPresetsScreen()),
      HomeTool.scan => widget.onScanDocumentTap,
      HomeTool.convert => widget.onConvertImageTap,
      HomeTool.crop => widget.onCropRotateTap,
      HomeTool.exif => widget.onExifCleanerTap,
      HomeTool.ktp => () => _push(context, const KtpCombineScreen()),
      HomeTool.imageToPdf => widget.onImageToPdfTap,
      HomeTool.merge => widget.onMergePdfTap,
      HomeTool.split => widget.onSplitPdfTap,
      HomeTool.pdfToImage => () => _push(context, const PdfToImageScreen()),
      HomeTool.wordToPdf => () => _push(context, const WordToPdfScreen()),
      HomeTool.stamp => () => _push(context, const StampScreen()),
      HomeTool.cleanMark => () => _push(context, const WatermarkCleanScreen()),
      HomeTool.sign => () => _push(context, const PdfSignScreen()),
      HomeTool.password => () => _push(context, const PdfPasswordScreen()),
      HomeTool.organize => () => _push(context, const PdfOrganizeScreen()),
      HomeTool.ocr => () => _push(context, const OcrScreen()),
      HomeTool.viewPdf => () => _push(context, const PdfViewerScreen()),
      HomeTool.pasFotoBg => () => _push(context, const PasFotoBackgroundScreen()),
    };
    action?.call();
  }

  @override
  Widget build(BuildContext context) {
    final found = [for (final t in HomeTool.values) if (t.matches(_query)) t];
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
                            context.tr(AppStrings.appTagline, AppStrings.appTaglineEn),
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
                      onPressed: widget.onSettingsTap,
                      tooltip: context.tr('Pengaturan', 'Settings'),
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

            // Pencarian alat
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppDimensions.spaceL, AppDimensions.spaceM, AppDimensions.spaceL, 0),
                child: TextField(
                  controller: _search,
                  onChanged: (v) => setState(() => _query = v.trim()),
                  textInputAction: TextInputAction.search,
                  style: AppTextStyles.body.copyWith(color: textColor),
                  decoration: InputDecoration(
                    hintText: context.tr('Cari alat', 'Search tools'),
                    hintStyle: AppTextStyles.body.copyWith(color: subColor),
                    prefixIcon: Icon(Icons.search_rounded, color: subColor),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: context.tr('Hapus pencarian', 'Clear search'),
                            icon: Icon(Icons.close_rounded, color: subColor),
                            onPressed: () => setState(() {
                              _search.clear();
                              _query = '';
                            }),
                          ),
                    filled: true,
                    fillColor: AppColors.card(context),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: AppDimensions.roundedMedium,
                      borderSide: BorderSide(color: AppColors.border(context)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: AppDimensions.roundedMedium,
                      borderSide: BorderSide(color: AppColors.border(context)),
                    ),
                  ),
                ),
              ),
            ),
            if (_query.isNotEmpty) ...[
              _sectionTitle(context.tr('Hasil pencarian', 'Search results'), textColor),
              if (found.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppDimensions.spaceL),
                    child: Text(
                        context.tr('Tidak ada alat yang cocok. Coba kata lain, misalnya "kompres" atau "ktp".',
                            'No matching tools. Try another word, such as "compress" or "pdf".'),
                        style: AppTextStyles.body.copyWith(color: subColor)),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: AppDimensions.spaceL),
                  sliver: SliverList.separated(
                    itemCount: found.length,
                    separatorBuilder: (_, __) => const SizedBox(height: AppDimensions.spaceS),
                    itemBuilder: (_, i) => ToolRow(tool: found[i], index: i, onTap: () => _openTool(context, found[i])),
                  ),
                ),
            ] else ...[
              _sectionTitle(
                context.tr('Pintasan', 'Shortcuts'),
                textColor,
                trailing: TextButton.icon(
                  onPressed: () => ShortcutEditorSheet.show(context),
                  icon: Icon(Icons.edit_outlined, size: 16.0, color: subColor),
                  label: Text(context.tr('Atur', 'Edit'),
                      style: AppTextStyles.bodySmall.copyWith(color: subColor, fontWeight: FontWeight.w600)),
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppDimensions.spaceL),
                  child: _ShortcutGrid(tools: shortcuts, onTap: (t) => _openTool(context, t)),
                ),
              ),
              _sectionTitle(context.tr('Semua alat', 'All tools'), textColor),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppDimensions.spaceL),
                  child: _CategoryGrid(onTap: (g) => _openGroup(context, g)),
                ),
              ),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: AppDimensions.spaceS)),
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

  Widget _card(BuildContext context, int i) {
    final t = tools[i];
    // Pola papan catur: tetangga selalu beda warna.
    final pink = ((i ~/ 2) + i % 2).isOdd;
    return QuickCompressCard(
      title: t.titleOf(context),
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
      if (rows.isNotEmpty) rows.add(const SizedBox(height: AppDimensions.spaceS + 2));
      rows.add(IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _card(context, i)),
            if (i + 1 < tools.length) ...[
              const SizedBox(width: AppDimensions.spaceS + 2),
              Expanded(child: _card(context, i + 1)),
            ],
          ],
        ),
      ));
    }
    return Column(children: rows);
  }
}

/// Empat kategori dalam kisi 2x2. Ketuk untuk membuka daftar alatnya.
class _CategoryGrid extends StatelessWidget {
  final ValueChanged<ToolGroup> onTap;
  const _CategoryGrid({required this.onTap});

  Widget _card(BuildContext context, int i) {
    final g = ToolGroup.values[i];
    final pink = ((i ~/ 2) + i % 2).isOdd;
    final isDark = AppColors.isDark(context);
    final tint = pink
        ? (isDark ? AppColors.darkPink : AppColors.softPink)
        : (isDark ? AppColors.darkLavender : AppColors.lavender);
    final text = AppColors.textPrimary(context);
    final sub = AppColors.textSub(context);
    final n = g.tools.length;
    return Material(
      color: AppColors.card(context),
      shape: RoundedRectangleBorder(
        borderRadius: AppDimensions.roundedLarge,
        side: BorderSide(color: AppColors.border(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onTap(g),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 10.0),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: tint, borderRadius: AppDimensions.roundedSmall),
                child: Icon(g.icon, size: 21, color: text),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(g.labelOf(context),
                        style: AppTextStyles.title.copyWith(fontSize: 13.5, fontWeight: FontWeight.w700, color: text)),
                    Text(context.tr('$n alat', '$n tools'), style: AppTextStyles.bodySmall.copyWith(color: sub)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget row(int i) => IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _card(context, i)),
              const SizedBox(width: AppDimensions.spaceS + 2),
              Expanded(child: _card(context, i + 1)),
            ],
          ),
        );
    return Column(children: [row(0), const SizedBox(height: AppDimensions.spaceS + 2), row(2)]);
  }
}
