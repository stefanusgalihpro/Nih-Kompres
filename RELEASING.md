# Cara Merilis Nih Kompress

## 1. Kunci rilis (sekali seumur aplikasi)

Semua versi harus ditandatangani dengan kunci yang **sama**. Kalau kunci hilang
atau berganti, pengguna tidak bisa memperbarui aplikasi tanpa uninstall.

```powershell
New-Item -ItemType Directory -Force "$env:USERPROFILE\.android-keys"
& "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -genkeypair -v `
  -keystore "$env:USERPROFILE\.android-keys\nihkompress-release.jks" `
  -alias nihkompress -keyalg RSA -keysize 4096 -validity 10000
```

`keytool` akan menanyakan password dan identitas (nama, organisasi: ORCA STUDIO, dst.).

Lalu salin `android/key.properties.example` menjadi `android/key.properties` dan isi
path serta password-nya. File `key.properties` dan `.jks` **tidak boleh di-commit**
(sudah diabaikan `.gitignore`).

**Cadangkan** file `.jks` + password di dua tempat (misalnya password manager dan
flashdisk). Ini satu-satunya hal yang tidak bisa diperbaiki kalau hilang.

## 2. Setiap rilis

1. Naikkan versi di dua tempat:
   - `pubspec.yaml` → `version: 1.2.0+3` (angka setelah `+` selalu naik)
   - `lib/core/constants/app_strings.dart` → `settingsVersion = 'v1.2.0'`
2. Tulis catatan rilis di `docs/releases/v1.2.0.md`.
3. Build:
   ```powershell
   .\build_release.ps1
   ```
   Hasilnya di folder `release/` (APK per arsitektur + `SHA256SUMS.txt`).
4. Coba APK `arm64-v8a` di HP sungguhan.
5. Commit, merge ke `main`, lalu terbitkan:
   ```powershell
   gh release create v1.2.0 release/*.apk release/SHA256SUMS.txt `
     --title "Nih Kompress v1.2.0" --notes-file docs/releases/v1.2.0.md
   ```

Tag **harus** berformat `vX.Y.Z` dan lebih tinggi dari versi sebelumnya: aplikasi
membaca tag ini untuk memberi tahu pengguna bahwa ada versi baru. Rilis yang
ditandai *pre-release* tidak ditawarkan ke pengguna.
