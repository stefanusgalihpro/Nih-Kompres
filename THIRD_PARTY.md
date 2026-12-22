# Kode pihak ketiga

## third_party/pdf

Salinan paket [pdf](https://pub.dev/packages/pdf) 3.13.1 (Apache License 2.0,
lihat `third_party/pdf/LICENSE`) dengan satu perubahan di
`lib/src/widgets/text.dart`, ditandai komentar "Nih Kompress":

- `RichText.justifyCompression`: bila aktif, teks rata kiri-kanan boleh
  merapatkan spasi hingga 1/4 lebarnya (paling banyak 0,4 lebar kata
  terakhir) agar satu kata lagi muat di baris, seperti Microsoft Word.
  Nilai ini diukur dari keluaran Word. Baris yang dirapatkan tetap dirapatkan
  walau menjadi baris terakhir paragraf.

Dipakai oleh konversi Word ke PDF agar baris patah di tempat yang sama
dengan Word.
