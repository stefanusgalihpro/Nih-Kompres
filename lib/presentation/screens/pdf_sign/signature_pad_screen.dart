import '../../../core/l10n/app_lang.dart';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../shared_widgets/custom_app_bar.dart';

/// Gambar tanda tangan dengan jari. Mengembalikan PNG bening.
class SignaturePadScreen extends StatefulWidget {
  const SignaturePadScreen({super.key});

  @override
  State<SignaturePadScreen> createState() => _SignaturePadScreenState();
}

class _SignaturePadScreenState extends State<SignaturePadScreen> {
  final List<List<Offset>> _strokes = [];
  Size _size = Size.zero;
  static const _ink = Color(0xFF141E5A);

  Future<void> _done() async {
    final pts = _strokes.expand((s) => s).toList();
    if (pts.isEmpty) return;
    var minX = pts.first.dx, maxX = minX, minY = pts.first.dy, maxY = minY;
    for (final p in pts) {
      if (p.dx < minX) minX = p.dx;
      if (p.dx > maxX) maxX = p.dx;
      if (p.dy < minY) minY = p.dy;
      if (p.dy > maxY) maxY = p.dy;
    }
    const pad = 10.0, scale = 3.0;
    final rect = Rect.fromLTRB(minX - pad, minY - pad, maxX + pad, maxY + pad);
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    canvas.scale(scale);
    canvas.translate(-rect.left, -rect.top);
    _SigPainter(_strokes, _ink).paint(canvas, _size);
    final image = await rec.endRecording().toImage(
        (rect.width * scale).ceil(), (rect.height * scale).ceil());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (!mounted || data == null) return;
    Navigator.of(context).pop(Uint8List.view(data.buffer));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: CustomAppBar(title: context.tr('Gambar tanda tangan', 'Draw signature')),
      body: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: LayoutBuilder(builder: (context, c) {
                _size = c.biggest;
                return GestureDetector(
                  onPanStart: (d) => setState(() => _strokes.add([d.localPosition])),
                  onPanUpdate: (d) => setState(() => _strokes.last.add(d.localPosition)),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border(context)),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: CustomPaint(
                        painter: _SigPainter(_strokes, _ink),
                        child: _strokes.isEmpty
                            ? Center(
                                child: Text(context.tr('Tanda tangan di sini', 'Sign here'),
                                    style: TextStyle(color: Colors.black38, fontSize: 16)))
                            : const SizedBox.expand(),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: Row(
              children: [
                TextButton(
                  onPressed: _strokes.isEmpty ? null : () => setState(_strokes.clear),
                  child: Text(context.tr('Hapus', 'Delete')),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: _strokes.isEmpty ? null : _done,
                  child: Text(context.tr('Pakai', 'Use')),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SigPainter extends CustomPainter {
  final List<List<Offset>> strokes;
  final Color color;
  _SigPainter(this.strokes, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final s in strokes) {
      if (s.length == 1) {
        canvas.drawCircle(s.first, 1.5, paint..style = PaintingStyle.fill);
        paint.style = PaintingStyle.stroke;
        continue;
      }
      final path = Path()..moveTo(s.first.dx, s.first.dy);
      for (var i = 1; i < s.length; i++) {
        final mid = Offset.lerp(s[i - 1], s[i], 0.5)!;
        path.quadraticBezierTo(s[i - 1].dx, s[i - 1].dy, mid.dx, mid.dy);
      }
      path.lineTo(s.last.dx, s.last.dy);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_SigPainter old) => true;
}
