import '../../../core/l10n/app_lang.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/theme/text_styles.dart';

const _kOnboardingDoneKey = 'onboarding_done_v1';

/// Perkenalan singkat untuk pengguna baru. Muncul sekali, bisa dilewati.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  static Future<bool> shouldShow() async {
    final prefs = await SharedPreferences.getInstance();
    return !(prefs.getBool(_kOnboardingDoneKey) ?? false);
  }

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingPage {
  final IconData icon;
  final String title;
  final String body;
  _OnboardingPage(this.icon, this.title, this.body);
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _controller = PageController();
  int _page = 0;

  List<_OnboardingPage> get _pages => [
    _OnboardingPage(
      Icons.lock_outline_rounded,
      context.tr('Berkas Anda tetap di HP', 'Your files stay on your phone'),
      context.tr('Semua foto dan PDF diproses langsung di perangkat. Tidak ada yang diunggah, tanpa akun, tanpa iklan.', 'Every photo and PDF is processed on your device. Nothing is uploaded. No account, no ads.'),
    ),
    _OnboardingPage(
      Icons.compress_rounded,
      context.tr('Siap untuk berkas pendaftaran', 'Ready for application files'),
      context.tr('Pas foto 3×4, scan KTP, atau PDF di bawah 1 MB untuk CPNS, beasiswa, dan lamaran kerja: cukup pilih, lalu proses.', '3×4 ID photos, ID card scans, or PDFs under 1 MB for civil service, scholarship, and job applications: just choose and process.'),
    ),
    _OnboardingPage(
      Icons.ios_share_rounded,
      context.tr('Langsung dari Galeri atau WhatsApp', 'Straight from Gallery or WhatsApp'),
      context.tr('Pilih foto atau PDF di aplikasi lain, ketuk Bagikan, lalu pilih ${AppStrings.appName}.', 'Choose a photo or PDF in another app, tap Share, then pick ${AppStrings.appName}.'),
    ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kOnboardingDoneKey, true);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _page == _pages.length - 1;
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.bg(context),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppDimensions.spaceL),
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _finish,
                    child: Text(context.tr('Lewati', 'Skip'), style: context.text.bodySmall),
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _controller,
                    itemCount: _pages.length,
                    onPageChanged: (i) => setState(() => _page = i),
                    itemBuilder: (context, i) => _buildPage(_pages[i]),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < _pages.length; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.symmetric(horizontal: 4.0),
                        width: i == _page ? 22.0 : 8.0,
                        height: 8.0,
                        decoration: BoxDecoration(
                          color: i == _page ? AppColors.textPrimary(context) : AppColors.accentLilac(context),
                          borderRadius: BorderRadius.circular(4.0),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppDimensions.spaceL),
                SizedBox(
                  width: double.infinity,
                  height: 52.0,
                  child: ElevatedButton(
                    onPressed: isLast
                        ? _finish
                        : () => _controller.nextPage(
                              duration: const Duration(milliseconds: 280),
                              curve: Curves.easeOut,
                            ),
                    child: Text(isLast ? context.tr('Mulai', 'Start') : context.tr('Lanjut', 'Next')),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPage(_OnboardingPage page) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 112.0,
          height: 112.0,
          decoration: BoxDecoration(
            color: AppColors.accentLavender(context),
            shape: BoxShape.circle,
          ),
          child: Icon(page.icon, size: 52.0, color: AppColors.textPrimary(context)),
        ),
        const SizedBox(height: AppDimensions.spaceXL),
        Text(page.title, style: context.text.headline, textAlign: TextAlign.center),
        const SizedBox(height: AppDimensions.spaceM),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimensions.spaceM),
          child: Text(
            page.body,
            style: context.text.subtitle.copyWith(height: 1.5),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}
