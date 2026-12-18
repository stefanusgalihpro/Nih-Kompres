import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image/image.dart' as img;
import '../../data/models/conversion_format.dart';
import 'image_models.dart';

class ImageConverterService {
  /// Konversi format gambar individual di background isolate
  Future<ImageProcessingItem> convertSingleImage({
    required ImageProcessingItem item,
    required String outputPath,
    required ImageConversionOptions options,
  }) async {
    final inputFile = File(item.originalPath);
    if (!inputFile.existsSync()) {
      item.status = ImageProcessingStatus.failed;
      item.errorMessage = 'Berkas asli tidak ditemukan: ${item.originalPath}';
      return item;
    }

    final originalBytes = await inputFile.readAsBytes();

    try {
      if (options.targetFormat == ConversionFormat.webp) {
        // Package `image` tidak punya encoder WebP, jadi WebP dikodekan oleh
        // encoder native Android (tetap menyimpan transparansi).
        final webpBytes = await _encodeWebpNative(originalBytes, options.quality);
        final outputFile = File(outputPath);
        await outputFile.parent.create(recursive: true);
        await outputFile.writeAsBytes(webpBytes);
        item.resultPath = outputPath;
        item.resultBytes = webpBytes.length;
        item.reductionPercentage = _reduction(originalBytes.length, webpBytes.length);
        item.status = ImageProcessingStatus.success;
        return item;
      }

      final result = await Isolate.run(() {
        return _isolateConvertWorker(
          inputBytes: originalBytes,
          outputPath: outputPath,
          targetFormat: options.targetFormat,
          quality: options.quality,
          whiteBackgroundForAlpha: options.whiteBackgroundForAlpha,
        );
      });

      item.resultPath = result.outputPath;
      item.resultBytes = result.resultBytes;
      item.reductionPercentage = result.reductionPercentage;
      item.status = ImageProcessingStatus.success;
      return item;
    } catch (e) {
      item.status = ImageProcessingStatus.failed;
      item.errorMessage = 'Gagal mengonversi gambar: $e';
      return item;
    }
  }

  /// Worker fungsi murni yang dieksekusi di dalam Isolate
  static _ConversionWorkerResult _isolateConvertWorker({
    required Uint8List inputBytes,
    required String outputPath,
    required ConversionFormat targetFormat,
    required int quality,
    required bool whiteBackgroundForAlpha,
  }) {
    // 1. Decode gambar
    final decoded = img.decodeImage(inputBytes);
    if (decoded == null) {
      throw Exception('Format gambar input tidak dikenali.');
    }

    // 2. Normalisasi EXIF Orientation
    var currentImage = img.bakeOrientation(decoded);

    // 3. Penanganan Transparansi (Alpha Channel) ketika mengonversi ke JPG
    if (targetFormat == ConversionFormat.jpg && currentImage.hasAlpha && whiteBackgroundForAlpha) {
      // Buat kanvas putih solid berdimensi sama dengan numChannels 4
      final whiteCanvas = img.Image(
        width: currentImage.width,
        height: currentImage.height,
        numChannels: 4,
      );
      whiteCanvas.clear(img.ColorRgba8(255, 255, 255, 255));

      // Composite gambar transparan di atas kanvas putih pekat (mencegah artefak hitam)
      currentImage = img.compositeImage(
        whiteCanvas,
        currentImage,
        blend: img.BlendMode.alpha,
      );
    }

    // 4. Encode ke format tujuan
    late Uint8List encodedBytes;
    switch (targetFormat) {
      case ConversionFormat.png:
        encodedBytes = Uint8List.fromList(img.encodePng(currentImage));
        break;
      case ConversionFormat.jpg:
        encodedBytes = Uint8List.fromList(
          img.encodeJpg(currentImage, quality: quality),
        );
        break;
      case ConversionFormat.webp:
        // Ditangani di luar isolate oleh _encodeWebpNative.
        throw StateError('WebP harus dikodekan lewat encoder native.');
    }

    // 5. Tulis hasil ke disk
    final outputFile = File(outputPath);
    outputFile.parent.createSync(recursive: true);
    outputFile.writeAsBytesSync(encodedBytes);

    final originalSize = inputBytes.length;
    final resultSize = encodedBytes.length;
    return _ConversionWorkerResult(
      outputPath: outputPath,
      resultBytes: resultSize,
      reductionPercentage: _reduction(originalSize, resultSize),
    );
  }

  static double _reduction(int originalSize, int resultSize) {
    if (originalSize <= 0 || resultSize >= originalSize) return 0.0;
    final reduction = (originalSize - resultSize) / originalSize * 100.0;
    return double.parse(reduction.toStringAsFixed(1));
  }

  static Future<Uint8List> _encodeWebpNative(Uint8List bytes, int quality) async {
    final info = img.findDecoderForData(bytes)?.startDecode(bytes);
    if (info == null) {
      throw Exception('Format gambar input tidak dikenali.');
    }
    try {
      // minWidth/minHeight = ukuran asli supaya gambar tidak diperkecil
      // (bawaan plugin memperkecil ke 1920x1080).
      return await FlutterImageCompress.compressWithList(
        bytes,
        minWidth: info.width,
        minHeight: info.height,
        quality: quality,
        format: CompressFormat.webp,
      );
    } on MissingPluginException {
      throw UnsupportedError('Konversi WebP butuh encoder native Android dan tidak tersedia di perangkat ini.');
    }
  }
}

class _ConversionWorkerResult {
  final String outputPath;
  final int resultBytes;
  final double reductionPercentage;

  const _ConversionWorkerResult({
    required this.outputPath,
    required this.resultBytes,
    required this.reductionPercentage,
  });
}
