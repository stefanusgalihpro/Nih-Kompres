# ProGuard Rules untuk Nih Kompress (Optimasi Ukuran & Proteksi Kode Rilis)

# Flutter
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Apache 2.0 PdfBox-Android
-keep class com.tom_roush.pdfbox.** { *; }
-dontwarn com.tom_roush.pdfbox.**
-dontwarn org.bouncycastle.**

# Jangan buang method channel MainActivity
-keep class com.nihkompress.app.MainActivity { *; }

# Optimasi umum
-dontobfuscate
-dontoptimize
