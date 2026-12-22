/// Seluruh teks aplikasi Nih Kompress dalam Bahasa Indonesia
abstract final class AppStrings {
  // Brand
  static const String appName = 'Nih Kompress';
  static const String appTagline = 'Tanpa iklan. Diproses di HP Anda.';
  static const String appTaglineEn = 'No ads. Every file stays on your phone.';

  // Studio & kredit pembuat. Ganti nilai di sini bila nama berubah.
  static const String studioName = 'ORCA STUDIO';
  static const String creatorName = 'stefanusgalihpro';
  static const String creatorCredit = 'vibe coding by $creatorName';

  // Masukan pengguna
  static const String feedbackUrl = 'https://github.com/stefanusgalihpro/Nih-Kompres/issues/new';
  static const String feedbackTitle = 'Kirim masukan';
  static const String feedbackDesc = 'Laporkan bug atau usul fitur di GitHub';

  // Navigation
  static const String navHome = 'Beranda';
  static const String navHistory = 'Riwayat';
  static const String navSettings = 'Pengaturan';

  // Home Screen
  static const String sectionQuickCompress = 'Utama';
  static const String sectionImageTools = 'Alat Gambar';
  static const String sectionPdfTools = 'Alat Dokumen PDF';

  // Quick Action Cards
  static const String compressImageTitle = 'Kompres Foto';
  static const String compressImageDesc = 'Perkecil ukuran file foto';
  static const String compressImageAction = 'Pilih Foto';

  static const String compressPdfTitle = 'Kompres PDF';
  static const String compressPdfDesc = 'Perkecil ukuran file PDF';
  static const String compressPdfAction = 'Pilih PDF';

  // Tools
  static const String convertImageTitle = 'Ubah Format Foto';
  static const String convertImageDesc = 'Konversi ke JPG, PNG, atau WebP';

  static const String cropRotateTitle = 'Potong & Putar';
  static const String cropRotateDesc = 'Atur bingkai dan arah foto';

  static const String exifCleanerTitle = 'Hapus Info Foto';
  static const String exifCleanerDesc = 'Hapus lokasi dan data kamera';

  static const String scanDocumentTitle = 'Scan Dokumen';
  static const String scanDocumentDesc = 'Ubah dokumen kertas menjadi PDF';

  static const String imageToPdfTitle = 'Foto ke PDF';
  static const String imageToPdfDesc = 'Gabungkan foto menjadi satu PDF';

  static const String mergePdfTitle = 'Gabung PDF';
  static const String mergePdfDesc = 'Satukan beberapa file PDF';

  static const String splitPdfTitle = 'Pisah PDF';
  static const String splitPdfDesc = 'Ambil halaman yang dipilih';

  // General Actions
  static const String selectFiles = 'Pilih Berkas';
  static const String cancel = 'Batal';
  static const String save = 'Simpan';
  static const String saveAll = 'Simpan Semua';
  static const String share = 'Bagikan';
  static const String delete = 'Hapus';
  static const String open = 'Buka';
  static const String processNow = 'Proses Sekarang';

  // Presets
  static const String presetSmall = 'Kecil (~100 KB)';
  static const String presetMedium = 'Sedang (~300 KB)';
  static const String presetLarge = 'Besar (~500 KB)';
  static const String presetCustom = 'Kustom';

  // Result Labels
  static const String originalSize = 'Asli';
  static const String resultSize = 'Hasil';
  static const String savedSpace = 'Hemat';
  static const String alreadyOptimal =
      'Dokumen sudah optimal. Kompresi lanjutan tidak dilakukan agar teks tetap tajam.';

  // History & Settings
  static const String historyEmptyTitle = 'Belum Ada Riwayat';
  static const String historyEmptyDesc =
      'Berkas yang selesai diproses akan muncul di sini.';
  static const String settingsTitle = 'Pengaturan';
  static const String settingsPrivacy = 'Diproses di HP';
  static const String settingsPrivacyDesc =
      'Semua proses berjalan offline di perangkat. Tidak ada berkas yang diunggah.';
}
