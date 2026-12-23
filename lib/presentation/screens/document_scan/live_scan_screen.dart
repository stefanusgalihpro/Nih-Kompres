import '../../../core/l10n/app_lang.dart';
import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import '../../../core/constants/app_colors.dart';
import '../../../services/image/document_edge_detector.dart';

/// Kamera scan: tepi kertas terlihat langsung, jepret otomatis saat kertas
/// diam, bisa banyak halaman. Semua di HP, tanpa internet.
/// Mengembalikan daftar path foto lewat Navigator.pop.
class LiveScanScreen extends StatefulWidget {
  const LiveScanScreen({super.key});

  @override
  State<LiveScanScreen> createState() => _LiveScanScreenState();
}

class _LiveScanScreenState extends State<LiveScanScreen> with WidgetsBindingObserver {
  CameraController? _cam;
  String? _error;
  final List<String> _shots = [];
  DocumentCorners? _corners;
  bool _busy = false;
  bool _capturing = false;
  bool _auto = true;
  int _stable = 0;
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);
  bool _flash = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  Future<void> _init() async {
    try {
      final cams = await availableCameras();
      final back = cams.firstWhere((c) => c.lensDirection == CameraLensDirection.back,
          orElse: () => cams.first);
      final c = CameraController(back, ResolutionPreset.veryHigh,
          enableAudio: false, imageFormatGroup: ImageFormatGroup.yuv420);
      await c.initialize();
      await c.setFlashMode(FlashMode.off);
      if (!mounted) return await c.dispose();
      setState(() => _cam = c);
      await c.startImageStream(_onFrame);
    } catch (e) {
      if (mounted) setState(() => _error = context.tr('Kamera tidak bisa dibuka. Izinkan akses kamera di Setelan HP.', 'The camera could not be opened. Allow camera access in your phone settings.'));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final c = _cam;
    if (c == null) return;
    if (state == AppLifecycleState.inactive) {
      _cam = null;
      c.dispose();
    } else if (state == AppLifecycleState.resumed) {
      _init();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cam?.dispose();
    super.dispose();
  }

  void _onFrame(CameraImage frame) {
    final now = DateTime.now();
    if (_busy || _capturing || now.difference(_last).inMilliseconds < 350) return;
    _busy = true;
    _last = now;
    final plane = frame.planes.first;
    final rotation = _cam?.description.sensorOrientation ?? 90;
    final bytes = Uint8List.fromList(plane.bytes);
    final w = frame.width, h = frame.height, stride = plane.bytesPerRow;
    Isolate.run(() => detectFromLuma(bytes, w, h, stride, rotation)).then((c) {
      if (!mounted) return;
      final prev = _corners;
      // Kertas yang masih keluar bingkai tidak dijepret otomatis: tulisannya bisa terpotong.
      final found = !c.isFull && !c.touchesFrame;
      _stable = found && prev != null && !prev.isFull && _moved(prev, c) < 0.025 ? _stable + 1 : 0;
      setState(() => _corners = c);
      if (_auto && _stable >= 3) _capture();
    }).whenComplete(() => _busy = false);
  }

  static double _moved(DocumentCorners a, DocumentCorners b) {
    var m = 0.0;
    for (var i = 0; i < 4; i++) {
      m = math.max(m, a.points[i].distanceTo(b.points[i]));
    }
    return m;
  }

  /// Bangun gambar abu-abu kecil dari bidang Y (terang) lalu deteksi kertas.
  static DocumentCorners detectFromLuma(Uint8List y, int w, int h, int stride, int rotation) {
    final step = math.max(1, (math.max(w, h) / 320).ceil());
    final sw = w ~/ step, sh = h ~/ step;
    var im = img.Image(width: sw, height: sh, numChannels: 1);
    for (var yy = 0; yy < sh; yy++) {
      final row = yy * step * stride;
      for (var xx = 0; xx < sw; xx++) {
        final v = y[row + xx * step];
        im.setPixelRgb(xx, yy, v, v, v);
      }
    }
    if (rotation != 0) im = img.copyRotate(im, angle: rotation);
    return DocumentEdgeDetector.detectImage(im);
  }

  Future<void> _capture() async {
    final c = _cam;
    if (c == null || _capturing) return;
    setState(() => _capturing = true);
    try {
      await c.stopImageStream();
      final file = await c.takePicture();
      _shots.add(file.path);
      _stable = 0;
      _corners = null;
    } catch (_) {
      // abaikan, coba lagi
    }
    if (!mounted) return;
    setState(() => _capturing = false);
    // Jeda singkat supaya halaman berikutnya tidak langsung terjepret.
    _last = DateTime.now().add(const Duration(milliseconds: 1200));
    try {
      await c.startImageStream(_onFrame);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final c = _cam;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                  onPressed: () => Navigator.of(context).pop(_shots),
                  tooltip: context.tr('Tutup', 'Close'),
                ),
                const Spacer(),
                IconButton(
                  icon: Icon(_flash ? Icons.flash_on_rounded : Icons.flash_off_rounded, color: Colors.white),
                  tooltip: context.tr('Lampu kilat', 'Flash'),
                  onPressed: c == null
                      ? null
                      : () async {
                          _flash = !_flash;
                          await c.setFlashMode(_flash ? FlashMode.torch : FlashMode.off);
                          setState(() {});
                        },
                ),
                TextButton(
                  onPressed: () => setState(() {
                    _auto = !_auto;
                    _stable = 0;
                  }),
                  child: Text(_auto ? context.tr('Otomatis', 'Auto') : context.tr('Manual', 'Manual'), style: const TextStyle(color: Colors.white)),
                ),
              ],
            ),
            Expanded(
              child: Center(
                child: _error != null
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
                      )
                    : c == null || !c.value.isInitialized
                        ? const CircularProgressIndicator(color: Colors.white)
                        : AspectRatio(
                            aspectRatio: 1 / c.value.aspectRatio,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                CameraPreview(c),
                                CustomPaint(painter: _CornerPainter(_corners, _stable)),
                                if (_capturing) const ColoredBox(color: Color(0x66FFFFFF)),
                              ],
                            ),
                          ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
              child: Text(
                _corners == null || _corners!.isFull
                    ? context.tr('Arahkan kamera ke kertas, taruh di permukaan gelap', 'Point the camera at the paper, on a dark surface')
                    : _corners!.touchesFrame
                        ? context.tr('Mundurkan kamera sampai seluruh kertas terlihat', 'Move back until the whole page is visible')
                    : _auto
                        ? context.tr('Tahan sebentar…', 'Hold still…')
                        : context.tr('Kertas terdeteksi, tekan tombol untuk jepret', 'Paper detected. Tap the button to capture'),
                style: const TextStyle(color: Colors.white70),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: Row(
                children: [
                  SizedBox(
                    width: 96,
                    child: Text(context.tr('${_shots.length} hal.', '${_shots.length} pg.'),
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: _capture,
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 4),
                      ),
                      padding: const EdgeInsets.all(5),
                      child: const DecoratedBox(
                        decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                      ),
                    ),
                  ),
                  const Spacer(),
                  SizedBox(
                    width: 96,
                    child: TextButton(
                      onPressed: _shots.isEmpty ? null : () => Navigator.of(context).pop(_shots),
                      child: Text(context.tr('Selesai', 'Done')),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CornerPainter extends CustomPainter {
  final DocumentCorners? corners;
  final int stable;
  _CornerPainter(this.corners, this.stable);

  @override
  void paint(Canvas canvas, Size size) {
    final c = corners;
    if (c == null || c.isFull) return;
    final path = Path()..moveTo(c.points[0].x * size.width, c.points[0].y * size.height);
    for (final p in c.points.skip(1)) {
      path.lineTo(p.x * size.width, p.y * size.height);
    }
    path.close();
    final color = stable >= 2 ? AppColors.lavender : Colors.white;
    canvas.drawPath(path, Paint()..color = color.withValues(alpha: 0.25));
    canvas.drawPath(path, Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3);
  }

  @override
  bool shouldRepaint(_CornerPainter old) => old.corners != corners || old.stable != stable;
}
