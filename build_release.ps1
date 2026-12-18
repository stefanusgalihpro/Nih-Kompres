# Nih Kompress - Build Release APK Android
# Hasil: folder release/ berisi APK per arsitektur + checksum SHA-256, siap dilampirkan ke GitHub Release.
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

function Invoke-Step($label, [scriptblock]$cmd) {
    Write-Host "`n$label" -ForegroundColor Green
    & $cmd
    if ($LASTEXITCODE -ne 0) { Write-Host "[X] Gagal: $label" -ForegroundColor Red; exit 1 }
}

if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    Write-Host "[!] 'flutter' tidak ditemukan di PATH." -ForegroundColor Yellow
    exit 1
}

if (-not (Test-Path 'android/key.properties')) {
    Write-Host "[!] android/key.properties tidak ada: APK akan memakai kunci DEBUG." -ForegroundColor Yellow
    Write-Host "    Untuk rilis publik, ikuti RELEASING.md dulu." -ForegroundColor Yellow
    $answer = Read-Host "Tetap lanjut? (y/N)"
    if ($answer -ne 'y') { exit 1 }
}

$version = (Select-String -Path pubspec.yaml -Pattern '^version:\s*([0-9.]+)').Matches[0].Groups[1].Value
Write-Host "Versi: $version" -ForegroundColor Cyan

Invoke-Step '[1/4] flutter pub get' { flutter pub get }
Invoke-Step '[2/4] flutter analyze' { flutter analyze --no-fatal-infos }
Invoke-Step '[3/4] flutter test' { flutter test }
Invoke-Step '[4/4] flutter build apk --release --split-per-abi' { flutter build apk --release --split-per-abi }

$out = Join-Path $PSScriptRoot 'release'
New-Item -ItemType Directory -Force $out | Out-Null
Get-ChildItem $out -Filter '*.apk' | Remove-Item -Force
$sums = @()
foreach ($abi in 'arm64-v8a', 'armeabi-v7a', 'x86_64') {
    $src = "build/app/outputs/flutter-apk/app-$abi-release.apk"
    if (Test-Path $src) {
        $name = "NihKompress-v$version-$abi.apk"
        Copy-Item $src (Join-Path $out $name) -Force
        $hash = (Get-FileHash (Join-Path $out $name) -Algorithm SHA256).Hash.ToLower()
        $sums += "$hash  $name"
    }
}
$sums | Set-Content (Join-Path $out 'SHA256SUMS.txt') -Encoding ascii

Write-Host "`nBUILD BERHASIL. Berkas siap di folder release/:" -ForegroundColor Green
Get-ChildItem $out | ForEach-Object { Write-Host ("  {0}  ({1:N1} MB)" -f $_.Name, ($_.Length / 1MB)) }
