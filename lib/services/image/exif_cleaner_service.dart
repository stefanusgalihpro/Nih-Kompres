import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'image_models.dart';

class ExifCleanResult {
  final ImageProcessingItem item;
  final bool hadExifData;
  final List<String> removedTags;

  const ExifCleanResult({
    required this.item,
    required this.hadExifData,
    required this.removedTags,
  });
}

class ExifCleanerService {
  /// Menghapus seluruh metadata EXIF (GPS, model kamera, tanggal, dll.) di background Isolate
  Future<ExifCleanResult> cleanExif({
    required ImageProcessingItem item,
    required String outputPath,
  }) async {
    final inputFile = File(item.originalPath);
    if (!inputFile.existsSync()) {
      item.status = ImageProcessingStatus.failed;
      item.errorMessage = 'Berkas asli tidak ditemukan: ${item.originalPath}';
      return ExifCleanResult(item: item, hadExifData: false, removedTags: const []);
    }

    final originalBytes = await inputFile.readAsBytes();
    item.originalBytes = originalBytes.length;

    try {
      final res = await Isolate.run(() {
        return _isolateCleanExif(
          inputBytes: originalBytes,
          outputPath: outputPath,
          originalPath: item.originalPath,
        );
      });

      item.resultPath = res.outputPath;
      item.resultBytes = res.resultBytes;
      item.reductionPercentage = res.reductionPercentage;
      item.status = ImageProcessingStatus.success;

      return ExifCleanResult(
        item: item,
        hadExifData: res.hadExif,
        removedTags: res.removedTags,
      );
    } catch (e) {
      item.status = ImageProcessingStatus.failed;
      item.errorMessage = 'Gagal membersihkan EXIF: $e';
      return ExifCleanResult(item: item, hadExifData: false, removedTags: const []);
    }
  }

  static _ExifWorkerResult _isolateCleanExif({
    required Uint8List inputBytes,
    required String outputPath,
    required String originalPath,
  }) {
    final decoded = img.decodeImage(inputBytes);
    if (decoded == null) {
      throw Exception('Format gambar tidak dikenali.');
    }

    final removedTags = <String>[];
    final exif = decoded.exif;
    if (exif.gpsIfd.keys.isNotEmpty) removedTags.add('Lokasi GPS');
    if (exif.imageIfd.keys.isNotEmpty) removedTags.add('Info Perangkat & Kamera');
    if (exif.exifIfd.keys.isNotEmpty) removedTags.add('Waktu & Pengaturan Foto');

    // Bake orientation lalu buat gambar bersih tanpa metadata EXIF
    final oriented = img.bakeOrientation(decoded);
    oriented.exif.clear();

    final ext = originalPath.toLowerCase();
    late Uint8List cleanBytes;
    if (ext.endsWith('.png')) {
      cleanBytes = Uint8List.fromList(img.encodePng(oriented));
    } else {
      cleanBytes = Uint8List.fromList(img.encodeJpg(oriented, quality: 95));
    }

    final outFile = File(outputPath);
    outFile.parent.createSync(recursive: true);
    outFile.writeAsBytesSync(cleanBytes);

    final origSize = inputBytes.length;
    final resSize = cleanBytes.length;
    final reduction = (origSize > 0 && resSize < origSize)
        ? ((origSize - resSize) / origSize) * 100.0
        : 0.0;

    return _ExifWorkerResult(
      outputPath: outputPath,
      resultBytes: resSize,
      reductionPercentage: double.parse(reduction.toStringAsFixed(1)),
      hadExif: removedTags.isNotEmpty,
      removedTags: removedTags,
    );
  }
}

class _ExifWorkerResult {
  final String outputPath;
  final int resultBytes;
  final double reductionPercentage;
  final bool hadExif;
  final List<String> removedTags;

  const _ExifWorkerResult({
    required this.outputPath,
    required this.resultBytes,
    required this.reductionPercentage,
    required this.hadExif,
    required this.removedTags,
  });
}
