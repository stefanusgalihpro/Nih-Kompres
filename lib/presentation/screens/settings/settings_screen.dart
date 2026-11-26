import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/utils/file_size_formatter.dart';
import '../../../services/storage/file_saver_service.dart';
import '../../shared_widgets/custom_app_bar.dart';
import '../../shared_widgets/rounded_card.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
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
      setState(() {
        _cacheSizeBytes = bytes;
      });
    }
  }

  Future<void> _clearCache() async {
    setState(() => _isCleaningCache = true);
    await _saverService.clearTemporaryCache();
    await _calculateCacheSize();
    setState(() => _isCleaningCache = false);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Berkas sementara berhasil dibersihkan!'),
          backgroundColor: AppColors.deepMauve,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.blushWhite,
      appBar: const CustomAppBar(
        title: AppStrings.settingsTitle,
      ),
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.all(AppDimensions.spaceL),
        children: [
          // 1. Kartu Jaminan Privasi & Offline
          RoundedCard(
            backgroundColor: AppColors.surfaceLavender,
            padding: const EdgeInsets.all(AppDimensions.spaceL),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(AppDimensions.spaceS),
                  decoration: const BoxDecoration(
                    color: AppColors.white,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.security_rounded,
                    color: AppColors.deepMauve,
                    size: AppDimensions.iconM,
                  ),
                ),
                const SizedBox(width: AppDimensions.spaceM),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppStrings.settingsPrivacy,
                        style: AppTextStyles.title.copyWith(fontSize: 15.0),
                      ),
                      const SizedBox(height: AppDimensions.spaceXS),
                      Text(
                        AppStrings.settingsPrivacyDesc,
                        style: AppTextStyles.bodySmall.copyWith(height: 1.4),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppDimensions.spaceL),

          // 2. Manajemen Ruang Penyimpanan & Berkas Sementara
          Text(
            'Penyimpanan & Cache',
            style: AppTextStyles.title.copyWith(fontSize: 15.0),
          ),
          const SizedBox(height: AppDimensions.spaceS),
          RoundedCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.cleaning_services_outlined, color: AppColors.deepMauve),
                  title: Text(
                    'Bersihkan Berkas Sementara',
                    style: AppTextStyles.title.copyWith(fontSize: 14.0),
                  ),
                  subtitle: Text(
                    'Ukuran cache: ${FileSizeFormatter.formatBytes(_cacheSizeBytes)}',
                    style: AppTextStyles.bodySmall,
                  ),
                  trailing: _isCleaningCache
                      ? const SizedBox(
                          width: 20.0,
                          height: 20.0,
                          child: CircularProgressIndicator(strokeWidth: 2.0, color: AppColors.deepMauve),
                        )
                      : TextButton(
                          onPressed: _cacheSizeBytes > 0 ? _clearCache : null,
                          child: const Text('Bersihkan'),
                        ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.folder_outlined, color: AppColors.deepMauve),
                  title: Text(
                    'Lokasi Penyimpanan Hasil',
                    style: AppTextStyles.title.copyWith(fontSize: 14.0),
                  ),
                  subtitle: Text(
                    'Foto: Pictures/NihKompress\nDokumen: Download/NihKompress',
                    style: AppTextStyles.bodySmall,
                  ),
                  isThreeLine: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppDimensions.spaceL),

          // 3. Tentang Aplikasi
          Text(
            'Informasi Aplikasi',
            style: AppTextStyles.title.copyWith(fontSize: 15.0),
          ),
          const SizedBox(height: AppDimensions.spaceS),
          RoundedCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.favorite_border_rounded, color: AppColors.deepMauve),
                  title: Text(
                    AppStrings.appName,
                    style: AppTextStyles.title.copyWith(fontSize: 14.0),
                  ),
                  subtitle: Text(
                    AppStrings.appTagline,
                    style: AppTextStyles.bodySmall,
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.verified_outlined, color: AppColors.deepMauve),
                  title: Text(
                    'Versi Rilis',
                    style: AppTextStyles.title.copyWith(fontSize: 14.0),
                  ),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppDimensions.spaceM,
                      vertical: AppDimensions.spaceXS,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.lavender,
                      borderRadius: AppDimensions.roundedSmall,
                    ),
                    child: Text(
                      AppStrings.settingsVersion,
                      style: AppTextStyles.badge,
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
