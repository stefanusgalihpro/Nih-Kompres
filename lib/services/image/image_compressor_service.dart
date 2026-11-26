import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'image_models.dart';

class ImageCompressorService {
  /// Kompresi gambar individual di background isolate
  Future<ImageProcessingItem> compressSingleImage({
    required ImageProcessingItem item,
    required String outputPath,
    required ImageCompressionOptions options,
  }) async {
    final inputFile = File(item.originalPath);
    if (!inputFile.existsSync()) {
      item.status = ImageProcessingStatus.failed;
      item.errorMessage = 'Berkas asli tidak ditemukan: ${item.originalPath}';
      return item;
    }

    final originalBytes = await inputFile.readAsBytes();
    item.originalBytes = originalBytes.length;

    try {
      final targetBytes = options.effectiveTargetBytes;

      // Jalankan pemrosesan berat di Isolate mandiri agar UI tetap responsif 60fps
      final result = await Isolate.run(() {
        return _isolateCompressWorker(
          inputBytes: originalBytes,
          outputPath: outputPath,
          targetBytes: targetBytes,
          defaultQuality: options.defaultQuality,
          maxDimension: options.maxDimension,
        );
      });

      item.resultPath = result.outputPath;
      item.resultBytes = result.resultBytes;
      item.reductionPercentage = result.reductionPercentage;
      item.qualityNotice = result.qualityNotice;
      item.status = ImageProcessingStatus.success;
      return item;
    } catch (e) {
      item.status = ImageProcessingStatus.failed;
      item.errorMessage = 'Gagal mengompres gambar: $e';
      return item;
    }
  }

  /// Worker fungsi murni yang dieksekusi di dalam Isolate
  static _CompressionWorkerResult _isolateCompressWorker({
    required Uint8List inputBytes,
    required String outputPath,
    required int targetBytes,
    required int defaultQuality,
    int? maxDimension,
  }) {
    // 1. Decode gambar
    final decoded = img.decodeImage(inputBytes);
    if (decoded == null) {
      throw Exception('Format gambar tidak dikenali atau berkas rusak.');
    }

    // 2. Normalisasi EXIF Orientation (menghindari foto portrait berubah posisi)
    var currentImage = img.bakeOrientation(decoded);

    // 3. Batasi dimensi maksimum jika diatur
    if (maxDimension != null && maxDimension > 0) {
      final maxSide = max(currentImage.width, currentImage.height);
      if (maxSide > maxDimension) {
        final ratio = maxDimension / maxSide;
        final targetW = (currentImage.width * ratio).round().clamp(1, 10000);
        final targetH = (currentImage.height * ratio).round().clamp(1, 10000);
        currentImage = img.copyResize(
          currentImage,
          width: targetW,
          height: targetH,
          interpolation: img.Interpolation.cubic,
        );
      }
    }

    Uint8List compressedBytes;
    String? qualityNotice;

    if (targetBytes <= 0) {
      // Tidak ada target spesifik, gunakan default quality
      compressedBytes = Uint8List.fromList(
        img.encodeJpg(currentImage, quality: defaultQuality),
      );
    } else {
      // Algoritma Adaptive Target Seeking
      int quality = defaultQuality;
      compressedBytes = Uint8List.fromList(
        img.encodeJpg(currentImage, quality: quality),
      );

      // Jika ukuran masih di atas target, lakukan iterasi terukur
      if (compressedBytes.length > targetBytes) {
        // Step A: Turunkan resolusi jika gambar masih sangat besar (> 1600px)
        final maxSide = max(currentImage.width, currentImage.height);
        if (maxSide > 1600) {
          final targetSide = (targetBytes < 150 * 1024) ? 1280 : 1600;
          final ratio = targetSide / maxSide;
          currentImage = img.copyResize(
            currentImage,
            width: (currentImage.width * ratio).round().clamp(1, 10000),
            height: (currentImage.height * ratio).round().clamp(1, 10000),
            interpolation: img.Interpolation.cubic,
          );
        }

        // Step B: Penyesuaian kualitas secara adaptif
        final qualityLevels = [70, 55, 40, 30];
        for (final q in qualityLevels) {
          final testBytes = Uint8List.fromList(
            img.encodeJpg(currentImage, quality: q),
          );
          compressedBytes = testBytes;
          quality = q;

          if (compressedBytes.length <= targetBytes) {
            break;
          }
        }

        // Step C: Jika pada batas minimum kualitas (30) masih di atas target
        if (compressedBytes.length > targetBytes) {
          qualityNotice =
              'Target ukuran (${(targetBytes / 1024).round()} KB) tidak dapat dicapai tanpa merusak kualitas visual; disimpan pada rasio terbaik.';
        }
      }
    }

    // 4. Tulis hasil ke disk
    final outputFile = File(outputPath);
    outputFile.parent.createSync(recursive: true);
    outputFile.writeAsBytesSync(compressedBytes);

    final originalSize = inputBytes.length;
    final resultSize = compressedBytes.length;
    final reduction = (originalSize > 0 && resultSize < originalSize)
        ? ((originalSize - resultSize) / originalSize) * 100.0
        : 0.0;

    return _CompressionWorkerResult(
      outputPath: outputPath,
      resultBytes: resultSize,
      reductionPercentage: double.parse(reduction.toStringAsFixed(1)),
      qualityNotice: qualityNotice,
    );
  }
}

class _CompressionWorkerResult {
  final String outputPath;
  final int resultBytes;
  final double reductionPercentage;
  final String? qualityNotice;

  const _CompressionWorkerResult({
    required this.outputPath,
    required this.resultBytes,
    required this.reductionPercentage,
    this.qualityNotice,
  });
}
