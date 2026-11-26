# Nih Kompress - Script Build Release APK Android
Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "   NIH KOMPRESS - ANDROID RELEASE BUILD SCRIPT            " -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan

# 1. Cek ketersediaan Flutter
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    Write-Host "[!] Perintah 'flutter' tidak ditemukan di PATH." -ForegroundColor Yellow
    Write-Host "    Pastikan Flutter SDK terpasang di sistem dan terdaftar di PATH." -ForegroundColor Yellow
    Exit 1
}

Write-Host "`n[1/5] Membersihkan cache build lama (flutter clean)..." -ForegroundColor Green
flutter clean

Write-Host "`n[2/5] Mengunduh dependensi (flutter pub get)..." -ForegroundColor Green
flutter pub get

Write-Host "`n[3/5] Menjalankan analisis statis kode (flutter analyze)..." -ForegroundColor Green
flutter analyze

Write-Host "`n[4/5] Menjalankan pengujian otomatis (flutter test)..." -ForegroundColor Green
flutter test

Write-Host "`n[5/5] Mengompilasi Release APK Android (flutter build apk --release)..." -ForegroundColor Green
flutter build apk --release

if ($LASTEXITCODE -eq 0) {
    Write-Host "`n==========================================================" -ForegroundColor Cyan
    Write-Host "   BUILD BERHASIL! RELEASE APK SIAP DIDISTRIBUSIKAN        " -ForegroundColor Green
    Write-Host "==========================================================" -ForegroundColor Cyan
    Write-Host "Lokasi berkas APK:" -ForegroundColor Yellow
    Write-Host "build\app\outputs\flutter-apk\app-release.apk" -ForegroundColor White
} else {
    Write-Host "`n[X] Build APK gagal. Periksa log kesalahan di atas." -ForegroundColor Red
}
