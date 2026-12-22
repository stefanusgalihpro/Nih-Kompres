import 'package:flutter/material.dart';
import '../shared_widgets/whats_new.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_strings.dart';
import '../../core/l10n/app_lang.dart';
import '../screens/crop_rotate/crop_rotate_screen.dart';
import '../screens/document_scan/document_scan_screen.dart';
import '../screens/exif_cleaner/exif_cleaner_screen.dart';
import '../screens/history/history_screen.dart';
import '../screens/home/home_screen.dart';
import '../screens/image_compress/image_compress_screen.dart';
import '../screens/image_convert/image_convert_screen.dart';
import '../screens/image_to_pdf/image_to_pdf_screen.dart';
import '../screens/merge_pdf/merge_pdf_screen.dart';
import '../screens/onboarding/onboarding_screen.dart';
import '../screens/pdf_compress/pdf_compress_screen.dart';
import '../screens/word_to_pdf/word_to_pdf_screen.dart';
import '../screens/pdf_split/pdf_split_screen.dart';
import '../screens/settings/settings_screen.dart';
import '../shared_widgets/update_dialog.dart';
import '../../services/share/share_intent_service.dart';

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _currentIndex = 0;
  int _historyRefresh = 0;
  final ShareIntentService _shareService = ShareIntentService();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _shareService.listen(_openShared);
      final initial = await _shareService.takeInitialShare();
      if (initial.isNotEmpty) {
        _openShared(initial);
        return;
      }
      final freshInstall = await OnboardingScreen.shouldShow();
      if (freshInstall && mounted) {
        await Navigator.of(context).push(
          MaterialPageRoute(fullscreenDialog: true, builder: (_) => const OnboardingScreen()),
        );
      }
      if (mounted) await WhatsNew.maybeShow(context, freshInstall: freshInstall);
      if (mounted) await autoCheckForUpdate(context);
    });
  }

  /// Foto dibuka di Kompres Foto, PDF di Kompres PDF, Word di Word ke PDF.
  void _openShared(List<SharedFile> files) {
    if (!mounted || files.isEmpty) return;
    final images = files.where((f) => f.isImage).map((f) => f.path).toList();
    final pdf = files.where((f) => f.isPdf).firstOrNull;
    final word = files.where((f) => f.isWord).firstOrNull;
    if (images.isNotEmpty) {
      _navigateTo(ImageCompressScreen(initialPaths: images));
    } else if (pdf != null) {
      _navigateTo(PdfCompressScreen(initialPath: pdf.path));
    } else if (word != null) {
      _navigateTo(WordToPdfScreen(initialPath: word.path, initialName: word.name));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('Jenis berkas ini belum didukung.', 'This file type is not supported yet.'))),
      );
    }
  }

  void _onTabSelected(int index) {
    setState(() {
      _currentIndex = index;
      if (index == 1) _historyRefresh++;
    });
  }

  void _openSettings() {
    _onTabSelected(2);
  }

  void _navigateTo(Widget screen) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => screen),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final screens = [
      HomeScreen(
        onSettingsTap: _openSettings,
        onCompressImageTap: () => _navigateTo(const ImageCompressScreen()),
        onCompressPdfTap: () => _navigateTo(const PdfCompressScreen()),
        onConvertImageTap: () => _navigateTo(const ImageConvertScreen()),
        onCropRotateTap: () => _navigateTo(const CropRotateScreen()),
        onExifCleanerTap: () => _navigateTo(const ExifCleanerScreen()),
        onScanDocumentTap: () => _navigateTo(const DocumentScanScreen()),
        onImageToPdfTap: () => _navigateTo(const ImageToPdfScreen()),
        onMergePdfTap: () => _navigateTo(const MergePdfScreen()),
        onSplitPdfTap: () => _navigateTo(const PdfSplitScreen()),
      ),
      HistoryScreen(refreshToken: _historyRefresh),
      const SettingsScreen(),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: screens,
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurface : AppColors.white,
          border: Border(top: BorderSide(color: AppColors.border(context), width: 1.0)),
        ),
        child: BottomNavigationBar(
          currentIndex: _currentIndex,
          onTap: _onTabSelected,
          items: [
            BottomNavigationBarItem(
              icon: const Icon(Icons.home_outlined),
              activeIcon: const Icon(Icons.home_rounded),
              label: context.tr(AppStrings.navHome, 'Home'),
            ),
            BottomNavigationBarItem(
              icon: const Icon(Icons.history_outlined),
              activeIcon: const Icon(Icons.history_rounded),
              label: context.tr(AppStrings.navHistory, 'History'),
            ),
            BottomNavigationBarItem(
              icon: const Icon(Icons.settings_outlined),
              activeIcon: const Icon(Icons.settings_rounded),
              label: context.tr(AppStrings.navSettings, 'Settings'),
            ),
          ],
        ),
      ),
    );
  }
}
