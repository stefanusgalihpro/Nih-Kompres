import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/l10n/app_lang.dart';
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

bool _isDark(BuildContext context, ThemeMode mode) =>
    mode == ThemeMode.dark || (mode == ThemeMode.system && MediaQuery.platformBrightnessOf(context) == Brightness.dark);

/// Halaman utama Pengaturan: daftar kategori, masing-masing dibuka
/// ke halamannya sendiri sehingga tidak perlu menggulir panjang.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  void _push(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = _isDark(context, ref.watch(themeModeProvider));
    final quality = ref.watch(qualityModeProvider);
    final lang = context.lang;

    final items = <_MenuItem>[
      _MenuItem(
        Icons.palette_outlined,
        context.tr('Tampilan & bahasa', 'Appearance & language'),
        '${dark ? context.tr('Gelap', 'Dark') : context.tr('Terang', 'Light')} · ${lang.nativeName}',
        const _AppearancePage(),
      ),
      _MenuItem(
        Icons.high_quality_outlined,
        context.tr('Kualitas hasil', 'Output quality'),
        context.tr(quality.label, quality.labelEn),
        const _QualityPage(),
      ),
      _MenuItem(
        Icons.shield_outlined,
        context.tr('Privasi', 'Privacy'),
        context.tr('Semua berkas diproses di HP', 'All files are processed on your phone'),
        const _PrivacyPage(),
      ),
      _MenuItem(
        Icons.folder_outlined,
        context.tr('Penyimpanan', 'Storage'),
        context.tr('Berkas sementara dan hasil', 'Temporary files and results'),
        const _StoragePage(),
      ),
      _MenuItem(
        Icons.system_update_outlined,
        context.tr('Pembaruan', 'Updates'),
        context.tr('Cek versi dan riwayat perubahan', 'Version check and release notes'),
        const _UpdatesPage(),
      ),
      _MenuItem(
        Icons.support_agent_outlined,
        context.tr('Bantuan & dukungan', 'Help & support'),
        context.tr('Kirim masukan atau beri dukungan', 'Send feedback or support the app'),
        const _SupportPage(),
      ),
      _MenuItem(
        Icons.info_outline_rounded,
        context.tr('Tentang aplikasi', 'About'),
        '${AppStrings.appName} · ${AppStrings.studioName}',
        const _AboutPage(),
      ),
    ];

    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: CustomAppBar(title: context.tr(AppStrings.settingsTitle, 'Settings')),
      body: ListView(
        padding: const EdgeInsets.all(AppDimensions.spaceL),
        children: [
          RoundedCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) Divider(height: 1, indent: 56, color: AppColors.border(context)),
                  _Row(
                    icon: items[i].icon,
                    title: items[i].title,
                    subtitle: items[i].subtitle,
                    trailing: Icon(Icons.chevron_right_rounded, color: AppColors.textSub(context)),
                    onTap: () => _push(context, items[i].page),
                    dense: true,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppDimensions.spaceXL),
          const _StudioSignature(),
        ],
      ),
    );
  }
}

/// Tanda studio di bawah menu: logo ORCA STUDIO, kredit, dan versi.
class _StudioSignature extends StatelessWidget {
  const _StudioSignature();

  @override
  Widget build(BuildContext context) {
    final sub = AppColors.textSub(context);
    return Column(
      children: [
        const OrcaMark(size: 48.0),
        const SizedBox(height: AppDimensions.spaceS),
        Text(AppStrings.studioName,
            style: AppTextStyles.title.copyWith(
                fontSize: 12.0, fontWeight: FontWeight.w800, letterSpacing: 2.0, color: AppColors.textPrimary(context))),
        const SizedBox(height: 2),
        FutureBuilder<PackageInfo>(
          future: PackageInfo.fromPlatform(),
          builder: (_, snap) => Text(
            [AppStrings.creatorCredit, if (snap.hasData) 'v${snap.data!.version}'].join(' · '),
            textAlign: TextAlign.center,
            style: AppTextStyles.bodySmall.copyWith(fontSize: 11.0, color: sub),
          ),
        ),
      ],
    );
  }
}

class _MenuItem {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget page;
  const _MenuItem(this.icon, this.title, this.subtitle, this.page);
}

