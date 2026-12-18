<p align="center">
  <img src="assets/icon/app_logo.png" width="96" alt="Logo Nih Kompress">
</p>

<h1 align="center">Nih Kompress</h1>

<p align="center">
  Kompres dan konversi foto &amp; PDF langsung di HP Android.<br>
  Tanpa iklan. Tanpa akun. Berkas tidak pernah diunggah ke mana pun.
</p>

<p align="center">
  <a href="https://github.com/stefanusgalihpro/Nih-Kompres/releases/latest"><b>⬇ Unduh APK terbaru</b></a>
</p>

---

## Fitur

**Foto**
- **Kompres** dengan target ukuran: 100 KB, 300 KB, 500 KB, atau kustom. Bisa banyak foto sekaligus.
- **Ukuran dokumen**: pas foto 2×3, 3×4, 4×6 (300 DPI, maks. 200 KB), scan KTP/KK, atau ukuran kustom dalam px / cm.
- **Bandingkan sebelum & sesudah** dengan slider dan zoom, sebelum hasilnya dibagikan.
- **Konversi** antar JPG, PNG, dan WebP.
- **Crop & putar**.
- **Hapus EXIF**: buang lokasi GPS dan info kamera sebelum foto dibagikan, tanpa menurunkan kualitas.
- **Scan dokumen** dari kamera: tepi kertas dideteksi otomatis lalu diluruskan, plus filter hitam-putih / tajam.

**Dari aplikasi lain**
- Pilih foto atau PDF di Galeri, WhatsApp, atau File Manager → **Bagikan → Nih Kompress**.

**PDF**
- **Kompres PDF** tanpa mengubah halaman jadi gambar: teks tetap bisa dicari dan disalin.
- **Batas ukuran PDF**: di bawah 500 KB / 1 MB / 2 MB, pas untuk unggah berkas CPNS, beasiswa, atau lamaran.
- **Foto ke PDF**, **gabung PDF**, dan **pisah / ambil halaman** PDF.

## Privasi

Semua pemrosesan terjadi di perangkat. Satu-satunya koneksi internet adalah
pengecekan versi baru ke GitHub, sekali sehari, dan bisa dimatikan di
**Pengaturan → Pembaruan**. Tidak ada iklan, analitik, atau pelacak.

## Cara pasang

1. Buka halaman [Releases](https://github.com/stefanusgalihpro/Nih-Kompres/releases/latest).
2. Unduh `NihKompress-vX.Y.Z-arm64-v8a.apk` (cocok untuk hampir semua HP Android modern).
3. Buka berkasnya dan izinkan "Instal dari sumber ini" bila diminta.

Saat ada versi baru, aplikasi akan memberi tahu; kamu yang memutuskan mau
memperbarui atau tidak.

## Masukan

Aplikasi ini masih berkembang dan sangat butuh masukan pengguna.
Temukan bug atau punya ide fitur? [Buka issue](https://github.com/stefanusgalihpro/Nih-Kompres/issues/new),
atau lewat **Pengaturan → Kirim Masukan** di aplikasi.

Saat melaporkan bug, sertakan: merek & tipe HP, versi Android, fitur yang
dipakai, dan (bila bisa) contoh berkasnya.

## Untuk pengembang

Dibangun dengan Flutter (Dart) + Kotlin untuk pemrosesan PDF native
([PdfBox-Android](https://github.com/TomRoush/PdfBox-Android)).

```powershell
flutter pub get
flutter test
flutter run
```

Struktur singkat:

| Folder | Isi |
| --- | --- |
| `lib/presentation` | Layar dan widget |
| `lib/services` | Logika pemrosesan foto, PDF, penyimpanan, pembaruan |
| `lib/core` | Tema, warna, teks, utilitas |
| `android/app/src/main/kotlin` | Kompres, gabung, dan pisah PDF (native) |
| `test` | Unit test |

Panduan merilis versi baru ada di [RELEASING.md](RELEASING.md).

## Lisensi & pembuat

Ide dan konsep oleh **stefanusgalihpro** · **ORCA STUDIO**.
Dirilis di bawah [Lisensi MIT](LICENSE): bebas dipakai dan dimodifikasi,
dengan tetap mencantumkan pemberitahuan hak cipta aslinya.
