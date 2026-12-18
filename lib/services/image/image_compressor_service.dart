import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'image_models.dart';
import 'native_image_downscaler.dart';

class ImageCompressorService {
  final NativeImageDownscaler _downscaler;

  ImageCompressorService({NativeImageDownscaler? downscaler})
      : _downscaler = downscaler ?? const NativeImageDownscaler();

  /// Kompresi gambar individual di background isolate.
  ///
  /// [outputPathWithoutExtension] adalah jalur tujuan tanpa ekstensi: ekstensi
  /// final (.jpg atau .png) ditentukan dari isi gambar, supaya nama berkas
  /// selalu sesuai format sebenarnya.
  Future<ImageProcessingItem> compressSingleImage({
    required ImageProcessingItem item,
    required String outputPathWithoutExtension,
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
      // Foto beresolusi sangat tinggi diperkecil dulu oleh decoder native
      // Android, supaya decoder Dart tidak memakan ratusan MB RAM.
      final workingBytes = await _downscaler.downscaleIfHuge(originalBytes);
      final targetBytes = options.effectiveTargetBytes;
      final exactWidth = options.exactWidth;
      final exactHeight = options.exactHeight;

      final result = await Isolate.run(() {
        return compressBytes(
          inputBytes: workingBytes,
          originalSize: originalBytes.length,
          outputPathWithoutExtension: outputPathWithoutExtension,
          targetBytes: targetBytes,
          defaultQuality: options.defaultQuality,
          maxDimension: options.maxDimension,
          exactWidth: exactWidth,
          exactHeight: exactHeight,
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

  /// Logika kompresi murni (tanpa platform channel), dipakai di dalam isolate
  /// dan dapat diuji langsung.
  static CompressionWorkerResult compressBytes({
    required Uint8List inputBytes,
    required int originalSize,
    required String outputPathWithoutExtension,
    required int targetBytes,
    required int defaultQuality,
    int? maxDimension,
    int? exactWidth,
    int? exactHeight,
  }) {
    final decoded = img.decodeImage(inputBytes);
    if (decoded == null) {
      throw Exception('Format gambar tidak dikenali atau berkas rusak.');
    }

    // Normalisasi EXIF Orientation (menghindari foto portrait berubah posisi)
    var currentImage = img.bakeOrientation(decoded);

    final lockSize = exactWidth != null && exactHeight != null && exactWidth > 0 && exactHeight > 0;
    if (lockSize) {
      currentImage = cropToSize(currentImage, exactWidth, exactHeight);
    } else if (maxDimension != null && maxDimension > 0) {
      currentImage = _limitLongestSide(currentImage, maxDimension);
    }

    // Gambar dengan piksel transparan tetap PNG: JPEG tidak punya alpha,
    // sehingga latar transparan akan berubah menjadi hitam.
    final keepAlpha = _hasTransparentPixels(currentImage);
    final encoded = keepAlpha
        ? _compressAsPng(currentImage, targetBytes, lockSize: lockSize)
        : _compressAsJpeg(currentImage, targetBytes, defaultQuality, lockSize: lockSize);

    final outputPath = '$outputPathWithoutExtension.${keepAlpha ? 'png' : 'jpg'}';
    final outputFile = File(outputPath);
    outputFile.parent.createSync(recursive: true);
    outputFile.writeAsBytesSync(encoded.bytes);

    final resultSize = encoded.bytes.length;
    final reduction = (originalSize > 0 && resultSize < originalSize)
        ? ((originalSize - resultSize) / originalSize) * 100.0
        : 0.0;

    return CompressionWorkerResult(
      outputPath: outputPath,
      resultBytes: resultSize,
      reductionPercentage: double.parse(reduction.toStringAsFixed(1)),
      qualityNotice: encoded.missedTarget && targetBytes > 0
          ? 'Target ukuran (${(targetBytes / 1024).round()} KB) tidak dapat dicapai tanpa merusak kualitas visual; disimpan pada rasio terbaik.'
          : null,
    );
  }

  /// Potong bagian tengah sesuai rasio target, lalu ubah ke ukuran tepat.
  static img.Image cropToSize(img.Image image, int width, int height) {
    final targetRatio = width / height;
    var cropW = image.width;
    var cropH = (image.width / targetRatio).round();
    if (cropH > image.height) {
      cropH = image.height;
      cropW = (image.height * targetRatio).round();
    }
    final cropped = img.copyCrop(
      image,
      x: (image.width - cropW) ~/ 2,
      y: (image.height - cropH) ~/ 2,
      width: cropW,
      height: cropH,
    );
    return img.copyResize(cropped, width: width, height: height, interpolation: img.Interpolation.cubic);
  }

  static _Encoded _compressAsJpeg(img.Image image, int targetBytes, int defaultQuality, {bool lockSize = false}) {
    var current = image;
    var bytes = img.encodeJpg(current, quality: defaultQuality);
    if (targetBytes <= 0 || bytes.length <= targetBytes) {
      return _Encoded(bytes, missedTarget: false);
    }

    // Step A: Turunkan resolusi jika gambar masih sangat besar (> 1600px),
    // kecuali ukurannya dikunci (pas foto / ukuran kustom).
    if (!lockSize) {
      current = _limitLongestSide(current, targetBytes < 150 * 1024 ? 1280 : 1600);
    }

    // Step B: Penyesuaian kualitas secara adaptif
    for (final q in const [70, 55, 40, 30]) {
      bytes = img.encodeJpg(current, quality: q);
      if (bytes.length <= targetBytes) {
        return _Encoded(bytes, missedTarget: false);
      }
    }
    return _Encoded(bytes, missedTarget: true);
  }

  static _Encoded _compressAsPng(img.Image image, int targetBytes, {bool lockSize = false}) {
    var current = image;
    var bytes = img.encodePng(current, level: 9);
    if (targetBytes <= 0 || bytes.length <= targetBytes) {
      return _Encoded(bytes, missedTarget: false);
    }

    if (!lockSize) {
      current = _limitLongestSide(current, targetBytes < 150 * 1024 ? 1280 : 1600);
    }
    bytes = img.encodePng(current, level: 9);
    if (bytes.length <= targetBytes) {
      return _Encoded(bytes, missedTarget: false);
    }

    // Kuantisasi ke palet 256 warna (seperti TinyPNG). Hanya dipakai bila
    // hasilnya masih menyimpan transparansi dan memang lebih kecil.
    final quantized = img.quantize(current, numberOfColors: 256);
    final quantizedBytes = img.encodePng(quantized, level: 9);
    if (quantizedBytes.length < bytes.length && _hasTransparentPixels(quantized)) {
      bytes = quantizedBytes;
    }
    return _Encoded(bytes, missedTarget: bytes.length > targetBytes);
  }

  static img.Image _limitLongestSide(img.Image image, int maxSide) {
    final longest = max(image.width, image.height);
    if (longest <= maxSide) return image;
    final ratio = maxSide / longest;
    return img.copyResize(
      image,
      width: (image.width * ratio).round().clamp(1, 10000),
      height: (image.height * ratio).round().clamp(1, 10000),
      interpolation: img.Interpolation.cubic,
    );
  }

  static bool _hasTransparentPixels(img.Image image) {
    if (!image.hasAlpha) return false;
    final maxAlpha = image.maxChannelValue;
    for (final pixel in image) {
      if (pixel.a < maxAlpha) return true;
    }
    return false;
  }
}

class _Encoded {
  final Uint8List bytes;
  final bool missedTarget;
  const _Encoded(this.bytes, {required this.missedTarget});
}

class CompressionWorkerResult {
  final String outputPath;
  final int resultBytes;
  final double reductionPercentage;
  final String? qualityNotice;

  const CompressionWorkerResult({
    required this.outputPath,
    required this.resultBytes,
    required this.reductionPercentage,
    this.qualityNotice,
  });
}
