import 'package:flutter/material.dart';

/// Nih Kompress Color Palette
/// Soft Feminine Minimalist Design Direction (Light & Dark Mauve)
abstract final class AppColors {
  // Primary & Accent Brand Colors (Light)
  static const Color lavender = Color(0xFFE9DDFB);
  static const Color softPink = Color(0xFFF9DCE9);
  static const Color lilac = Color(0xFFD9C5F2);
  static const Color blushWhite = Color(0xFFFFF7FB);
  static const Color mediumPurple = Color(0xFFA98BCB);
  static const Color deepMauve = Color(0xFF55445F);

  // Functional & State Colors
  static const Color white = Color(0xFFFFFFFF);
  static const Color cardShadow = Color(0x0F55445F);
  static const Color divider = Color(0xFFF0E5F5);
  static const Color success = Color(0xFF5CB887);
  static const Color warning = Color(0xFFE6A23C);
  static const Color error = Color(0xFFD9534F);

  // Surface Tints (Light)
  static const Color surfaceLavender = Color(0xFFF4EEFD);
  static const Color surfacePink = Color(0xFFFCF0F6);
  static const Color textSecondary = Color(0xFF867292);
  static const Color textMuted = Color(0xFFA89BB2);

  // Soft Mauve Dark Palette
  static const Color darkBackground = Color(0xFF17121B);
  static const Color darkSurface = Color(0xFF221B28);
  static const Color darkCard = Color(0xFF2B2233);
  static const Color darkLavender = Color(0xFF3A2D4A);
  static const Color darkPink = Color(0xFF452B3B);
  static const Color darkLilac = Color(0xFF4A3B5C);
  static const Color darkDivider = Color(0xFF3B2F45);
  static const Color darkTextPrimary = Color(0xFFF5EFFA);
  static const Color darkTextSecondary = Color(0xFFBFB1CC);
  static const Color darkTextMuted = Color(0xFF8E7F9E);

  // Context-aware helpers
  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color bg(BuildContext context) =>
      isDark(context) ? darkBackground : blushWhite;

  static Color card(BuildContext context) =>
      isDark(context) ? darkCard : white;

  static Color surface(BuildContext context) =>
      isDark(context) ? darkSurface : surfaceLavender;

  static Color textPrimary(BuildContext context) =>
      isDark(context) ? darkTextPrimary : deepMauve;

  static Color textSub(BuildContext context) =>
      isDark(context) ? darkTextSecondary : textSecondary;

  static Color textHint(BuildContext context) =>
      isDark(context) ? darkTextMuted : textMuted;

  static Color border(BuildContext context) =>
      isDark(context) ? darkDivider : divider;

  static Color accentLavender(BuildContext context) =>
      isDark(context) ? darkLavender : lavender;

  static Color accentPink(BuildContext context) =>
      isDark(context) ? darkPink : softPink;

  static Color accentLilac(BuildContext context) =>
      isDark(context) ? darkLilac : lilac;
}
