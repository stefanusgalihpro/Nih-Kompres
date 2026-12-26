import '../../core/l10n/app_lang.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_colors.dart';
import '../../core/theme/text_styles.dart';
import 'custom_app_bar.dart';

/// Catatan per versi. Versi terbaru di atas. Tambah entri tiap rilis.
const List<({String version, String title, List<String> items})> kChangelog = [
  (
    version: '1.4.5',
    title: 'Kertas bergambar terambil utuh',
    items: [
      'Scan Dokumen: kertas yang berisi beberapa gambar, seperti lembar hasil USG, kini terambil sampai bawah dan tidak lagi berhenti di pinggir salah satu gambar.',
      'Scan Dokumen: halaman yang memenuhi foto kini lebih jarang terpotong di tabel atau gambarnya.',
    ],
  ),
  (
    version: '1.4.4',
    title: 'Warna scan lebih alami',
    items: [
      'Filter Ajaib: warna gambar dan bidang gelap kini tetap seperti aslinya. Kertasnya saja yang diputihkan, sehingga belang dan bintik jauh berkurang.',
      'Dokumen B&W: meja atau latar yang gelap tidak lagi berubah menjadi putih berbintik.',
      'Scan Dokumen: kartu, label, dan kemasan yang bentuknya tidak persegi kini lebih sering dikenali tepinya.',
    ],
  ),
  (
    version: '1.4.3',
    title: 'Scan lebih utuh',
    items: [
      'Scan Dokumen: kertas yang sebagian terkena bayangan kini terambil utuh, tidak lagi terpotong di batas bayangan.',
      'Scan Dokumen: kertas dan kemasan berwarna, juga yang diletakkan di atas alas yang ramai, kini lebih mudah dikenali tepinya.',
      'Scan Dokumen: bila tepi kertas tidak terbaca dengan jelas, foto dipakai utuh supaya tidak ada tulisan yang hilang. Tepinya tetap bisa Anda atur sendiri.',
      'Kamera scan kini menunggu sampai seluruh kertas terlihat sebelum menjepret otomatis.',
      'Lihat PDF: halaman tidak lagi kadang gagal tampil saat dokumen dibuka.',
    ],
  ),
  (
    version: '1.4.2',
    title: 'Word ke PDF lebih rapi',
    items: [
      'Rumus bertingkat, akar yang tinggi, integral, dan pecahan di dalam pangkat kini diletakkan lebih tepat seperti di Word.',
      'Huruf bergaris luar, berbayang, timbul, dan berwarna isi khusus dari Word kini ikut tampil.',
      'Teks di samping simbol centang, bintang, dan kotak kini selebar aslinya di Word.',
      'Layar Word ke PDF kini mengingatkan Anda untuk memeriksa hasil sebelum digunakan.',
    ],
  ),
  (
    version: '1.4.1',
    title: 'Word ke PDF lebih lengkap',
    items: [
      'Word ke PDF kini membawa header dan footer: kop surat dengan logo dan garis, teks di atas atau bawah halaman, serta "Halaman 1 dari 3".',
      'Halaman pertama yang berbeda (misalnya sampul tanpa nomor halaman) dan logo yang diletakkan bebas di header ikut terbawa.',
      'Pemenggalan halaman mengikuti Word: judul tidak tertinggal sendirian di bawah halaman, dan tidak ada satu baris paragraf yang tertinggal sendirian.',
      'Paragraf panjang kini bersambung ke halaman berikutnya seperti di Word, tidak lagi pindah utuh dan menyisakan ruang kosong.',
      'Tanda tangan dan stempel yang diletakkan di depan atau di belakang teks muncul di tempatnya tanpa menggeser tulisan.',
      'Dokumen dengan beberapa bagian, misalnya satu halaman mendatar untuk tabel lebar di tengah laporan, kini memakai ukuran kertas dan header masing-masing bagian.',
      'Kotak teks (misalnya catatan berbingkai atau label berwarna) kini ikut tampil, dengan isi, warna, dan bingkainya.',
      'Teks yang mengalir di samping gambar atau kotak teks kini tersusun di sampingnya seperti di Word, tidak lagi dipindah ke bawah gambar.',
      'Catatan kaki kini tampil di bawah halaman tempat nomornya muncul, lengkap dengan garis pemisahnya.',
      'Perataan kiri-kanan kini merapatkan spasi seperti Word, jadi baris patah di kata yang sama.',
      'Judul berhuruf Calibri Light kini selebar aslinya di Word.',
      'Grafik (batang, garis, lingkaran, dan jenis umum lainnya), WordArt, bentuk, dan tanda air dari Word kini ikut tampil.',
      'Teks yang mengikuti lekuk gambar dan teks berkolom seperti koran kini tersusun seperti di Word.',
      'Catatan kaki yang panjang bersambung ke halaman berikutnya, dan catatan akhir (endnote) kini ikut tampil.',
      'Garis, warna, dan tinggi baris tabel kini mengikuti gaya tabel di Word, termasuk tabel di dalam tabel.',
      'Dokumen berhuruf Cambria, Georgia, Verdana, Tahoma, Garamond, dan font umum lainnya kini patah di baris yang sama seperti di Word.',
      'Kata yang sebagian tebal atau miring tidak lagi terpotong di tengah kata.',
      'Kapital kecil, latar warna teks, garis bawah ganda, dan teks tersembunyi kini mengikuti Word.',
      'Rumus matematika kini digambar seperti di Word: pecahan bertingkat, akar, pangkat, jumlah, integral, dan matriks.',
      'SmartArt (bagan organisasi, alur, siklus, dan lainnya) kini ikut tampil dengan warna dan tulisannya.',
      'Bentuk, tinggi, dan tebal huruf pengganti kini didekatkan ke font asli dokumen, misalnya Georgia, Verdana, dan Garamond.',
      'Butir dan nomor daftar kini mengikuti Word: nomor bertingkat, butir bergambar, simbol centang dan panah, serta jorokan tiap tingkat.',
      'Bentuk Word (panah, bintang, balon teks, pita, bagan alur, dan lainnya) kini digambar sesuai bentuknya, lengkap dengan gradien, pola, dan bayangan.',
      'Gambar yang dipotong mengikuti bentuk, dibalik, diberi bingkai, atau diubah warnanya di Word kini tampil sama. Gambar vektor EMF dan WMF juga ikut tampil.',
      'Tabel dengan teks tegak, garis diagonal, jarak antarsel, dan tabel yang dikelilingi teks kini tersusun seperti di Word.',
      'Tabel yang bersambung ke halaman berikutnya kini ditutup garis di ujung halaman.',
      'Bingkai halaman, nomor baris, huruf besar di awal paragraf, dan warna latar halaman kini ikut tampil.',
      'Logo ORCA STUDIO di layar pembuka dan Pengaturan diperbarui.',
    ],
  ),
  (
    version: '1.4.0',
    title: 'Word ke PDF',
    items: [
      'Alat baru: Word ke PDF. Dokumen .docx diubah menjadi PDF langsung di HP, tanpa internet.',
      'Hasilnya mengikuti Word: baris dan halaman terpotong di tempat yang sama, karena aplikasi membawa huruf yang lebarnya sama dengan Calibri, Cambria, Arial, Times New Roman, dan Courier New.',
      'Untuk dokumen dengan kotak teks, WordArt, atau grafik, tersedia tombol Buka di Word/WPS.',
      'Dokumen Word bisa dibagikan dari aplikasi lain (WhatsApp, File Manager) langsung ke Nih Kompress.',
    ],
  ),
  (
    version: '1.3.2',
    title: 'Hasil scan lebih rapi',
    items: [
      'Hasil scan tidak lagi miring: dokumen mendatar yang difoto dengan HP tegak diputar otomatis sesuai arah tulisannya.',
      'Foto ke PDF: ukuran kertas dan orientasi halaman kini dipilih lewat ikon (Otomatis, Tegak, Mendatar).',
      'Kartu pilih berkas kini bertanda "Unggah".',
      'Kartu Potong & Putar kini sejajar di atas seperti layar lain.',
      'Nama alat diseragamkan: "PDF ke Gambar" menjadi "PDF ke Foto", sepasang dengan "Foto ke PDF".',
      'Bahasa di layar alat dibuat lebih profesional, misalnya "Keperluan" dan "Tingkat kompresi".',
    ],
  ),
  (
    version: '1.3.1',
    title: 'Lebih mudah dipakai',
    items: [
      'Cari alat langsung dari Beranda, misalnya ketik "pdf kecil" atau "pas foto".',
      'Beranda lebih ringkas: pintasan dan empat kategori alat (Berkas & Identitas, Scan & Teks, Foto, PDF), dan alat di tiap kategori tampil sebagai kisi kartu.',
      'Lihat PDF langsung di aplikasi, bisa dicubit untuk memperbesar.',
      'Lanjutkan dengan: hasil bisa langsung dikompres, ditandatangani, atau dikunci.',
      'Semua layar punya tombol kembali.',
      'Teks tidak lagi terpotong di HP kecil atau saat huruf diperbesar.',
      'Nama alat lebih mudah dipahami, misalnya Hapus Info Foto dan Kunci PDF.',
      'Pengaturan dibagi per kategori; tiap kategori dibuka di halamannya sendiri.',
      'Pilihan bahasa: Bahasa Indonesia atau English, sampai ke semua layar alat.',
      'Lihat PDF lebih ringan: halaman digambar saat akan dibaca, PDF tebal langsung terbuka.',
      'Deskripsi alat ditulis ulang agar lebih ringkas dan konsisten.',
      'Versi aplikasi di Pengaturan kini tampil dengan benar.',
      'Kredit: vibe coding by stefanusgalihpro.',
    ],
  ),
  (
    version: '1.3.0',
    title: 'Big update: scanner baru & alat dokumen',
    items: [
      'Scan pakai kamera langsung: tepi kertas kelihatan, jepret otomatis, bisa banyak halaman.',
      'Filter Ajaib: bayangan hilang, kertas jadi putih bersih.',
      'Hasil scan bisa dicari & teksnya disalin (OCR, dibaca di HP).',
      'Salin Teks: ambil tulisan dari foto atau PDF.',
      'Hapus Tanda Scan: buang tulisan "Scanned with CamScanner".',
      'Tandai KTP: tulisan pengaman supaya KTP tidak disalahgunakan.',
      'Latar Pas Foto: ganti jadi merah, biru, atau putih.',
      'Tanda Tangan PDF: gambar atau foto, bisa di semua halaman + tanggal.',
      'Password PDF: kunci, atau buka PDF yang kamu tahu password-nya.',
      'Atur Halaman PDF: putar, hapus, urutkan, beri nomor halaman.',
      'Kualitas Hasil di Pengaturan: mode Tinggi untuk HP yang kuat.',
    ],
  ),
  (
    version: '1.2.1',
    title: 'Perbaikan & shortcut',
    items: [
      'Filter B&W di Scan Dokumen sekarang beneran hitam-putih.',
      'Potong & Putar lebih stabil.',
      'Shortcut Beranda bisa diatur sendiri (sampai 4).',
      'Traktir Cimol Kentang di Pengaturan.',
    ],
  ),
  (
    version: '1.2.0',
    title: 'Siapin berkas lebih cepat',
    items: [
      'Berkas Portal: CPNS/PPPK, Prakerja, lamaran kerja.',
      'KTP Depan-Belakang jadi satu halaman.',
      'PDF ke Gambar.',
      'Tampilan Kompres Foto & PDF lebih ringkas.',
    ],
  ),
  (
    version: '1.1.0',
    title: 'Rilis publik pertama',
    items: [
      'Kompres & konversi foto dan PDF dengan target ukuran.',
      'Pas foto, Hapus EXIF, Scan Dokumen, Foto ke PDF, Gabung & Pisah PDF.',
      'Pembaruan dari dalam aplikasi.',
    ],
  ),
];

