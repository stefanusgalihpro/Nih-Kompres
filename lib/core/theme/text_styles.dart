import 'package:flutter/material.dart';
import '../constants/app_colors.dart';

abstract final class AppTextStyles {
  // Display & Headlines
  static const TextStyle display = TextStyle(
    fontSize: 26.0,
    fontWeight: FontWeight.w700,
    color: AppColors.deepMauve,
    letterSpacing: -0.5,
    height: 1.25,
  );

  static const TextStyle headline = TextStyle(
    fontSize: 20.0,
    fontWeight: FontWeight.w700,
    color: AppColors.deepMauve,
    letterSpacing: -0.3,
    height: 1.3,
  );

  static const TextStyle title = TextStyle(
    fontSize: 16.0,
    fontWeight: FontWeight.w600,
    color: AppColors.deepMauve,
    letterSpacing: -0.2,
    height: 1.35,
  );

  static const TextStyle subtitle = TextStyle(
    fontSize: 14.0,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
    height: 1.4,
  );

  // Body Text
  static const TextStyle body = TextStyle(
    fontSize: 14.0,
    fontWeight: FontWeight.w400,
    color: AppColors.deepMauve,
    height: 1.5,
  );

  static const TextStyle bodySmall = TextStyle(
    fontSize: 12.0,
    fontWeight: FontWeight.w400,
    color: AppColors.textSecondary,
    height: 1.4,
  );

  // Labels & Buttons
  static const TextStyle button = TextStyle(
    fontSize: 14.0,
    fontWeight: FontWeight.w600,
    color: AppColors.deepMauve,
    letterSpacing: 0.1,
  );

  static const TextStyle chip = TextStyle(
    fontSize: 12.0,
    fontWeight: FontWeight.w600,
    color: AppColors.deepMauve,
  );

  static const TextStyle badge = TextStyle(
    fontSize: 11.0,
    fontWeight: FontWeight.w700,
    color: AppColors.deepMauve,
    letterSpacing: 0.2,
  );
}

/// Gaya teks yang warnanya mengikuti mode terang/gelap.
///
/// Pakai `context.text.title` alih-alih `AppTextStyles.title` supaya teks tidak
/// berwarna gelap di atas latar gelap. Warna tetap dari palet yang sama.
extension AppThemedTextX on BuildContext {
  AppThemedText get text => AppThemedText(this);
}

class AppThemedText {
  final BuildContext _context;
  const AppThemedText(this._context);

  Color get _primary => AppColors.textPrimary(_context);
  Color get _secondary => AppColors.textSub(_context);

  TextStyle get display => AppTextStyles.display.copyWith(color: _primary);
  TextStyle get headline => AppTextStyles.headline.copyWith(color: _primary);
  TextStyle get title => AppTextStyles.title.copyWith(color: _primary);
  TextStyle get subtitle => AppTextStyles.subtitle.copyWith(color: _secondary);
  TextStyle get body => AppTextStyles.body.copyWith(color: _primary);
  TextStyle get bodySmall => AppTextStyles.bodySmall.copyWith(color: _secondary);
  TextStyle get button => AppTextStyles.button;
  TextStyle get chip => AppTextStyles.chip.copyWith(color: _primary);
  TextStyle get badge => AppTextStyles.badge.copyWith(color: _primary);
}
