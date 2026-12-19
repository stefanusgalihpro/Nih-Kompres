import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../navigation/main_navigation_screen.dart';
import '../../shared_widgets/orca_mark.dart';

/// Layar pembuka singkat: logo Nih Kompress, lalu "by ORCA STUDIO".
class SplashScreen extends StatefulWidget {
  final Duration duration;

  const SplashScreen(
      {super.key, this.duration = const Duration(milliseconds: 1200)});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Future.delayed(widget.duration, () {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        PageRouteBuilder(
          pageBuilder: (_, __, ___) => const MainNavigationScreen(),
          transitionDuration: const Duration(milliseconds: 300),
          transitionsBuilder: (_, anim, __, child) =>
              FadeTransition(opacity: anim, child: child),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      body: SafeArea(
        child: SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Spacer(),
              ClipRRect(
                borderRadius: BorderRadius.circular(28.0),
                child: Image.asset('assets/icon/app_logo.png',
                    width: 120.0, height: 120.0),
              ),
              const SizedBox(height: 20.0),
              Text(
                AppStrings.appName,
                style: TextStyle(
                  fontSize: 22.0,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary(context),
                ),
              ),
              const Spacer(),
              const OrcaLockup(markSize: 22.0, prefix: 'by'),
              const SizedBox(height: 32.0),
            ],
          ),
        ),
      ),
    );
  }
}