const _kSeenKey = 'whats_new_seen_version';

abstract final class WhatsNew {
  /// Tampilkan sekali setelah update. Instal baru (baru lihat perkenalan)
  /// tidak perlu melihatnya.
  static Future<void> maybeShow(BuildContext context, {required bool freshInstall}) async {
    final prefs = await SharedPreferences.getInstance();
    final current = (await PackageInfo.fromPlatform()).version;
    final seen = prefs.getString(_kSeenKey);
    await prefs.setString(_kSeenKey, current);
    if (freshInstall || seen == current || !context.mounted) return;
    final entry = kChangelog.where((e) => e.version == current).firstOrNull;
    if (entry == null) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.tr('Yang baru di v${entry.version}', "What's new in v${entry.version}")),
        content: SingleChildScrollView(child: _Items(entry.items)),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ChangelogScreen()));
            },
            child: Text(context.tr('Semua versi', 'All versions')),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(context.tr('Oke', 'OK'))),
        ],
      ),
    );
  }
}

class _Items extends StatelessWidget {
  final List<String> items;
  const _Items(this.items);

  @override
  Widget build(BuildContext context) {
    final text = AppColors.textPrimary(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final i in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('•  ', style: AppTextStyles.body.copyWith(color: text)),
                Expanded(child: Text(i, style: AppTextStyles.body.copyWith(color: text, height: 1.4))),
              ],
            ),
          ),
      ],
    );
  }
}

/// Riwayat semua versi.
class ChangelogScreen extends StatelessWidget {
  const ChangelogScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = AppColors.textPrimary(context);
    final sub = AppColors.textSub(context);
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: const CustomAppBar(title: 'Riwayat Versi'),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          for (final e in kChangelog) ...[
            Text('v${e.version}', style: AppTextStyles.headline.copyWith(fontSize: 18, color: text)),
            Text(e.title, style: AppTextStyles.bodySmall.copyWith(color: sub)),
            const SizedBox(height: 10),
            _Items(e.items),
            const SizedBox(height: 20),
          ],
        ],
      ),
    );
  }
}
