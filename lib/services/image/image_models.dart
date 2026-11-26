import '../../data/models/compression_preset.dart';
import '../../data/models/conversion_format.dart';

enum ImageProcessingStatus {
  pending,
  processing,
  success,
  failed,
  cancelled,
}

class CancellationToken {
  bool _isCancelled = false;
  bool get isCancelled => _isCancelled;

  void cancel() {
    _isCancelled = true;
  }
}

class ImageCompressionOptions {
  final CompressionPresetType preset;
  final int? customTargetBytes;
  final int defaultQuality;
  final int? maxDimension;

  const ImageCompressionOptions({
    this.preset = CompressionPresetType.medium,
    this.customTargetBytes,
    this.defaultQuality = 80,
    this.maxDimension,
  });

  int get effectiveTargetBytes {
    if (preset == CompressionPresetType.custom && customTargetBytes != null && customTargetBytes! > 0) {
      return customTargetBytes!;
    }
    return preset.targetBytes;
  }
}

class ImageConversionOptions {
  final ConversionFormat targetFormat;
  final int quality; // 1-100 (untuk JPG / WebP)
  final bool whiteBackgroundForAlpha; // Kompositing latar putih untuk PNG transparan -> JPG

  const ImageConversionOptions({
    required this.targetFormat,
    this.quality = 85,
    this.whiteBackgroundForAlpha = true,
  });
}

class ImageProcessingItem {
  final String id;
  final String originalPath;
  final String fileName;
  int originalBytes;
  String? resultPath;
  int? resultBytes;
  double? reductionPercentage;
  ImageProcessingStatus status;
  String? errorMessage;
  String? qualityNotice;

  ImageProcessingItem({
    required this.id,
    required this.originalPath,
    required this.fileName,
    required this.originalBytes,
    this.resultPath,
    this.resultBytes,
    this.reductionPercentage,
    this.status = ImageProcessingStatus.pending,
    this.errorMessage,
    this.qualityNotice,
  });
}

class BatchProgress {
  final int currentIndex;
  final int totalCount;
  final String currentFileName;
  final double percentage; // 0.0 - 1.0

  const BatchProgress({
    required this.currentIndex,
    required this.totalCount,
    required this.currentFileName,
    required this.percentage,
  });
}
