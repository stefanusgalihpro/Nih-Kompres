import 'dart:math';

abstract final class FileSizeFormatter {
  /// Format byte size into readable Indonesian string (e.g. 1.25 MB, 340 KB)
  static String formatBytes(int bytes, {int decimals = 1}) {
    if (bytes <= 0) return '0 B';
    const suffixes = ['B', 'KB', 'MB', 'GB'];
    final i = (log(bytes) / log(1024)).floor();
    final clampedIndex = i.clamp(0, suffixes.length - 1);
    final size = bytes / pow(1024, clampedIndex);
    return '${size.toStringAsFixed(decimals)} ${suffixes[clampedIndex]}';
  }

  /// Hitung persentase penghematan ukuran (size reduction percentage)
  static double calculateReductionPercentage(int originalBytes, int resultBytes) {
    if (originalBytes <= 0 || resultBytes >= originalBytes) return 0.0;
    final reduction = (originalBytes - resultBytes) / originalBytes * 100;
    return double.parse(reduction.toStringAsFixed(1));
  }

  /// Label ringkasan hemat (contoh: "Hemat 45.2%")
  static String formatReduction(int originalBytes, int resultBytes) {
    final percentage = calculateReductionPercentage(originalBytes, resultBytes);
    if (percentage <= 0.0) return '0%';
    return '-${percentage.toStringAsFixed(0)}%';
  }
}
