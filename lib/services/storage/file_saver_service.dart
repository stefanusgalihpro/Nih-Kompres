import 'dart:io';
import 'package:path_provider/path_provider.dart';
import '../../data/models/processed_file_item.dart';
import '../../data/repositories/history_repository.dart';

class FileSaverService {
  final HistoryRepository _historyRepository;

  FileSaverService({HistoryRepository? historyRepository})
      : _historyRepository = historyRepository ?? HistoryRepository();

  /// Menyimpan berkas hasil pemrosesan ke folder output yang aman dan ramah pengguna
  /// Memiliki multi-stage fallback:
  /// 1. Coba folder publik (Pictures/NihKompress atau Download/NihKompress)
  /// 2. Jika gagal karena batasan Scoped Storage OS (OS Error: Permission denied),
  ///    otomatis simpan ke External Storage App / Documents Directory.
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
    File savedFile;
    try {
      savedFile = await sourceFile.copy(finalPath);
    } catch (_) {
      // Fallback mutlak: Gunakan App Documents Directory jika public directory ditolak
      final fallbackDir = await _getSafeAppDirectory();
      final safeFallbackPath = '${fallbackDir.path}${Platform.pathSeparator}$targetFileName';
      savedFile = await sourceFile.copy(safeFallbackPath);
    }

    final resultBytes = savedFile.lengthSync();

    final historyItem = ProcessedFileItem(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      originalName: originalFileName,
      outputPath: savedFile.path,
      fileType: fileType,
      originalBytes: originalBytes,
      resultBytes: resultBytes,
      processedAt: DateTime.now(),
    );

    // Simpan otomatis ke riwayat
    await _historyRepository.addItem(historyItem);
    return historyItem;
  }

  /// Menentukan direktori output ramah pengguna
  Future<Directory> _resolveOutputDirectory(ProcessedFileType fileType) async {
    try {
      if (Platform.isAndroid) {
        Directory candidateDir;
        if (fileType == ProcessedFileType.compressedImage ||
            fileType == ProcessedFileType.convertedImage ||
            fileType == ProcessedFileType.croppedImage ||
            fileType == ProcessedFileType.exifCleanedImage ||
            fileType == ProcessedFileType.pdfToImage ||
            fileType == ProcessedFileType.cleanedImage ||
            fileType == ProcessedFileType.markedImage ||
            fileType == ProcessedFileType.passPhoto) {
          candidateDir = Directory('/storage/emulated/0/Pictures/NihKompress');
        } else {
          candidateDir = Directory('/storage/emulated/0/Download/NihKompress');
        }

        // Cek izin tulis langsung
        if (!candidateDir.existsSync()) {
          candidateDir.createSync(recursive: true);
        }
        // Uji coba tulis berkas test dummy untuk memverifikasi write-permission
        final testFile = File('${candidateDir.path}${Platform.pathSeparator}.test_perm');
        testFile.writeAsStringSync('ok');
        testFile.deleteSync();
        return candidateDir;
      }
    } catch (_) {
      // Jika public dir dibatasi Android Scoped Storage, gunakan App Documents
    }

    return await _getSafeAppDirectory();
  }

  /// Folder penyimpanan aplikasi internal/eksternal yang 100% aman tanpa izin root
  Future<Directory> _getSafeAppDirectory() async {
    Directory? baseDir;
    try {
      if (Platform.isAndroid) {
        baseDir = await getExternalStorageDirectory();
      }
    } catch (_) {}

    baseDir ??= await getApplicationDocumentsDirectory();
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
      ProcessedFileType.ktpCombined => '_ktp',
      ProcessedFileType.pdfToImage => '_halaman',
      ProcessedFileType.cleanedPdf || ProcessedFileType.cleanedImage => '_bersih',
      ProcessedFileType.markedImage || ProcessedFileType.markedPdf => '_ditandai',
      ProcessedFileType.lockedPdf => '_terkunci',
      ProcessedFileType.unlockedPdf => '_terbuka',
      ProcessedFileType.signedPdf => '_ttd',
      ProcessedFileType.organizedPdf => '_diatur',
      ProcessedFileType.ocrPdf => '_teks',
      ProcessedFileType.passPhoto => '_pasfoto',
      ProcessedFileType.wordToPdf => '_word',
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

  /// Mengambil semua direktori output tempat berkas disimpan
  Future<List<Directory>> getAllOutputDirectories() async {
    final dirs = <Directory>[];
    if (Platform.isAndroid) {
      final picDir = Directory('/storage/emulated/0/Pictures/NihKompress');
      if (picDir.existsSync()) dirs.add(picDir);
      final dlDir = Directory('/storage/emulated/0/Download/NihKompress');
      if (dlDir.existsSync()) dirs.add(dlDir);
    }
    final safeDir = await _getSafeAppDirectory();
    if (safeDir.existsSync() && !dirs.any((d) => d.path == safeDir.path)) {
      dirs.add(safeDir);
    }
    return dirs;
  }

  /// Menghitung total ukuran semua berkas hasil output di folder NihKompress
  Future<int> getTotalOutputFilesSize() async {
    int total = 0;
    try {
      final dirs = await getAllOutputDirectories();
      for (final dir in dirs) {
        if (dir.existsSync()) {
          final entities = dir.listSync(recursive: true, followLinks: false);
          for (final e in entities) {
            if (e is File) {
              total += e.lengthSync();
            }
          }
        }
      }
    } catch (_) {}
    return total;
  }

  /// Mengosongkan semua berkas di seluruh folder output NihKompress
  Future<int> clearAllOutputFiles() async {
    int deletedCount = 0;
    try {
      final dirs = await getAllOutputDirectories();
      for (final dir in dirs) {
        if (dir.existsSync()) {
          final entities = dir.listSync(recursive: false);
          for (final e in entities) {
            try {
              e.deleteSync(recursive: true);
              deletedCount++;
            } catch (_) {}
          }
        }
      }
      // Bersihkan juga history database
      await _historyRepository.clearAll();
    } catch (_) {}
    return deletedCount;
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
