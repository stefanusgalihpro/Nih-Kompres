// Menjalankan fungsi layanan lewat jalur aslinya (termasuk isolate), bukan
// hanya fungsi intinya, supaya kegagalan kirim-ke-isolate ketahuan di test.
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:nih_kompress/data/models/conversion_format.dart';
import 'package:nih_kompress/data/models/compression_preset.dart';
import 'package:nih_kompress/services/image/exif_cleaner_service.dart';
import 'package:nih_kompress/services/image/image_compressor_service.dart';
import 'package:nih_kompress/services/image/image_converter_service.dart';
import 'package:nih_kompress/services/image/image_models.dart';
import 'package:nih_kompress/services/image/ktp_combine_service.dart';

late Directory dir;

String _writePhoto(String name, {int w = 1200, int h = 900}) {
  final im = img.Image(width: w, height: h);
  for (final p in im) {
    p
      ..r = (p.x * 255 ~/ w)
      ..g = (p.y * 255 ~/ h)
      ..b = 120;
  }
  final path = '${dir.path}/$name';
  File(path).writeAsBytesSync(img.encodeJpg(im, quality: 95));
  return path;
}

ImageProcessingItem _item(String path) => ImageProcessingItem(
      id: path,
      originalPath: path,
      fileName: path.split('/').last,
      originalBytes: File(path).lengthSync(),
    );

void main() {
  setUp(() => dir = Directory.systemTemp.createTempSync('nk_real'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('compress photo end to end', () async {
    final item = await ImageCompressorService().compressSingleImage(
      item: _item(_writePhoto('a.jpg')),
      outputPathWithoutExtension: '${dir.path}/a_out',
      options: const ImageCompressionOptions(preset: CompressionPresetType.small),
    );
    expect(item.status, ImageProcessingStatus.success, reason: item.errorMessage);
    expect(File(item.resultPath!).existsSync(), isTrue);
  });

  test('compress pas foto 3x4 end to end', () async {
    final item = await ImageCompressorService().compressSingleImage(
      item: _item(_writePhoto('b.jpg')),
      outputPathWithoutExtension: '${dir.path}/b_out',
      options: const ImageCompressionOptions(exactWidth: 354, exactHeight: 472, overrideTargetBytes: 200 * 1024),
    );
    expect(item.status, ImageProcessingStatus.success, reason: item.errorMessage);
    final out = img.decodeImage(File(item.resultPath!).readAsBytesSync())!;
    expect([out.width, out.height], [354, 472]);
    expect(File(item.resultPath!).lengthSync(), lessThanOrEqualTo(200 * 1024));
  });

  test('clean EXIF end to end', () async {
    final res = await ExifCleanerService().cleanExif(
      item: _item(_writePhoto('c.jpg')),
      outputPath: '${dir.path}/c_out.jpg',
    );
    expect(res.item.status, ImageProcessingStatus.success, reason: res.item.errorMessage);
    expect(File(res.item.resultPath!).existsSync(), isTrue);
  });

  test('convert JPG to PNG end to end', () async {
    final item = await ImageConverterService().convertSingleImage(
      item: _item(_writePhoto('d.jpg', w: 300, h: 200)),
      outputPath: '${dir.path}/d_out.png',
      options: const ImageConversionOptions(targetFormat: ConversionFormat.png),
    );
    expect(item.status, ImageProcessingStatus.success, reason: item.errorMessage);
    expect(img.decodePng(File(item.resultPath!).readAsBytesSync()), isNotNull);
  });

  test('KTP combine end to end', () async {
    final Uint8List out = await KtpCombineService.combineToJpg(
        _writePhoto('e.jpg', w: 856, h: 540), _writePhoto('f.jpg', w: 856, h: 540));
    expect(img.decodeJpg(out)!.width, KtpCombineService.pageWidth);
  });
}
