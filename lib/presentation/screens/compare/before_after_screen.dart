import '../../../core/l10n/app_lang.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/utils/file_size_formatter.dart';
import '../../shared_widgets/custom_app_bar.dart';

/// Geser garis di tengah untuk membandingkan foto asli dan hasil kompres.
/// Bisa dicubit untuk zoom, karena perbedaan kualitas paling terlihat di detail.
class BeforeAfterScreen extends StatefulWidget {
  final String originalPath;
  final String resultPath;

  const BeforeAfterScreen({
    super.key,
    required this.originalPath,
    required this.resultPath,
  });

  @override
  State<BeforeAfterScreen> createState() => _BeforeAfterScreenState();
}

class _BeforeAfterScreenState extends State<BeforeAfterScreen> {
  double _split = 0.5;

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.textPrimary(context);
    final subColor = AppColors.textSub(context);
    final originalSize = File(widget.originalPath).lengthSync();
    final resultSize = File(widget.resultPath).lengthSync();
    // Batasi resolusi decode: layar tidak butuh resolusi penuh,
    // dan foto 48 MP bisa menghabiskan RAM. Dua kali lebar layar cukup untuk zoom.
    final decodeWidth =
        (MediaQuery.sizeOf(context).width * MediaQuery.devicePixelRatioOf(context) * 2).round();

    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: CustomAppBar(title: context.tr('Sebelum & Sesudah', 'Before & After'), showBackButton: true),
      body: Column(
        children: [
          Expanded(
            child: InteractiveViewer(
              maxScale: 6.0,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.file(File(widget.resultPath), fit: BoxFit.contain, cacheWidth: decodeWidth),
                  ClipRect(
                    clipper: _LeftClipper(_split),
                    child: Image.file(File(widget.originalPath), fit: BoxFit.contain, cacheWidth: decodeWidth),
                  ),
                  Align(
                    alignment: Alignment(_split * 2 - 1, 0),
                    child: Container(width: 2.0, color: AppColors.white),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppDimensions.spaceL),
            child: Column(
              children: [
                Slider(
                  value: _split,
                  activeColor: AppColors.mediumPurple,
                  onChanged: (v) => setState(() => _split = v),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _Label(context.tr('◀ Asli', '◀ Original'), FileSizeFormatter.formatBytes(originalSize), textColor, subColor),
                    _Label(context.tr('Hasil ▶', 'Result ▶'), FileSizeFormatter.formatBytes(resultSize), textColor, subColor),
                  ],
                ),
                const SizedBox(height: AppDimensions.spaceS),
                Text(
                  context.tr('Geser slider untuk membandingkan. Cubit gambar untuk zoom ke detail.', 'Drag the slider to compare. Pinch to zoom into details.'),
                  style: AppTextStyles.bodySmall.copyWith(color: subColor),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LeftClipper extends CustomClipper<Rect> {
  final double fraction;
  const _LeftClipper(this.fraction);

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width * fraction, size.height);

  @override
  bool shouldReclip(_LeftClipper oldClipper) => oldClipper.fraction != fraction;
}

class _Label extends StatelessWidget {
  final String title;
  final String size;
  final Color textColor;
  final Color subColor;
  const _Label(this.title, this.size, this.textColor, this.subColor);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(title, style: AppTextStyles.bodySmall.copyWith(color: subColor)),
        Text(size, style: AppTextStyles.title.copyWith(fontSize: 14.0, color: textColor)),
      ],
    );
  }
}