/// Kerangka sub-halaman pengaturan.
class _SubPage extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _SubPage({required this.title, required this.children});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.bg(context),
        appBar: CustomAppBar(title: title),
        body: ListView(padding: const EdgeInsets.all(AppDimensions.spaceL), children: children),
      );
}

/// Satu kartu berisi baris-baris yang dipisah garis tipis.
class _Group extends StatelessWidget {
  final String? label;
  final List<Widget> rows;
  const _Group({this.label, required this.rows});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: AppDimensions.spaceL),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (label != null)
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: AppDimensions.spaceS),
                child: Text(label!,
                    style: AppTextStyles.bodySmall
                        .copyWith(fontWeight: FontWeight.w700, color: AppColors.textSub(context))),
              ),
            RoundedCard(
              padding: EdgeInsets.zero,
              child: Column(children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0) Divider(height: 1, indent: 56, color: AppColors.border(context)),
                  rows[i],
                ],
              ]),
            ),
          ],
        ),
      );
}

class _Row extends StatelessWidget {
  final IconData? icon;
  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? iconColor;
  final bool dense;
  const _Row({this.dense = false, this.icon, this.leading, required this.title, this.subtitle, this.trailing, this.onTap, this.iconColor});

  @override
  Widget build(BuildContext context) {
    final text = AppColors.textPrimary(context);
    return ListTile(
      leading: leading ?? (icon == null ? null : Icon(icon, color: iconColor ?? text)),
      title: Text(title, style: AppTextStyles.title.copyWith(fontSize: 14.0, color: text)),
      subtitle: subtitle == null
          ? null
          : Text(subtitle!, style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSub(context))),
      trailing: trailing,
      onTap: onTap,
      visualDensity: dense ? VisualDensity.compact : null,
    );
  }
}

class _SwitchRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  const _SwitchRow(
      {required this.icon, required this.title, this.subtitle, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final text = AppColors.textPrimary(context);
    return SwitchListTile(
      secondary: Icon(icon, color: text),
      title: Text(title, style: AppTextStyles.title.copyWith(fontSize: 14.0, color: text)),
      subtitle: subtitle == null
          ? null
          : Text(subtitle!, style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSub(context))),
      value: value,
      activeThumbColor: AppColors.mediumPurple,
      onChanged: onChanged,
    );
  }
}

// ---------------------------------------------------------------------------
// Tampilan & bahasa

