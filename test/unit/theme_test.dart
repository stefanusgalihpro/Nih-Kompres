import 'package:flutter_test/flutter_test.dart';
import 'package:nih_kompress/core/constants/app_colors.dart';
import 'package:nih_kompress/core/theme/app_theme.dart';
import 'package:nih_kompress/data/models/compression_preset.dart';
import 'package:nih_kompress/data/models/conversion_format.dart';

void main() {
  group('Design Tokens & Model Tests', () {
    test('Verify Brand Palette Hex Codes', () {
      expect(AppColors.lavender.toARGB32(), equals(0xFFE9DDFB));
      expect(AppColors.softPink.toARGB32(), equals(0xFFF9DCE9));
      expect(AppColors.lilac.toARGB32(), equals(0xFFD9C5F2));
      expect(AppColors.blushWhite.toARGB32(), equals(0xFFFFF7FB));
      expect(AppColors.mediumPurple.toARGB32(), equals(0xFFA98BCB));
      expect(AppColors.deepMauve.toARGB32(), equals(0xFF55445F));
    });

    test('ThemeData is initialized with Material 3', () {
      final theme = AppTheme.lightTheme;
      expect(theme.useMaterial3, isTrue);
      expect(theme.scaffoldBackgroundColor, equals(AppColors.blushWhite));
      expect(theme.colorScheme.primary, equals(AppColors.deepMauve));
      expect(theme.colorScheme.primaryContainer, equals(AppColors.lavender));
      expect(theme.colorScheme.secondaryContainer, equals(AppColors.softPink));
    });

    test('Compression Presets conform to requirements', () {
      expect(CompressionPresetType.small.targetBytes, equals(100 * 1024));
      expect(CompressionPresetType.medium.targetBytes, equals(300 * 1024));
      expect(CompressionPresetType.large.targetBytes, equals(500 * 1024));
      expect(CompressionPresetType.custom.targetBytes, equals(0));
    });

    test('Conversion Format supports required image types', () {
      expect(ConversionFormat.jpg.extension, equals('jpg'));
      expect(ConversionFormat.png.extension, equals('png'));
      expect(ConversionFormat.webp.extension, equals('webp'));
    });
  });
}
