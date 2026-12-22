enum ProcessedFileType {
  compressedImage,
  convertedImage,
  compressedPdf,
  imageToPdf,
  mergedPdf,
  croppedImage,
  exifCleanedImage,
  scannedPdf,
  splitPdf,
  ktpCombined,
  pdfToImage,
  cleanedPdf,
  cleanedImage,
  markedImage,
  markedPdf,
  lockedPdf,
  unlockedPdf,
  signedPdf,
  organizedPdf,
  ocrPdf,
  passPhoto,
  wordToPdf;

  bool get isPdf => switch (this) {
        compressedPdf || imageToPdf || mergedPdf || scannedPdf || splitPdf || cleanedPdf || markedPdf || lockedPdf || unlockedPdf || signedPdf || organizedPdf || ocrPdf || wordToPdf => true,
        _ => false,
      };
}

class ProcessedFileItem {
  /// PDF menurut jenis alat atau ekstensi (KTP bisa disimpan sebagai JPG atau PDF).
  bool get isPdf => fileType.isPdf || outputPath.toLowerCase().endsWith('.pdf');

  final String id;
  final String originalName;
  final String outputPath;
  final ProcessedFileType fileType;
  final int originalBytes;
  final int resultBytes;
  final DateTime processedAt;

  const ProcessedFileItem({
    required this.id,
    required this.originalName,
    required this.outputPath,
    required this.fileType,
    required this.originalBytes,
    required this.resultBytes,
    required this.processedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'originalName': originalName,
      'outputPath': outputPath,
      'fileType': fileType.index,
      'originalBytes': originalBytes,
      'resultBytes': resultBytes,
      'processedAt': processedAt.toIso8601String(),
    };
  }

  factory ProcessedFileItem.fromMap(Map<String, dynamic> map) {
    final typeIdx = (map['fileType'] as int).clamp(0, ProcessedFileType.values.length - 1);
    return ProcessedFileItem(
      id: map['id'] as String,
      originalName: map['originalName'] as String,
      outputPath: map['outputPath'] as String,
      fileType: ProcessedFileType.values[typeIdx],
      originalBytes: map['originalBytes'] as int,
      resultBytes: map['resultBytes'] as int,
      processedAt: DateTime.parse(map['processedAt'] as String),
    );
  }
}
