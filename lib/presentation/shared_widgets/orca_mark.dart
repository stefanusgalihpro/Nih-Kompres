import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_strings.dart';

/// Simbol ORCA STUDIO (orca yang membentuk huruf O).
/// Warna mengikuti tema: mauve di mode terang, terang di mode gelap.
class OrcaMark extends StatelessWidget {
  final double size;
  final Color? color;

  const OrcaMark({super.key, this.size = 24.0, this.color});

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      'assets/brand/orca_mark.svg',
      width: size,
      height: size,
      semanticsLabel: AppStrings.studioName,
      colorFilter: ColorFilter.mode(
        color ?? AppColors.textPrimary(context),
        BlendMode.srcIn,
      ),
    );
  }
}

/// Simbol + tulisan "ORCA STUDIO" dalam satu baris.
class OrcaLockup extends StatelessWidget {
  final double markSize;
  final String? prefix;

  const OrcaLockup({super.key, this.markSize = 20.0, this.prefix});

  @override
  Widget build(BuildContext context) {
    final color = AppColors.textPrimary(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (prefix != null) ...[
          Text(prefix!, style: TextStyle(fontSize: markSize * 0.6, color: AppColors.textSub(context))),
          SizedBox(width: markSize * 0.35),
        ],
        OrcaMark(size: markSize, color: color),
        SizedBox(width: markSize * 0.4),
        Text(
          AppStrings.studioName,
          style: TextStyle(
            fontSize: markSize * 0.62,
            fontWeight: FontWeight.w800,
            letterSpacing: markSize * 0.1,
            color: color,
          ),
        ),
      ],
    );
  }
}
