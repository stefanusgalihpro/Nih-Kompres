@echo off
echo ==========================================================
echo    NIH KOMPRESS - ANDROID RELEASE BUILD SCRIPT
echo ==========================================================

where flutter >nul 2>nul
if %ERRORLEVEL% neq 0 (
    echo [!] Perintah flutter tidak ditemukan di PATH sistem.
    echo     Silakan instal Flutter SDK dan tambahkan ke PATH.
    pause
    exit /b 1
)

echo [1/5] flutter clean...
call flutter clean

echo [2/5] flutter pub get...
call flutter pub get

echo [3/5] flutter analyze...
call flutter analyze

echo [4/5] flutter test...
call flutter test

echo [5/5] flutter build apk --release...
call flutter build apk --release

if %ERRORLEVEL% equ 0 (
    echo ==========================================================
    echo    BUILD BERHASIL!
    echo    Lokasi APK: build\app\outputs\flutter-apk\app-release.apk
    echo ==========================================================
) else (
    echo [X] Kompilasi gagal.
)
pause
