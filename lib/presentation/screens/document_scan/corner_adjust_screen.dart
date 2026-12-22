import '../../../core/l10n/app_lang.dart';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/theme/text_styles.dart';
import '../../../services/image/document_edge_detector.dart';
import '../../shared_widgets/custom_app_bar.dart';

/// Menggeser 4 sudut kertas. Mengembalikan [DocumentCorners] lewat Navigator.pop.
class CornerAdjustScreen extends StatefulWidget {
  final String imagePath;
  final DocumentCorners initial;

  const CornerAdjustScreen({super.key, required this.imagePath, required this.initial});

  @override
  State<CornerAdjustScreen> createState() => _CornerAdjustScreenState();
}

class _CornerAdjustScreenState extends State<CornerAdjustScreen> {
  late DocumentCorners _corners = widget.initial;
  Size? _imageSize;

  @override
  void initState() {
    super.initState();
    // Rasio foto dibutuhkan untuk menempatkan titik sudut tepat di atas gambar.
    final stream = FileImage(File(widget.imagePath)).resolve(const ImageConfiguration());
    stream.addListener(ImageStreamListener((info, _) {
      if (mounted) {
        setState(() => _imageSize = Size(info.image.width.toDouble(), info.image.height.toDouble()));
      }
    }));
  }

  @override
  Widget build(BuildContext context) {
    final subColor = AppColors.textSub(context);
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: CustomAppBar(title: context.tr('Atur Tepi Kertas', 'Adjust Paper Edges'), showBackButton: true),
      body: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(AppDimensions.spaceL),
              child: _imageSize == null
                  ? const Center(child: CircularProgressIndicator())
                  : LayoutBuilder(builder: (context, box) => _buildEditor(box)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppDimensions.spaceL, 0, AppDimensions.spaceL, AppDimensions.spaceL),
            child: Column(
              children: [
                Text(
                  context.tr('Geser titik ke sudut kertas. Hasilnya akan dipotong dan diluruskan.', 'Drag the points to the paper corners. The result is cropped and straightened.'),
                  style: AppTextStyles.bodySmall.copyWith(color: subColor),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppDimensions.spaceM),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => setState(() => _corners = DocumentCorners.full),
                        child: Text(context.tr('Seluruh Foto', 'Whole Photo')),
                      ),
                    ),
                    const SizedBox(width: AppDimensions.spaceS),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => Navigator.of(context).pop(_corners),
                        child: Text(context.tr('Simpan', 'Save')),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEditor(BoxConstraints box) {
    final img = _imageSize!;
    final scale = math.min(box.maxWidth / img.width, box.maxHeight / img.height);
    final w = img.width * scale;
    final h = img.height * scale;

    return Center(
      child: SizedBox(
        width: w,
        height: h,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(child: Image.file(File(widget.imagePath), fit: BoxFit.fill, cacheWidth: 1600)),
            Positioned.fill(child: CustomPaint(painter: _QuadPainter(_corners))),
            for (var i = 0; i < 4; i++)
              Positioned(
                left: _corners.points[i].x * w - 22,
                top: _corners.points[i].y * h - 22,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanUpdate: (d) => setState(() {
                    final p = _corners.points[i];
                    _corners = _corners.copyWithPoint(
                      i,
                      math.Point(p.x + d.delta.dx / w, p.y + d.delta.dy / h),
                    );
                  }),
                  child: Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: AppColors.white,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.mediumPurple, width: 3),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _QuadPainter extends CustomPainter {
  final DocumentCorners corners;
  const _QuadPainter(this.corners);

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    for (var i = 0; i < 4; i++) {
      final p = Offset(corners.points[i].x * size.width, corners.points[i].y * size.height);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    path.close();
    canvas.drawPath(
      Path.combine(PathOperation.difference, Path()..addRect(Offset.zero & size), path),
      Paint()..color = Colors.black.withValues(alpha: 0.45),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = AppColors.mediumPurple
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
  }

  @override
  bool shouldRepaint(_QuadPainter old) => old.corners != corners;
}
