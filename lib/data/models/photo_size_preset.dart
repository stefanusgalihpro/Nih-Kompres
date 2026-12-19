/// Ukuran foto untuk kebutuhan dokumen resmi Indonesia (CPNS, sekolah, lamaran).
///
/// Ukuran cm dikonversi ke piksel pada 300 DPI, standar cetak pas foto.
enum PhotoSizePreset {
  original('Asli', 'Ukuran tidak diubah'),
  pasFoto2x3('Pas Foto 2×3', '236 × 354 px, maks. 200 KB', widthCm: 2, heightCm: 3, maxKb: 200),
  pasFoto3x4('Pas Foto 3×4', '354 × 472 px, maks. 200 KB', widthCm: 3, heightCm: 4, maxKb: 200),
  pasFoto4x6('Pas Foto 4×6', '472 × 709 px, maks. 200 KB', widthCm: 4, heightCm: 6, maxKb: 200),
  scanKtp('Scan KTP / KK', 'Tetap terbaca, maks. 500 KB', maxSidePx: 1600, maxKb: 500),
  custom('Kustom', 'Atur lebar × tinggi sendiri');

  final String label;
  final String description;
  final double? widthCm;
  final double? heightCm;
  final int? maxSidePx;
  final int? maxKb;

  const PhotoSizePreset(
    this.label,
    this.description, {
    this.widthCm,
    this.heightCm,
    this.maxSidePx,
    this.maxKb,
  });

  static const int dpi = 300;

  static int cmToPx(double cm) => (cm / 2.54 * dpi).round();

  /// Ukuran tepat (potong tengah) untuk pas foto, null untuk yang lain.
  ({int width, int height})? get exactSize =>
      widthCm == null || heightCm == null ? null : (width: cmToPx(widthCm!), height: cmToPx(heightCm!));
}

enum SizeUnit { px, cm }
