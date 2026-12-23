# Kode pihak ketiga

## third_party/pdf

Salinan paket [pdf](https://pub.dev/packages/pdf) 3.13.1 (Apache License 2.0,
lihat `third_party/pdf/LICENSE`) dengan beberapa
perubahan di `lib/src/`, semuanya ditandai komentar "Nih Kompress":

- `RichText.justifyCompression`: bila aktif, teks rata kiri-kanan boleh
  merapatkan spasi hingga 1/4 lebarnya (paling banyak 0,4 lebar kata
  terakhir) agar satu kata lagi muat di baris, seperti Microsoft Word.
  Nilai ini diukur dari keluaran Word. Baris yang dirapatkan tetap dirapatkan
  walau menjadi baris terakhir paragraf. Lebar baris dihitung dari lebar
  langkah huruf, bukan lebar tintanya.
- `widgets/text.dart`: kata yang gayanya berganti di tengah tidak patah dan
  tidak diberi celah di pergantian itu.
- `widgets/annotations.dart`: `PaintObserver`, pemberitahuan saat sebuah
  potongan teks digambar.
- `widgets/font.dart`, `pdf/obj/font.dart`, `pdf/obj/ttffont.dart`, dan
  `pdf/graphics.dart`: `Font.ttf` menerima rapatan pasangan huruf (kerning),
  lebar huruf pengganti, dan skala mendatar.
- `widgets/text.dart` dan `widgets/text_style.dart`: garis bawah titik-titik,
  putus-putus, bergelombang, dan tebal; serta `TextLayer`, lapisan huruf untuk
  garis luar, bayangan, dan timbul.

Dipakai oleh konversi Word ke PDF agar baris patah di tempat yang sama
dengan Word.
