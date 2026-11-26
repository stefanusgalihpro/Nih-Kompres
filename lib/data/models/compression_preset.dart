enum CompressionPresetType {
  small(
    name: 'Kecil',
    targetBytes: 100 * 1024,
    description: 'Target ~100 KB (cocok untuk upload instan)',
  ),
  medium(
    name: 'Sedang',
    targetBytes: 300 * 1024,
    description: 'Target ~300 KB (keseimbangan kualitas & ukuran)',
  ),
  large(
    name: 'Besar',
    targetBytes: 500 * 1024,
    description: 'Target ~500 KB (kualitas tetap sangat jernih)',
  ),
  custom(
    name: 'Kustom',
    targetBytes: 0,
    description: 'Tentukan target ukuran sendiri',
  );

  final String name;
  final int targetBytes;
  final String description;

  const CompressionPresetType({
    required this.name,
    required this.targetBytes,
    required this.description,
  });
}
