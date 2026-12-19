import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

/// Info rilis baru yang lebih tinggi dari versi terpasang.
class AppUpdateInfo {
  final String version;
  final String releaseNotes;
  final String releaseUrl;
  final List<ReleaseAsset> assets;

  const AppUpdateInfo({
    required this.version,
    required this.releaseNotes,
    required this.releaseUrl,
    this.assets = const [],
  });

  /// APK yang cocok dengan ABI perangkat (urutan [abis] = prioritas).
  /// Null bila rilis tidak punya APK yang cocok.
  ReleaseAsset? apkFor(List<String> abis) {
    final apks = assets.where((a) => a.name.toLowerCase().endsWith('.apk')).toList();
    for (final abi in abis) {
      for (final a in apks) {
        if (a.name.contains('-$abi')) return a;
      }
    }
    // Rilis dengan satu APK universal.
    final universal = apks.where((a) => !RegExp(r'arm64|armeabi|x86').hasMatch(a.name)).toList();
    return universal.length == 1 ? universal.first : null;
  }

  ReleaseAsset? get checksums {
    for (final a in assets) {
      if (a.name.toUpperCase() == 'SHA256SUMS.TXT') return a;
    }
    return null;
  }
}

/// Berkas yang dilampirkan di GitHub Release.
class ReleaseAsset {
  final String name;
  final String url;
  final int size;

  const ReleaseAsset({required this.name, required this.url, required this.size});

  /// Hanya unduhan dari rilis repo ini sendiri yang diterima.
  bool get isTrusted =>
      url.startsWith('https://github.com/${UpdateService.repo}/releases/download/');
}

/// Mengecek rilis terbaru di GitHub Releases. Aplikasi hanya memberi tahu;
/// unduh & pasang terjadi hanya bila pengguna menekan "Perbarui".
///
/// Yang dikirim ke GitHub hanyalah permintaan HTTP biasa ke API rilis publik;
/// tidak ada berkas atau data pengguna yang ikut terkirim.
class UpdateService {
  static const String repo = 'stefanusgalihpro/Nih-Kompres';
  static const Duration _timeout = Duration(seconds: 8);

  final http.Client _client;

  UpdateService({http.Client? client}) : _client = client ?? http.Client();

  /// Mengembalikan info rilis bila ada versi lebih baru, atau null bila
  /// sudah terbaru / tidak ada rilis / tidak ada koneksi.
  Future<AppUpdateInfo?> checkForUpdate({String? currentVersion}) async {
    final installed = currentVersion ?? (await PackageInfo.fromPlatform()).version;
    try {
      final response = await _client.get(
        Uri.parse('https://api.github.com/repos/$repo/releases/latest'),
        headers: const {'Accept': 'application/vnd.github+json'},
      ).timeout(_timeout);
      if (response.statusCode != 200) return null;
      return parseLatestRelease(response.body, installed);
    } catch (_) {
      // Offline atau GitHub tidak terjangkau: diam saja, coba lagi lain waktu.
      return null;
    }
  }

  /// Dipisah supaya bisa diuji tanpa jaringan.
  static AppUpdateInfo? parseLatestRelease(String body, String installedVersion) {
    final json = jsonDecode(body) as Map<String, dynamic>;
    if (json['draft'] == true || json['prerelease'] == true) return null;
    final tag = (json['tag_name'] as String? ?? '').trim();
    final latest = tag.startsWith('v') ? tag.substring(1) : tag;
    if (compareVersions(latest, installedVersion) <= 0) return null;
    return AppUpdateInfo(
      version: latest,
      releaseNotes: (json['body'] as String? ?? '').trim(),
      releaseUrl: json['html_url'] as String? ?? 'https://github.com/$repo/releases/latest',
      assets: [
        for (final a in (json['assets'] as List<dynamic>? ?? const []))
          if (a is Map<String, dynamic> && a['browser_download_url'] is String)
            ReleaseAsset(
              name: a['name'] as String? ?? '',
              url: a['browser_download_url'] as String,
              size: (a['size'] as num?)?.toInt() ?? 0,
            ),
      ],
    );
  }

  /// Membandingkan versi semantik "1.2.3" (abaikan suffix seperti "+4" / "-beta").
  /// Hasil > 0 bila [a] lebih baru dari [b].
  static int compareVersions(String a, String b) {
    List<int> parts(String v) => v
        .split(RegExp(r'[+-]'))
        .first
        .split('.')
        .map((p) => int.tryParse(p) ?? 0)
        .toList();
    final pa = parts(a);
    final pb = parts(b);
    for (var i = 0; i < 3; i++) {
      final x = i < pa.length ? pa[i] : 0;
      final y = i < pb.length ? pb[i] : 0;
      if (x != y) return x.compareTo(y);
    }
    return 0;
  }
}