class _AppearancePage extends ConsumerWidget {
  const _AppearancePage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = _isDark(context, ref.watch(themeModeProvider));
    final current = context.lang;
    return _SubPage(
      title: context.tr('Tampilan & bahasa', 'Appearance & language'),
      children: [
        _Group(
          label: context.tr('Tema', 'Theme'),
          rows: [
            _SwitchRow(
              icon: dark ? Icons.dark_mode_rounded : Icons.light_mode_outlined,
              title: context.tr('Mode gelap', 'Dark mode'),
              value: dark,
              onChanged: (v) => ref.read(themeModeProvider.notifier).toggleDarkMode(v),
            ),
          ],
        ),
        _Group(
          label: context.tr('Bahasa', 'Language'),
          rows: [
            for (final l in AppLang.values)
              _Row(
                icon: Icons.translate_rounded,
                title: l.nativeName,
                subtitle: l == AppLang.en ? context.tr('Beta: sebagian layar alat masih berbahasa Indonesia',
                    'Beta: some tool screens are still in Indonesian') : null,
                trailing: Icon(
                  l == current ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                  color: l == current ? AppColors.deepMauve : AppColors.textSub(context),
                ),
                onTap: () => LangController.instance.set(l),
              ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Kualitas hasil

class _QualityPage extends ConsumerWidget {
  const _QualityPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(qualityModeProvider);
    return _SubPage(
      title: context.tr('Kualitas hasil', 'Output quality'),
      children: [
        _Group(
          label: context.tr('Berlaku untuk scan dan PDF ke Gambar', 'Applies to scans and PDF to Image'),
          rows: [
            for (final m in QualityMode.values)
              _Row(
                icon: m == current ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                iconColor: m == current ? AppColors.deepMauve : null,
                title: context.tr(m.label, m.labelEn),
                subtitle: context.tr(m.description, m.descriptionEn),
                onTap: () => ref.read(qualityModeProvider.notifier).set(m),
              ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Privasi

class _PrivacyPage extends ConsumerWidget {
  const _PrivacyPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) => _SubPage(
        title: context.tr('Privasi', 'Privacy'),
        children: [
          _Group(rows: [
            _SwitchRow(
              icon: Icons.location_off_outlined,
              title: context.tr('Hapus info foto otomatis', 'Remove photo info automatically'),
              subtitle: context.tr('Lokasi GPS dan data kamera dihapus saat foto dikompres',
                  'GPS location and camera data are removed when compressing'),
              value: ref.watch(exifCleanDefaultProvider),
              onChanged: (v) => ref.read(exifCleanDefaultProvider.notifier).setEnabled(v),
            ),
          ]),
          _Group(
            label: context.tr('Cara aplikasi menangani berkas Anda', 'How your files are handled'),
            rows: [
              _Row(
                icon: Icons.phone_android_rounded,
                title: context.tr('Diproses di HP', 'Processed on your phone'),
                subtitle: context.tr('Berkas tidak pernah diunggah ke server mana pun.',
                    'Files are never uploaded to any server.'),
              ),
              _Row(
                icon: Icons.block_rounded,
                title: context.tr('Tanpa iklan dan pelacak', 'No ads or trackers'),
                subtitle: context.tr('Tidak ada iklan, analitik, maupun pengumpulan data.',
                    'No ads, analytics, or data collection.'),
              ),
              _Row(
                icon: Icons.wifi_rounded,
                title: context.tr('Penggunaan internet', 'Internet use'),
                subtitle: context.tr('Hanya untuk cek pembaruan dan membuka halaman masukan. Keduanya bisa dimatikan.',
                    'Only for update checks and the feedback page. Both can be turned off.'),
              ),
            ],
          ),
        ],
      );
}

// ---------------------------------------------------------------------------
// Penyimpanan

class _StoragePage extends StatefulWidget {
  const _StoragePage();

  @override
  State<_StoragePage> createState() => _StoragePageState();
}

class _StoragePageState extends State<_StoragePage> {
  final FileSaverService _saver = FileSaverService();
  int _cacheBytes = 0;
  int _outputBytes = 0;
  bool _cleaningCache = false;
  bool _clearingOutput = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final c = await _saver.getTemporaryCacheSize();
    final o = await _saver.getTotalOutputFilesSize();
    if (mounted) {
      setState(() {
        _cacheBytes = c;
        _outputBytes = o;
      });
    }
  }

  void _snack(String msg) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(msg), backgroundColor: AppColors.deepMauve));

  Future<void> _clearCache() async {
    setState(() => _cleaningCache = true);
    await _saver.clearTemporaryCache();
    await _refresh();
    if (!mounted) return;
    setState(() => _cleaningCache = false);
    _snack(context.tr('Berkas sementara telah dihapus.', 'Temporary files cleared.'));
  }

  Future<void> _confirmClearOutput() async {
    final size = FileSizeFormatter.formatBytes(_outputBytes);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card(context),
        shape: RoundedRectangleBorder(borderRadius: AppDimensions.roundedLarge),
        title: Text(context.tr('Hapus semua hasil?', 'Delete all results?'),
            style: AppTextStyles.title.copyWith(color: AppColors.textPrimary(context))),
        content: Text(
          context.tr(
              'Semua berkas hasil di folder NihKompress ($size) akan dihapus permanen. Tindakan ini tidak bisa dibatalkan.',
              'All result files in the NihKompress folder ($size) will be permanently deleted. This cannot be undone.'),
          style: AppTextStyles.body.copyWith(color: AppColors.textSub(context)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(context.tr('Batal', 'Cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(context.tr('Hapus semua', 'Delete all')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _clearingOutput = true);
    final count = await _saver.clearAllOutputFiles();
    await _refresh();
    if (!mounted) return;
    setState(() => _clearingOutput = false);
    _snack(context.tr('$count berkas hasil telah dihapus.', '$count result files deleted.'));
  }

  Future<void> _openFolder() async {
    try {
      final dirs = await _saver.getAllOutputDirectories();
      final target = dirs.isNotEmpty ? dirs.first.path : '/storage/emulated/0/Download/NihKompress';
      final result = await OpenFilex.open(target);
      if (result.type == ResultType.done || !mounted) return;
      // Tidak ada aplikasi pengelola berkas: tampilkan lokasinya.
      showModalBottomSheet(
        context: context,
        backgroundColor: AppColors.card(context),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20.0))),
        builder: (ctx) => Padding(
          padding: const EdgeInsets.all(AppDimensions.spaceL),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.tr('Lokasi penyimpanan', 'Storage location'),
                  style: AppTextStyles.title.copyWith(fontSize: 16.0, color: AppColors.textPrimary(context))),
              const SizedBox(height: AppDimensions.spaceM),
              for (final d in dirs)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 6.0),
                  padding: const EdgeInsets.all(10.0),
                  decoration: BoxDecoration(
                    color: AppColors.bg(context),
                    borderRadius: AppDimensions.roundedSmall,
                    border: Border.all(color: AppColors.border(context)),
                  ),
                  child: SelectableText(d.path,
                      style: AppTextStyles.bodySmall
                          .copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary(context))),
                ),
              const SizedBox(height: AppDimensions.spaceM),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                    onPressed: () => Navigator.of(ctx).pop(), child: Text(context.tr('Tutup', 'Close'))),
              ),
            ],
          ),
        ),
      );
    } catch (e) {
      if (mounted) _snack('$e');
    }
  }

  Widget _busyOr(bool busy, Widget child) => busy
      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
      : child;

  @override
  Widget build(BuildContext context) {
    final used = context.tr('Terpakai', 'Used');
    return _SubPage(
      title: context.tr('Penyimpanan', 'Storage'),
      children: [
        _Group(rows: [
          _Row(
            icon: Icons.cleaning_services_outlined,
            title: context.tr('Berkas sementara', 'Temporary files'),
            subtitle: '$used ${FileSizeFormatter.formatBytes(_cacheBytes)}',
            trailing: _busyOr(
              _cleaningCache,
              TextButton(
                  onPressed: _cacheBytes > 0 ? _clearCache : null, child: Text(context.tr('Bersihkan', 'Clear'))),
            ),
          ),
          _Row(
            icon: Icons.delete_outline_rounded,
            iconColor: Colors.redAccent.shade200,
            title: context.tr('Semua hasil', 'All results'),
            subtitle: '$used ${FileSizeFormatter.formatBytes(_outputBytes)}',
            trailing: _busyOr(
              _clearingOutput,
              TextButton(
                onPressed: _outputBytes > 0 ? _confirmClearOutput : null,
                style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
                child: Text(context.tr('Hapus', 'Delete')),
              ),
            ),
          ),
        ]),
        _Group(
          label: context.tr('Lokasi penyimpanan', 'Storage location'),
          rows: [
            _Row(
              icon: Icons.photo_outlined,
              title: context.tr('Foto', 'Photos'),
              subtitle: 'Pictures/NihKompress',
            ),
            _Row(
              icon: Icons.description_outlined,
              title: context.tr('Dokumen', 'Documents'),
              subtitle: 'Download/NihKompress',
            ),
            _Row(
              icon: Icons.folder_open_outlined,
              title: context.tr('Buka folder hasil', 'Open results folder'),
              trailing: Icon(Icons.chevron_right_rounded, color: AppColors.textSub(context)),
              onTap: _openFolder,
            ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Pembaruan

class _UpdatesPage extends ConsumerStatefulWidget {
  const _UpdatesPage();

  @override
  ConsumerState<_UpdatesPage> createState() => _UpdatesPageState();
}

class _UpdatesPageState extends ConsumerState<_UpdatesPage> {
  bool _checking = false;

  Future<void> _checkNow() async {
    setState(() => _checking = true);
    final info = await UpdateService().checkForUpdate();
    if (!mounted) return;
    setState(() => _checking = false);
    if (info != null) {
      await showUpdateDialog(context, info);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(context.tr('Anda sudah memakai versi terbaru, atau tidak ada koneksi internet.',
            'You are on the latest version, or there is no internet connection.')),
      ));
    }
  }

  @override
  Widget build(BuildContext context) => _SubPage(
        title: context.tr('Pembaruan', 'Updates'),
        children: [
          _Group(rows: [
            _SwitchRow(
              icon: Icons.notifications_none_rounded,
              title: context.tr('Beri tahu versi baru', 'Notify about new versions'),
              subtitle: context.tr('Dicek sekali sehari. Tidak ada berkas yang dikirim.',
                  'Checked once a day. No files are sent.'),
              value: ref.watch(updateAutoCheckProvider),
              onChanged: (v) => ref.read(updateAutoCheckProvider.notifier).setEnabled(v),
            ),
            _Row(
              icon: Icons.refresh_rounded,
              title: context.tr('Cek pembaruan sekarang', 'Check for updates now'),
              trailing: _checking
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : null,
              onTap: _checking ? null : _checkNow,
            ),
            _Row(
              icon: Icons.history_edu_rounded,
              title: context.tr('Riwayat versi', 'Release notes'),
              subtitle: context.tr('Perubahan di setiap versi', 'What changed in each version'),
              trailing: Icon(Icons.chevron_right_rounded, color: AppColors.textSub(context)),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ChangelogScreen())),
            ),
          ]),
        ],
      );
}

// ---------------------------------------------------------------------------
// Bantuan & dukungan

class _SupportPage extends StatelessWidget {
  const _SupportPage();

  Future<void> _openFeedback(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final msg = context.tr('Tidak ada browser untuk membuka halaman masukan.', 'No browser available to open the feedback page.');
    final opened = await launchUrl(Uri.parse(AppStrings.feedbackUrl), mode: LaunchMode.externalApplication);
    if (!opened) messenger.showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) => _SubPage(
        title: context.tr('Bantuan & dukungan', 'Help & support'),
        children: [
          _Group(rows: [
            _Row(
              icon: Icons.feedback_outlined,
              title: context.tr(AppStrings.feedbackTitle, 'Send feedback'),
              subtitle: context.tr('Laporkan masalah atau usulkan fitur melalui GitHub',
                  'Report a problem or suggest a feature on GitHub'),
              trailing: Icon(Icons.open_in_new_rounded, size: 18.0, color: AppColors.textSub(context)),
              onTap: () => _openFeedback(context),
            ),
            _Row(
              leading: const Text('🥔', style: TextStyle(fontSize: 22)),
              title: context.tr('Traktir Cimol Kentang', 'Buy the developer a snack'),
              subtitle: context.tr('Dukung pengembangan aplikasi secara sukarela',
                  'Support development, any amount is welcome'),
              trailing: Icon(Icons.chevron_right_rounded, color: AppColors.textSub(context)),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DonateScreen())),
            ),
          ]),
        ],
      );
}

// ---------------------------------------------------------------------------
// Tentang

class _AboutPage extends StatelessWidget {
  const _AboutPage();

  @override
  Widget build(BuildContext context) {
    final text = AppColors.textPrimary(context);
    return _SubPage(
      title: context.tr('Tentang aplikasi', 'About'),
      children: [
        _Group(rows: [
          _Row(
            leading: ClipRRect(
              borderRadius: BorderRadius.circular(8.0),
              child: Image.asset('assets/icon/app_logo.png',
                  width: 34.0,
                  height: 34.0,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Icon(Icons.apps_rounded, color: text)),
            ),
            title: AppStrings.appName,
            subtitle: context.tr(AppStrings.appTagline, AppStrings.appTaglineEn),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: AppDimensions.spaceM, vertical: AppDimensions.spaceXS),
              decoration:
                  BoxDecoration(color: AppColors.accentLavender(context), borderRadius: AppDimensions.roundedSmall),
              child: FutureBuilder<PackageInfo>(
                future: PackageInfo.fromPlatform(),
                builder: (_, snap) => Text(snap.hasData ? 'v${snap.data!.version}' : '',
                    style: AppTextStyles.badge.copyWith(color: text)),
              ),
            ),
          ),
          ListTile(
            leading: const OrcaMark(size: 34.0),
            title: Text(AppStrings.studioName,
                style: AppTextStyles.title
                    .copyWith(fontSize: 13.0, fontWeight: FontWeight.w800, letterSpacing: 2.0, color: text)),
            subtitle: Text(AppStrings.creatorCredit,
                style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSub(context))),
          ),
        ]),
      ],
    );
  }
}
