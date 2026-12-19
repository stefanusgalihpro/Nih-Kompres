import 'dart:io';
import 'image_compressor_service.dart';
import 'image_converter_service.dart';
import 'image_models.dart';

typedef BatchProgressCallback = void Function(BatchProgress progress);

class ImageBatchProcessor {
  final ImageCompressorService _compressorService;
  final ImageConverterService _converterService;

  ImageBatchProcessor({
    ImageCompressorService? compressorService,
    ImageConverterService? converterService,
  })  : _compressorService = compressorService ?? ImageCompressorService(),
        _converterService = converterService ?? ImageConverterService();

  /// Menjalankan batch kompresi gambar secara sekuensial (hemat RAM)
  Future<List<ImageProcessingItem>> processCompressionBatch({
    required List<ImageProcessingItem> items,
    required String outputDirectory,
    required ImageCompressionOptions options,
    BatchProgressCallback? onProgress,
    CancellationToken? cancellationToken,
  }) async {
    final results = <ImageProcessingItem>[];
    final totalCount = items.length;

    for (int i = 0; i < totalCount; i++) {
      // 1. Cek apakah pengguna membatalkan proses
      if (cancellationToken != null && cancellationToken.isCancelled) {
        for (int remaining = i; remaining < totalCount; remaining++) {
          final skipped = items[remaining];
          skipped.status = ImageProcessingStatus.cancelled;
          skipped.errorMessage = 'Dibatalkan oleh pengguna.';
          results.add(skipped);
        }
        break;
      }

      final item = items[i];
      item.status = ImageProcessingStatus.processing;

      // 2. Beri tahu progres ke UI
      onProgress?.call(BatchProgress(
        currentIndex: i + 1,
        totalCount: totalCount,
        currentFileName: item.fileName,
        percentage: (i / totalCount),
      ));

      // 3. Bangun nama berkas keluaran yang non-destructive
      // Ekstensi (.jpg / .png) ditentukan oleh kompresor sesuai isi gambar.
      final outputBase = compressionOutputBase(
        outputDirectory: outputDirectory,
        originalPath: item.originalPath,
        presetName: options.preset.name,
      );

      // 4. Proses satu gambar (memori langsung dibebaskan setelah selesai)
      try {
        final processed = await _compressorService.compressSingleImage(
          item: item,
          outputPathWithoutExtension: outputBase,
          options: options,
        );
        results.add(processed);
      } catch (e) {
        // Error isolation: satu berkas gagal tidak menghentikan berkas lain
        item.status = ImageProcessingStatus.failed;
        item.errorMessage = e.toString();
        results.add(item);
      }
    }

    // Progres final 100%
    if (cancellationToken == null || !cancellationToken.isCancelled) {
      onProgress?.call(BatchProgress(
        currentIndex: totalCount,
        totalCount: totalCount,
        currentFileName: '',
        percentage: 1.0,
      ));
    }

    return results;
  }

  /// Menjalankan batch konversi format gambar secara sekuensial
  Future<List<ImageProcessingItem>> processConversionBatch({
    required List<ImageProcessingItem> items,
    required String outputDirectory,
    required ImageConversionOptions options,
    BatchProgressCallback? onProgress,
    CancellationToken? cancellationToken,
  }) async {
    final results = <ImageProcessingItem>[];
    final totalCount = items.length;

    for (int i = 0; i < totalCount; i++) {
      if (cancellationToken != null && cancellationToken.isCancelled) {
        for (int remaining = i; remaining < totalCount; remaining++) {
          final skipped = items[remaining];
          skipped.status = ImageProcessingStatus.cancelled;
          skipped.errorMessage = 'Dibatalkan oleh pengguna.';
          results.add(skipped);
        }
        break;
      }

      final item = items[i];
      item.status = ImageProcessingStatus.processing;

      onProgress?.call(BatchProgress(
        currentIndex: i + 1,
        totalCount: totalCount,
        currentFileName: item.fileName,
        percentage: (i / totalCount),
      ));

      final baseName = _getBaseNameWithoutExtension(item.originalPath);
      final newExt = '.${options.targetFormat.extension}';
      final targetFileName = '${baseName}_nihkompress$newExt';
      final outputPath = _joinPath(outputDirectory, targetFileName);

      try {
        final processed = await _converterService.convertSingleImage(
          item: item,
          outputPath: outputPath,
          options: options,
        );
        results.add(processed);
      } catch (e) {
        item.status = ImageProcessingStatus.failed;
        item.errorMessage = e.toString();
        results.add(item);
      }
    }

    if (cancellationToken == null || !cancellationToken.isCancelled) {
      onProgress?.call(BatchProgress(
        currentIndex: totalCount,
        totalCount: totalCount,
        currentFileName: '',
        percentage: 1.0,
      ));
    }

    return results;
  }

  /// Jalur keluaran kompresi tanpa ekstensi, contoh: `<dir>/foto_nihkompress_sedang`.
  static String compressionOutputBase({
    required String outputDirectory,
    required String originalPath,
    required String presetName,
  }) {
    final baseName = _getBaseNameWithoutExtension(originalPath);
    return _joinPath(outputDirectory, '${baseName}_nihkompress_${presetName.toLowerCase()}');
  }

  // Helper jalur berkas mandiri (Cross-platform)
  static String _joinPath(String dir, String fileName) {
    if (dir.endsWith('/') || dir.endsWith('\\')) {
      return '$dir$fileName';
    }
    return '$dir${Platform.pathSeparator}$fileName';
  }

  static String _getBaseNameWithoutExtension(String path) {
    final name = path.split(RegExp(r'[\\/]')).last;
    final idx = name.lastIndexOf('.');
    return idx != -1 ? name.substring(0, idx) : name;
  }
}
