import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:nih_kompress/services/image/exif_cleaner_service.dart';
import 'package:nih_kompress/services/image/image_header.dart';
import 'package:nih_kompress/services/image/image_models.dart';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('nihkompress_exif_'));
  tearDown(() => tmp.deleteSync(recursive: true));

  test('JPEG: GPS & kamera dibuang, orientation dipertahankan, piksel tidak di-encode ulang', () async {
    final photo = img.Image(width: 64, height: 32);
    photo.exif.imageIfd.orientation = 6;
    photo.exif.imageIfd['Model'] = img.IfdValueAscii('KameraTes');
    photo.exif.gpsIfd['GPSLatitudeRef'] = img.IfdValueAscii('S');
    final input = File('${tmp.path}/foto.jpg')..writeAsBytesSync(img.encodeJpg(photo));

    final result = await ExifCleanerService().cleanExif(
      item: ImageProcessingItem(id: '1', originalPath: input.path, fileName: 'foto.jpg', originalBytes: 0),
      outputPath: '${tmp.path}/bersih.jpg',
    );

    expect(result.item.status, ImageProcessingStatus.success);
    expect(result.removedTags, containsAll(['Lokasi GPS', 'Info Perangkat & Kamera']));
    final out = File('${tmp.path}/bersih.jpg').readAsBytesSync();
    final exif = img.decodeJpgExif(out)!;
    expect(exif.gpsIfd.keys, isEmpty);
    expect(exif.imageIfd.orientation, 6);
    expect(ImageHeader.orientedSize(out), (width: 32, height: 64));
  });
}
