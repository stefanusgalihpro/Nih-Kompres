import 'package:flutter/material.dart';

abstract final class AppDimensions {
  // Border Radii
  static const double radiusSmall = 12.0;
  static const double radiusMedium = 18.0;
  static const double radiusLarge = 24.0;
  static const double radiusExtraLarge = 32.0;

  static final BorderRadius roundedSmall = BorderRadius.circular(radiusSmall);
  static final BorderRadius roundedMedium = BorderRadius.circular(radiusMedium);
  static final BorderRadius roundedLarge = BorderRadius.circular(radiusLarge);
  static final BorderRadius roundedExtraLarge = BorderRadius.circular(radiusExtraLarge);

  // Paddings & Spacings
  static const double spaceXS = 4.0;
  static const double spaceS = 8.0;
  static const double spaceM = 16.0;
  static const double spaceL = 24.0;
  static const double spaceXL = 32.0;

  // Icon Sizes
  static const double iconS = 18.0;
  static const double iconM = 24.0;
  static const double iconL = 32.0;
  static const double iconXL = 44.0;

  // Elevations
  static const double elevationNone = 0.0;
  static const double elevationSoft = 2.0;

  // Card Dimensions
  static const double heroCardHeight = 168.0;
  static const double toolTileHeight = 118.0;
}
