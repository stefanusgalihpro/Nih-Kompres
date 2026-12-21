import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/utils/file_size_formatter.dart';
import '../../../services/storage/file_saver_service.dart';
import '../../../services/update/update_prefs.dart';
import '../../../services/update/update_service.dart';
import '../donate/donate_screen.dart';
import '../../../services/quality_mode.dart';
import '../../shared_widgets/whats_new.dart';
import '../../shared_widgets/orca_mark.dart';
import '../../shared_widgets/update_dialog.dart';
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
  int _outputFilesSizeBytes = 0;
  bool _isCleaningCache = false;
  bool _isClearingOutput = false;
  bool _isCheckingUpdate = false;

  @override
  void initState() {
    super.initState();
    _refreshStorageSizes();
  }

  Future<void> _refreshStorageSizes() async {
    final cacheBytes = await _saverService.getTemporaryCacheSize();
    final outputBytes = await _saverService.getTotalOutputFilesSize();
    if (mounted) {
      setState(() {
        _cacheSizeBytes = cacheBytes;
        _outputFilesSizeBytes = outputBytes;
      });
    }
  }

  Future<void> _clearCache() async {
    setState(() => _isCleaningCache = true);
    await _saverService.clearTemporaryCache();
    await _refreshStorageSizes();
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

  Future<void> _checkUpdateNow() async {
    setState(() => _isCheckingUpdate = true);
    final info = await UpdateService().checkForUpdate();
    if (!mounted) return;
    setState(() => _isCheckingUpdate = false);
    if (info != null) {
      await showUpdateDialog(context, info);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sudah versi terbaru (atau tidak ada koneksi).')),
      );
    }
  }

  Future<void> _openFeedback() async {
    final opened = await launchUrl(
      Uri.parse(AppStrings.feedbackUrl),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tidak ada browser untuk membuka halaman masukan.')),
      );
    }
  }

  Future<void> _confirmClearOutputFiles() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card(context),
        shape: RoundedRectangleBorder(borderRadius: AppDimensions.roundedLarge),
        title: Text(
          'Kosongkan Folder Output?',
          style: AppTextStyles.title.copyWith(color: AppColors.textPrimary(context)),
        ),
        content: Text(
          'Semua berkas hasil kompresi, konversi, potong, dan scan di folder NihKompress (${FileSizeFormatter.formatBytes(_outputFilesSizeBytes)}) akan dihapus permanen dari penyimpanan perangkat.',
          style: AppTextStyles.body.copyWith(color: AppColors.textSub(context)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus Semua'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      setState(() => _isClearingOutput = true);
      final count = await _saverService.clearAllOutputFiles();
      await _refreshStorageSizes();
      if (mounted) {
        setState(() => _isClearingOutput = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$count berkas hasil output berhasil dihapus.'),
            backgroundColor: AppColors.deepMauve,
          ),
        );
      }
    }
  }

  Future<void> _openOutputFolder() async {
    try {
      final dirs = await _saverService.getAllOutputDirectories();
      final targetPath = dirs.isNotEmpty ? dirs.first.path : '/storage/emulated/0/Download/NihKompress';
      
      final result = await OpenFilex.open(targetPath);
      if (result.type != ResultType.done && mounted) {
        // Tampilkan info path yang jelas jika OS tidak memiliki viewer direktori bawaan
        showModalBottomSheet(
          context: context,
          backgroundColor: AppColors.card(context),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20.0)),
          ),
          builder: (ctx) => Padding(
            padding: const EdgeInsets.all(AppDimensions.spaceL),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.folder_special_rounded, color: AppColors.deepMauve, size: 28.0),
                    const SizedBox(width: AppDimensions.spaceM),
                    Text(
                      'Lokasi Berkas Nih Kompress',
                      style: AppTextStyles.title.copyWith(
                        fontSize: 16.0,
                        color: AppColors.textPrimary(context),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppDimensions.spaceM),
                Text(
                  'Berkas hasil olahan disimpan rapi di:',
                  style: AppTextStyles.body.copyWith(color: AppColors.textSub(context)),
                ),
                const SizedBox(height: AppDimensions.spaceS),
                for (final d in dirs)
                  Container(
                    margin: const EdgeInsets.only(bottom: 6.0),
                    padding: const EdgeInsets.all(10.0),
                    decoration: BoxDecoration(
                      color: AppColors.bg(context),
                      borderRadius: AppDimensions.roundedSmall,
                      border: Border.all(color: AppColors.border(context)),
                    ),
                    child: SelectableText(
                      d.path,
                      style: AppTextStyles.bodySmall.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary(context),
                      ),
                    ),
                  ),
                const SizedBox(height: AppDimensions.spaceM),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Tutup'),
                  ),
                ),
              ],
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lokasi folder: $e')),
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
                  leading: Icon(Icons.delete_outline_rounded, color: Colors.redAccent.shade200),
                  title: Text(
                    'Kosongkan Folder Output',
                    style: AppTextStyles.title.copyWith(fontSize: 14.0, color: textColor),
                  ),
                  subtitle: Text(
                    'Total berkas hasil: ${FileSizeFormatter.formatBytes(_outputFilesSizeBytes)}',
                    style: AppTextStyles.bodySmall.copyWith(color: subColor),
                  ),
                  trailing: _isClearingOutput
                      ? const SizedBox(
                          width: 20.0,
                          height: 20.0,
                          child: CircularProgressIndicator(strokeWidth: 2.0),
                        )
                      : TextButton(
                          onPressed: _outputFilesSizeBytes > 0 ? _confirmClearOutputFiles : null,
                          child: Text(
                            'Kosongkan',
                            style: TextStyle(
                              color: _outputFilesSizeBytes > 0 ? Colors.redAccent : subColor,
                            ),
                          ),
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

          // Pembaruan
          _SectionLabel('Pembaruan', textColor),
          const SizedBox(height: AppDimensions.spaceS),
          RoundedCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                SwitchListTile(
                  secondary: Icon(Icons.system_update_outlined, color: textColor),
                  title: Text(
                    'Beri Tahu Versi Baru',
                    style: AppTextStyles.title.copyWith(fontSize: 14.0, color: textColor),
                  ),
                  subtitle: Text(
                    'Cek GitHub sekali sehari. Tidak ada berkas yang dikirim.',
                    style: AppTextStyles.bodySmall.copyWith(color: subColor),
                  ),
                  value: ref.watch(updateAutoCheckProvider),
                  activeThumbColor: AppColors.mediumPurple,
                  onChanged: (val) => ref.read(updateAutoCheckProvider.notifier).setEnabled(val),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.refresh_rounded, color: textColor),
                  title: Text(
                    'Cek Pembaruan Sekarang',
                    style: AppTextStyles.title.copyWith(fontSize: 14.0, color: textColor),
                  ),
                  trailing: _isCheckingUpdate
                      ? const SizedBox(
                          width: 18.0,
                          height: 18.0,
                          child: CircularProgressIndicator(strokeWidth: 2.0),
                        )
                      : null,
                  onTap: _isCheckingUpdate ? null : _checkUpdateNow,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppDimensions.spaceL),

          // Kualitas proses
          _SectionLabel('Kualitas Hasil', textColor),
          const SizedBox(height: AppDimensions.spaceS),
          RoundedCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<QualityMode>(
                    showSelectedIcon: false,
                    segments: [
                      for (final m in QualityMode.values) ButtonSegment(value: m, label: Text(m.label)),
                    ],
                    selected: {ref.watch(qualityModeProvider)},
                    onSelectionChanged: (v) => ref.read(qualityModeProvider.notifier).set(v.first),
                  ),
                ),
                const SizedBox(height: AppDimensions.spaceS),
                Text(
                  ref.watch(qualityModeProvider).description,
                  style: AppTextStyles.bodySmall.copyWith(color: subColor),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppDimensions.spaceL),

          // Masukan
          _SectionLabel('Bantu Kembangkan', textColor),
          const SizedBox(height: AppDimensions.spaceS),
          RoundedCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: Icon(Icons.feedback_outlined, color: textColor),
              title: Text(
                AppStrings.feedbackTitle,
                style: AppTextStyles.title.copyWith(fontSize: 14.0, color: textColor),
              ),
              subtitle: Text(
                AppStrings.feedbackDesc,
                style: AppTextStyles.bodySmall.copyWith(color: subColor),
              ),
              trailing: Icon(Icons.open_in_new_rounded, size: 18.0, color: subColor),
              onTap: _openFeedback,
            ),
          ),
          const SizedBox(height: AppDimensions.spaceS),
          RoundedCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: const Text('🥔', style: TextStyle(fontSize: 22)),
              title: Text(
                'Traktir Cimol Kentang',
                style: AppTextStyles.title.copyWith(fontSize: 14.0, color: textColor),
              ),
              subtitle: Text(
                'Kalau Nih Kompress kebantu, boleh traktir seikhlasnya',
                style: AppTextStyles.bodySmall.copyWith(color: subColor),
              ),
              trailing: Icon(Icons.chevron_right_rounded, color: subColor),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const DonateScreen()),
              ),
            ),
          ),
          const SizedBox(height: AppDimensions.spaceL),

          // Tentang Aplikasi
          _SectionLabel('Tentang Aplikasi', textColor),
          const SizedBox(height: AppDimensions.spaceS),
          RoundedCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: Icon(Icons.history_edu_rounded, color: textColor),
              title: Text('Riwayat Versi',
                  style: AppTextStyles.title.copyWith(fontSize: 14.0, color: textColor)),
              subtitle: Text('Apa saja yang berubah tiap update',
                  style: AppTextStyles.bodySmall.copyWith(color: subColor)),
              trailing: Icon(Icons.chevron_right_rounded, color: subColor),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const ChangelogScreen()),
              ),
            ),
          ),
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
                Divider(height: 1.0, color: AppColors.border(context)),
                ListTile(
                  leading: const OrcaMark(size: 34.0),
                  title: Text(
                    AppStrings.studioName,
                    style: AppTextStyles.title.copyWith(
                      fontSize: 13.0,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 2.0,
                      color: textColor,
                    ),
                  ),
                  subtitle: Text(
                    AppStrings.creatorCredit,
                    style: AppTextStyles.bodySmall.copyWith(color: subColor),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppDimensions.spaceM),
          Center(
            child: Text(
              AppStrings.studioMark,
              style: AppTextStyles.bodySmall.copyWith(color: subColor),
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
