import 'dart:io';
import 'package:path_provider/path_provider.dart';
import '../../data/models/processed_file_item.dart';
import '../../data/repositories/history_repository.dart';

class FileSaverService {
  final HistoryRepository _historyRepository;

  FileSaverService({HistoryRepository? historyRepository})
      : _historyRepository = historyRepository ?? HistoryRepository();

  /// Menyimpan berkas hasil pemrosesan ke folder output yang aman dan ramah pengguna
  /// Format penamaan non-destructive menjamin berkas asli tidak pernah ditimpa.
  Future<ProcessedFileItem> saveProcessedFile({
    required String tempSourcePath,
    required String originalFileName,
    required ProcessedFileType fileType,
    required int originalBytes,
  }) async {
    final sourceFile = File(tempSourcePath);
    if (!sourceFile.existsSync()) {
      throw FileSystemException('Berkas sumber sementara tidak ditemukan', tempSourcePath);
    }

    final targetDirectory = await _resolveOutputDirectory(fileType);
    final targetFileName = _generateSafeFileName(
      originalFileName: originalFileName,
      fileType: fileType,
      targetDirectory: targetDirectory,
    );

    final finalPath = '${targetDirectory.path}${Platform.pathSeparator}$targetFileName';
    final savedFile = await sourceFile.copy(finalPath);
    final resultBytes = savedFile.lengthSync();

    final historyItem = ProcessedFileItem(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      originalName: originalFileName,
      outputPath: finalPath,
      fileType: fileType,
      originalBytes: originalBytes,
      resultBytes: resultBytes,
      processedAt: DateTime.now(),
    );

    // Simpan otomatis ke riwayat
    await _historyRepository.addItem(historyItem);
    return historyItem;
  }

  /// Menentukan direktori output ramah pengguna (Pictures/NihKompress atau Download/NihKompress)
  Future<Directory> _resolveOutputDirectory(ProcessedFileType fileType) async {
    Directory baseDir;
    try {
      if (Platform.isAndroid) {
        if (fileType == ProcessedFileType.compressedImage ||
            fileType == ProcessedFileType.convertedImage ||
            fileType == ProcessedFileType.croppedImage ||
            fileType == ProcessedFileType.exifCleanedImage) {
          // Folder Gambar Android: /storage/emulated/0/Pictures/NihKompress
          baseDir = Directory('/storage/emulated/0/Pictures/NihKompress');
          if (!baseDir.existsSync()) {
            baseDir.createSync(recursive: true);
          }
          return baseDir;
        } else {
          // Folder Dokumen Android: /storage/emulated/0/Download/NihKompress
          baseDir = Directory('/storage/emulated/0/Download/NihKompress');
          if (!baseDir.existsSync()) {
            baseDir.createSync(recursive: true);
          }
          return baseDir;
        }
      } else {
        baseDir = await getApplicationDocumentsDirectory();
      }
    } catch (_) {
      // Fallback jika Scoped Storage membatasi path langsung
      baseDir = await getApplicationDocumentsDirectory();
    }

    final outputDir = Directory('${baseDir.path}${Platform.pathSeparator}NihKompress');
    if (!outputDir.existsSync()) {
      outputDir.createSync(recursive: true);
    }
    return outputDir;
  }

  /// Membangun nama berkas unik agar tidak menimpa berkas yang sudah ada
  String _generateSafeFileName({
    required String originalFileName,
    required ProcessedFileType fileType,
    required Directory targetDirectory,
  }) {
    final dotIndex = originalFileName.lastIndexOf('.');
    final baseName = (dotIndex != -1) ? originalFileName.substring(0, dotIndex) : originalFileName;
    final ext = (dotIndex != -1) ? originalFileName.substring(dotIndex) : '';

    final tag = switch (fileType) {
      ProcessedFileType.compressedImage => '_kompres',
      ProcessedFileType.convertedImage => '_konversi',
      ProcessedFileType.compressedPdf => '_kompres',
      ProcessedFileType.imageToPdf => '_pdf',
      ProcessedFileType.mergedPdf => '_gabung',
      ProcessedFileType.croppedImage => '_crop',
      ProcessedFileType.exifCleanedImage => '_bersih',
      ProcessedFileType.scannedPdf => '_scan',
      ProcessedFileType.splitPdf => '_ekstrak',
    };

    var candidateName = '${baseName}_nihkompress$tag$ext';
    var candidatePath = '${targetDirectory.path}${Platform.pathSeparator}$candidateName';

    int counter = 1;
    while (File(candidatePath).existsSync()) {
      candidateName = '${baseName}_nihkompress$tag ($counter)$ext';
      candidatePath = '${targetDirectory.path}${Platform.pathSeparator}$candidateName';
      counter++;
    }

    return candidateName;
  }

  /// Menghitung total ukuran cache berkas sementara (Temporary Directory)
  Future<int> getTemporaryCacheSize() async {
    try {
      final tempDir = await getTemporaryDirectory();
      int totalBytes = 0;
      if (tempDir.existsSync()) {
        final entities = tempDir.listSync(recursive: true, followLinks: false);
        for (final entity in entities) {
          if (entity is File) {
            totalBytes += entity.lengthSync();
          }
        }
      }
      return totalBytes;
    } catch (_) {
      return 0;
    }
  }

  /// Membersihkan seluruh berkas sementara
  Future<void> clearTemporaryCache() async {
    try {
      final tempDir = await getTemporaryDirectory();
      if (tempDir.existsSync()) {
        final entities = tempDir.listSync(recursive: false);
        for (final entity in entities) {
          try {
            entity.deleteSync(recursive: true);
          } catch (_) {}
        }
      }
    } catch (_) {}
  }
}
