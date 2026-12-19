import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

/// Info rilis baru yang lebih tinggi dari versi terpasang.
class AppUpdateInfo {
  final String version;
  final String releaseNotes;
  final String releaseUrl;

  const AppUpdateInfo({
    required this.version,
    required this.releaseNotes,
    required this.releaseUrl,
  });
}

/// Mengecek rilis terbaru di GitHub Releases. Hanya memberi tahu: aplikasi
/// tidak mengunduh atau memasang apa pun, pengguna yang memutuskan.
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
