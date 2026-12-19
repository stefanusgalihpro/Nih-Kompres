import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:nih_kompress/data/models/photo_size_preset.dart';
import 'package:nih_kompress/services/image/image_compressor_service.dart';

void main() {
  test('ukuran pas foto pada 300 DPI', () {
    expect(PhotoSizePreset.pasFoto3x4.exactSize, (width: 354, height: 472));
    expect(PhotoSizePreset.pasFoto4x6.exactSize, (width: 472, height: 709));
    expect(PhotoSizePreset.scanKtp.exactSize, isNull);
  });

  test('cropToSize memotong tengah dan menghasilkan ukuran tepat', () {
    final landscape = img.Image(width: 1200, height: 800);
    final out = ImageCompressorService.cropToSize(landscape, 354, 472);
    expect(out.width, 354);
    expect(out.height, 472);
  });

  test('pas foto tidak diperkecil lagi saat mengejar batas ukuran', () {
    final tmp = Directory.systemTemp.createTempSync('nihkompress_pas_');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final photo = img.Image(width: 2000, height: 3000);
    for (final p in photo) {
      p.setRgb((p.x * 7) % 256, (p.y * 3) % 256, (p.x + p.y) % 256);
    }
    final bytes = img.encodeJpg(photo);
    final result = ImageCompressorService.compressBytes(
      inputBytes: bytes,
      originalSize: bytes.length,
      outputPathWithoutExtension: '${tmp.path}/pas',
      targetBytes: 200 * 1024,
      defaultQuality: 80,
      exactWidth: 354,
      exactHeight: 472,
    );
    final out = img.decodeJpg(File(result.outputPath).readAsBytesSync())!;
    expect((out.width, out.height), (354, 472));
    expect(result.resultBytes, lessThanOrEqualTo(200 * 1024));
  });
}
