import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:nih_kompress/data/models/compression_preset.dart';
import 'package:nih_kompress/services/image/image_batch_processor.dart';
import 'package:nih_kompress/services/image/image_compressor_service.dart';
import 'package:nih_kompress/services/image/image_models.dart';

/// Gambar bergradasi + noise supaya tidak terkompres terlalu mudah.
img.Image _photo(int w, int h, {bool transparent = false}) {
  final image = img.Image(width: w, height: h, numChannels: transparent ? 4 : 3);
  for (final p in image) {
    final noise = (p.x * 31 + p.y * 17) % 50;
    p.setRgba((p.x * 255 ~/ w + noise) % 256, (p.y * 255 ~/ h + noise) % 256, (p.x + p.y) % 256,
        transparent && p.x < w ~/ 2 ? 0 : 255);
  }
  return image;
}

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('nihkompress_test_'));
  tearDown(() => tmp.deleteSync(recursive: true));

  CompressionWorkerResult run(img.Image source, {required Uint8List bytes, int targetBytes = 0, int? maxDimension}) {
    return ImageCompressorService.compressBytes(
      inputBytes: bytes,
      originalSize: bytes.length,
      outputPathWithoutExtension: '${tmp.path}/hasil',
      targetBytes: targetBytes,
      defaultQuality: 80,
      maxDimension: maxDimension,
    );
  }

  test('foto tanpa transparansi disimpan sebagai .jpg', () {
    final bytes = img.encodePng(_photo(400, 300));
    final result = run(_photo(400, 300), bytes: bytes);
    expect(result.outputPath, endsWith('.jpg'));
    expect(img.decodeJpg(File(result.outputPath).readAsBytesSync()), isNotNull);
  });

  test('PNG transparan tetap .png dan transparansinya terjaga', () {
    final bytes = img.encodePng(_photo(400, 300, transparent: true));
    final result = run(_photo(400, 300, transparent: true), bytes: bytes);
    expect(result.outputPath, endsWith('.png'));
    final out = img.decodePng(File(result.outputPath).readAsBytesSync())!;
    expect(out.getPixel(10, 10).a, 0);
    expect(out.getPixel(390, 10).a, greaterThan(0));
  });

  test('maxDimension membatasi sisi terpanjang', () {
    final bytes = img.encodeJpg(_photo(1200, 600));
    final result = run(_photo(1200, 600), bytes: bytes, maxDimension: 600);
    final out = img.decodeJpg(File(result.outputPath).readAsBytesSync())!;
    expect(out.width, 600);
    expect(out.height, 300);
  });

  test('target ukuran tercapai bila memungkinkan', () {
    final bytes = img.encodeJpg(_photo(2000, 1500), quality: 100);
    final result = run(_photo(2000, 1500), bytes: bytes, targetBytes: 300 * 1024);
    expect(result.resultBytes, lessThanOrEqualTo(300 * 1024));
    expect(result.qualityNotice, isNull);
  });

  test('target mustahil memberi catatan kualitas, bukan klaim palsu', () {
    final bytes = img.encodeJpg(_photo(2000, 1500), quality: 100);
    final result = run(_photo(2000, 1500), bytes: bytes, targetBytes: 1024);
    expect(result.resultBytes, greaterThan(1024));
    expect(result.qualityNotice, isNotNull);
  });

  test('berkas yang bukan gambar menghasilkan error', () {
    expect(() => run(_photo(1, 1), bytes: Uint8List.fromList([1, 2, 3])), throwsException);
  });

  test('nama keluaran batch tanpa ekstensi dan pakai nama preset', () {
    final base = ImageBatchProcessor.compressionOutputBase(
      outputDirectory: '/out',
      originalPath: '/foto/liburan.pantai.PNG',
      presetName: CompressionPresetType.medium.name,
    );
    expect(base, endsWith('liburan.pantai_nihkompress_sedang'));
  });

  test('preset kustom memakai target pengguna', () {
    const options = ImageCompressionOptions(preset: CompressionPresetType.custom, customTargetBytes: 12345);
    expect(options.effectiveTargetBytes, 12345);
    const fallback = ImageCompressionOptions(preset: CompressionPresetType.small);
    expect(fallback.effectiveTargetBytes, 100 * 1024);
  });
}
