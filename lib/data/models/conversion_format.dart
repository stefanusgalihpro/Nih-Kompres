enum ConversionFormat {
  jpg(extension: 'jpg', mimeType: 'image/jpeg', label: 'JPG'),
  png(extension: 'png', mimeType: 'image/png', label: 'PNG'),
  webp(extension: 'webp', mimeType: 'image/webp', label: 'WebP');

  final String extension;
  final String mimeType;
  final String label;

  const ConversionFormat({
    required this.extension,
    required this.mimeType,
    required this.label,
  });
}
