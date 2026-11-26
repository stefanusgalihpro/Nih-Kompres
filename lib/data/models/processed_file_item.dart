enum ProcessedFileType {
  compressedImage,
  convertedImage,
  compressedPdf,
  imageToPdf,
  mergedPdf,
}

class ProcessedFileItem {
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
    return ProcessedFileItem(
      id: map['id'] as String,
      originalName: map['originalName'] as String,
      outputPath: map['outputPath'] as String,
      fileType: ProcessedFileType.values[map['fileType'] as int],
      originalBytes: map['originalBytes'] as int,
      resultBytes: map['resultBytes'] as int,
      processedAt: DateTime.parse(map['processedAt'] as String),
    );
  }
}
