import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/utils/file_size_formatter.dart';
import '../../../services/storage/file_saver_service.dart';
import '../../shared_widgets/custom_app_bar.dart';
import '../../shared_widgets/rounded_card.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final FileSaverService _saverService = FileSaverService();
  int _cacheSizeBytes = 0;
  bool _isCleaningCache = false;

  @override
  void initState() {
    super.initState();
    _calculateCacheSize();
  }

  Future<void> _calculateCacheSize() async {
    final bytes = await _saverService.getTemporaryCacheSize();
    if (mounted) {
      setState(() => _cacheSizeBytes = bytes);
    }
  }

  Future<void> _clearCache() async {
    setState(() => _isCleaningCache = true);
    await _saverService.clearTemporaryCache();
    await _calculateCacheSize();
    if (mounted) {
      setState(() => _isCleaningCache = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Berkas sementara berhasil dibersihkan!'),
          backgroundColor: AppColors.deepMauve,
        ),
      );
    }
  }

  Future<void> _openOutputFolder() async {
    try {
      String path = '/storage/emulated/0/Download/NihKompress';
      if (Platform.isAndroid) {
        final dDir = Directory(path);
        if (!dDir.existsSync()) {
          dDir.createSync(recursive: true);
        }
      } else {
        path = Directory.current.path;
      }
      final result = await OpenFilex.open(path);
      if (result.type != ResultType.done && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Lokasi tersimpan di: $path'),
            backgroundColor: AppColors.deepMauve,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Tidak dapat membuka folder: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final exifDefault = ref.watch(exifCleanDefaultProvider);
    final isDark = themeMode == ThemeMode.dark ||
        (themeMode == ThemeMode.system &&
            MediaQuery.platformBrightnessOf(context) == Brightness.dark);
    final textColor = AppColors.textPrimary(context);
    final subColor = AppColors.textSub(context);

    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: const CustomAppBar(title: AppStrings.settingsTitle),
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.all(AppDimensions.spaceL),
        children: [
          // Tampilan
          _SectionLabel('Tampilan', textColor),
          const SizedBox(height: AppDimensions.spaceS),
          RoundedCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                SwitchListTile(
                  secondary: Icon(
                    isDark ? Icons.dark_mode_rounded : Icons.light_mode_outlined,
                    color: textColor,
                  ),
                  title: Text(
                    'Mode Gelap',
                    style: AppTextStyles.title.copyWith(fontSize: 14.0, color: textColor),
                  ),
                  subtitle: Text(
                    isDark ? 'Tema mauve gelap aktif' : 'Tema pastel terang aktif',
                    style: AppTextStyles.bodySmall.copyWith(color: subColor),
                  ),
                  value: isDark,
                  activeThumbColor: AppColors.mediumPurple,
                  onChanged: (val) =>
                      ref.read(themeModeProvider.notifier).toggleDarkMode(val),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppDimensions.spaceL),

          // Privasi & Pemrosesan
          _SectionLabel('Privasi & Pemrosesan', textColor),
          const SizedBox(height: AppDimensions.spaceS),
          RoundedCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                SwitchListTile(
                  secondary: Icon(Icons.privacy_tip_outlined, color: textColor),
                  title: Text(
                    'Hapus EXIF Otomatis',
                    style: AppTextStyles.title.copyWith(fontSize: 14.0, color: textColor),
                  ),
                  subtitle: Text(
                    'Bersihkan lokasi GPS & info kamera saat kompresi',
                    style: AppTextStyles.bodySmall.copyWith(color: subColor),
                  ),
                  value: exifDefault,
                  activeThumbColor: AppColors.mediumPurple,
                  onChanged: (val) =>
                      ref.read(exifCleanDefaultProvider.notifier).setEnabled(val),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.security_rounded, color: textColor),
                  title: Text(
                    AppStrings.settingsPrivacy,
                    style: AppTextStyles.title.copyWith(fontSize: 14.0, color: textColor),
                  ),
                  subtitle: Text(
                    AppStrings.settingsPrivacyDesc,
                    style: AppTextStyles.bodySmall.copyWith(color: subColor),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppDimensions.spaceL),

          // Penyimpanan & Cache
          _SectionLabel('Penyimpanan & Cache', textColor),
          const SizedBox(height: AppDimensions.spaceS),
          RoundedCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: Icon(Icons.cleaning_services_outlined, color: textColor),
                  title: Text(
                    'Bersihkan Cache',
                    style: AppTextStyles.title.copyWith(fontSize: 14.0, color: textColor),
                  ),
                  subtitle: Text(
                    'Ukuran sementara: ${FileSizeFormatter.formatBytes(_cacheSizeBytes)}',
                    style: AppTextStyles.bodySmall.copyWith(color: subColor),
                  ),
                  trailing: _isCleaningCache
                      ? const SizedBox(
                          width: 20.0,
                          height: 20.0,
                          child: CircularProgressIndicator(strokeWidth: 2.0),
                        )
                      : TextButton(
                          onPressed: _cacheSizeBytes > 0 ? _clearCache : null,
                          child: const Text('Bersihkan'),
                        ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.folder_outlined, color: textColor),
                  title: Text(
                    'Lokasi Output',
                    style: AppTextStyles.title.copyWith(fontSize: 14.0, color: textColor),
                  ),
                  subtitle: Text(
                    'Foto: Pictures/NihKompress\nDokumen: Download/NihKompress',
                    style: AppTextStyles.bodySmall.copyWith(color: subColor),
                  ),
                  trailing: Icon(Icons.arrow_forward_ios_rounded, size: 14.0, color: subColor),
                  isThreeLine: true,
                  onTap: _openOutputFolder,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppDimensions.spaceL),

          // Tentang Aplikasi
          _SectionLabel('Tentang Aplikasi', textColor),
          const SizedBox(height: AppDimensions.spaceS),
          RoundedCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(8.0),
                    child: Image.asset(
                      'assets/icon/app_logo.png',
                      width: 34.0,
                      height: 34.0,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) =>
                          Icon(Icons.apps_rounded, color: textColor),
                    ),
                  ),
                  title: Text(
                    AppStrings.appName,
                    style: AppTextStyles.title.copyWith(fontSize: 14.0, color: textColor),
                  ),
                  subtitle: Text(
                    AppStrings.appTagline,
                    style: AppTextStyles.bodySmall.copyWith(color: subColor),
                  ),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppDimensions.spaceM,
                      vertical: AppDimensions.spaceXS,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.accentLavender(context),
                      borderRadius: AppDimensions.roundedSmall,
                    ),
                    child: Text(
                      AppStrings.settingsVersion,
                      style: AppTextStyles.badge.copyWith(color: textColor),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 80.0),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String title;
  final Color color;
  const _SectionLabel(this.title, this.color);

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: AppTextStyles.title.copyWith(
        fontSize: 14.0,
        fontWeight: FontWeight.w700,
        color: color,
      ),
    );
  }
}
