import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_strings.dart';
import '../screens/crop_rotate/crop_rotate_screen.dart';
import '../screens/document_scan/document_scan_screen.dart';
import '../screens/exif_cleaner/exif_cleaner_screen.dart';
import '../screens/history/history_screen.dart';
import '../screens/home/home_screen.dart';
import '../screens/image_compress/image_compress_screen.dart';
import '../screens/image_convert/image_convert_screen.dart';
import '../screens/image_to_pdf/image_to_pdf_screen.dart';
import '../screens/merge_pdf/merge_pdf_screen.dart';
import '../screens/pdf_compress/pdf_compress_screen.dart';
import '../screens/pdf_split/pdf_split_screen.dart';
import '../screens/settings/settings_screen.dart';
import '../shared_widgets/update_dialog.dart';

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => autoCheckForUpdate(context));
  }

  void _onTabSelected(int index) {
    setState(() {
      _currentIndex = index;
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
      const HistoryScreen(),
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
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.home_outlined),
              activeIcon: Icon(Icons.home_rounded),
              label: AppStrings.navHome,
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.history_outlined),
              activeIcon: Icon(Icons.history_rounded),
              label: AppStrings.navHistory,
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.settings_outlined),
              activeIcon: Icon(Icons.settings_rounded),
              label: AppStrings.navSettings,
            ),
          ],
        ),
      ),
    );
  }
}
