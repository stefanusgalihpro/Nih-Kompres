import 'photo_size_preset.dart';

/// Satu berkas yang biasa diminta portal pendaftaran.
class PortalItem {
  final String label;
  final String detail;
  final bool isPdf;

  /// Untuk foto: ukuran foto dan batas file.
  final PhotoSizePreset sizePreset;
  final int? maxKb;

  /// Untuk PDF: kunci batas ukuran di layar Kompres PDF.
  final String? pdfLimit;

  const PortalItem.photo(this.label, this.detail, {required this.sizePreset, required int this.maxKb})
      : isPdf = false,
        pdfLimit = null;

  const PortalItem.pdf(this.label, this.detail, {required String this.pdfLimit})
      : isPdf = true,
        sizePreset = PhotoSizePreset.original,
        maxKb = null;
}

class PortalGroup {
  final String name;
  final String note;
  final List<PortalItem> items;

  const PortalGroup(this.name, this.note, this.items);
}

/// Syarat umum yang sering dipakai. Batas bisa berubah tiap periode,
/// jadi layar selalu mengingatkan pengguna untuk mengecek pengumuman resmi.
const List<PortalGroup> portalGroups = [
  PortalGroup(
    'CPNS / PPPK (SSCASN)',
    'Mengikuti syarat seleksi beberapa tahun terakhir. Beberapa berkas juga punya batas minimal sekitar 100 KB.',
    [
      PortalItem.photo('Pas foto 4×6 latar merah', 'JPG, maks. 200 KB',
          sizePreset: PhotoSizePreset.pasFoto4x6, maxKb: 200),
      PortalItem.photo('Foto KTP / swafoto', 'JPG, maks. 200 KB',
          sizePreset: PhotoSizePreset.scanKtp, maxKb: 200),
      PortalItem.pdf('Ijazah & transkrip', 'PDF, maks. 800 KB', pdfLimit: 'max_800kb'),
      PortalItem.pdf('Dokumen lain', 'PDF, maks. 1 MB', pdfLimit: 'max_1mb'),
    ],
  ),
  PortalGroup(
    'Kartu Prakerja',
    'Foto KTP harus jelas terbaca.',
    [
      PortalItem.photo('Foto KTP', 'JPG, maks. 2 MB', sizePreset: PhotoSizePreset.scanKtp, maxKb: 1024),
    ],
  ),
  PortalGroup(
    'Lamaran kerja (umum)',
    'Batas yang sering dipakai situs lowongan dan email HRD.',
    [
      PortalItem.photo('Pas foto 3×4', 'JPG, maks. 300 KB',
          sizePreset: PhotoSizePreset.pasFoto3x4, maxKb: 300),
      PortalItem.photo('Scan KTP', 'JPG, maks. 500 KB', sizePreset: PhotoSizePreset.scanKtp, maxKb: 500),
      PortalItem.pdf('CV & berkas lamaran', 'PDF, maks. 2 MB', pdfLimit: 'max_2mb'),
    ],
  ),
];
