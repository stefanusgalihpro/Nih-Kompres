/// Konfigurasi tata letak halaman untuk fitur Foto ke PDF
enum PdfPageSizeOption {
  a4('A4 Standar (210 x 297 mm)'),
  fitImage('Sesuai Ukuran Gambar Asli');

  final String label;
  const PdfPageSizeOption(this.label);
}

enum PdfOrientationOption {
  portrait('Tegak (Portrait)'),
  landscape('Mendatar (Landscape)'),
  auto('Otomatis (Ikuti Rasio Foto)');

  final String label;
  const PdfOrientationOption(this.label);
}

class ImageToPdfConfig {
  final PdfPageSizeOption pageSize;
  final PdfOrientationOption orientation;
  final double margin; // Margin dalam poin (contoh: 20pt)

  const ImageToPdfConfig({
    this.pageSize = PdfPageSizeOption.a4,
    this.orientation = PdfOrientationOption.auto,
    this.margin = 16.0,
  });
}

/// Hasil inspeksi berkas PDF sebelum diproses
class PdfInspectionResult {
  final String filePath;
  final int fileSizeBytes;
  final int pageCount;
  final int embeddedImageCount;
  final bool hasSearchableText;
  final bool isEncrypted;

  const PdfInspectionResult({
    required this.filePath,
    required this.fileSizeBytes,
    required this.pageCount,
    required this.embeddedImageCount,
    required this.hasSearchableText,
    required this.isEncrypted,
  });

  Map<String, dynamic> toMap() => {
        'filePath': filePath,
        'fileSizeBytes': fileSizeBytes,
        'pageCount': pageCount,
        'embeddedImageCount': embeddedImageCount,
        'hasSearchableText': hasSearchableText,
        'isEncrypted': isEncrypted,
      };

  factory PdfInspectionResult.fromMap(Map<String, dynamic> map) {
    return PdfInspectionResult(
      filePath: map['filePath'] as String? ?? '',
      fileSizeBytes: map['fileSizeBytes'] as int? ?? 0,
      pageCount: map['pageCount'] as int? ?? 0,
      embeddedImageCount: map['embeddedImageCount'] as int? ?? 0,
      hasSearchableText: map['hasSearchableText'] as bool? ?? false,
      isEncrypted: map['isEncrypted'] as bool? ?? false,
    );
  }
}

/// Hasil eksekusi kompresi PDF
class PdfCompressionResult {
  final String originalPath;
  final String outputPath;
  final int originalBytes;
  final int resultBytes;
  final double reductionPercentage;
  final int pageCount;
  final bool hasSearchableText;
  final bool alreadyOptimal;
  final String message;
  /// null bila tidak memakai batas ukuran.
  final bool? targetMet;

  const PdfCompressionResult({
    required this.originalPath,
    required this.outputPath,
    required this.originalBytes,
    required this.resultBytes,
    required this.reductionPercentage,
    required this.pageCount,
    required this.hasSearchableText,
    required this.alreadyOptimal,
    required this.message,
    this.targetMet,
  });

  Map<String, dynamic> toMap() => {
        'originalPath': originalPath,
        'outputPath': outputPath,
        'originalBytes': originalBytes,
        'resultBytes': resultBytes,
        'reductionPercentage': reductionPercentage,
        'pageCount': pageCount,
        'hasSearchableText': hasSearchableText,
        'alreadyOptimal': alreadyOptimal,
        'message': message,
      };

  factory PdfCompressionResult.fromMap(Map<String, dynamic> map) {
    return PdfCompressionResult(
      originalPath: map['originalPath'] as String? ?? '',
      outputPath: map['outputPath'] as String? ?? '',
      originalBytes: map['originalBytes'] as int? ?? 0,
      resultBytes: map['resultBytes'] as int? ?? 0,
      reductionPercentage: (map['reductionPercentage'] as num?)?.toDouble() ?? 0.0,
      pageCount: map['pageCount'] as int? ?? 0,
      hasSearchableText: map['hasSearchableText'] as bool? ?? false,
      alreadyOptimal: map['alreadyOptimal'] as bool? ?? false,
      message: map['message'] as String? ?? '',
      targetMet: map['targetMet'] as bool?,
    );
  }
}
