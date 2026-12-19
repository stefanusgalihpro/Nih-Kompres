import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'update_service.dart';

/// Dilempar bila unduhan dibatalkan pengguna.
class UpdateCancelled implements Exception {}

/// Mengunduh APK rilis ke cache aplikasi, memeriksa keasliannya, lalu
/// membuka layar pasang Android. Android selalu meminta konfirmasi pengguna,
/// dan hanya menerima APK yang ditandatangani dengan kunci yang sama.
class UpdateInstaller {
  static const MethodChannel _channel = MethodChannel('com.nihkompress.app/update');

  final http.Client _client;
  bool _cancelled = false;

  UpdateInstaller({http.Client? client}) : _client = client ?? http.Client();

  void cancel() => _cancelled = true;

  static Future<List<String>> supportedAbis() async {
    try {
      final list = await _channel.invokeListMethod<String>('supportedAbis');
      return list ?? const [];
    } on MissingPluginException {
      return const [];
    }
  }

  static Future<bool> canInstall() async =>
      await _channel.invokeMethod<bool>('canInstall') ?? false;

  static Future<void> openInstallPermission() =>
      _channel.invokeMethod<void>('openInstallPermission');

  static Future<void> install(File apk) =>
      _channel.invokeMethod<void>('installApk', {'path': apk.path});

  /// Mengunduh [apk], memanggil [onProgress] dengan nilai 0..1.
  Future<File> download(
    ReleaseAsset apk, {
    ReleaseAsset? checksums,
    void Function(double progress)? onProgress,
  }) async {
    if (!apk.isTrusted) {
      throw const FormatException('Alamat unduhan bukan dari rilis resmi Nih Kompress.');
    }
    final dirPath = await _channel.invokeMethod<String>('updatesDir');
    final dir = Directory(dirPath!);
    // Bersihkan unduhan lama supaya cache tidak menumpuk.
    for (final f in dir.listSync().whereType<File>()) {
      try { f.deleteSync(); } catch (_) {}
    }
    final safeName = apk.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final file = File('${dir.path}/$safeName');

    final expectedHash = checksums != null && checksums.isTrusted
        ? await _expectedHash(checksums, apk.name)
        : null;
    if (checksums != null && expectedHash == null) {
      throw const FormatException('Tidak bisa memeriksa keaslian berkas. Coba lagi nanti.');
    }

    final response = await _client.send(http.Request('GET', Uri.parse(apk.url)));
    if (response.statusCode != 200) {
      throw HttpException('Unduhan gagal (kode ${response.statusCode}).');
    }
    final total = response.contentLength ?? apk.size;
    final sink = file.openWrite();
    final digestSink = _DigestSink();
    final hasher = sha256.startChunkedConversion(digestSink);
    var received = 0;
    try {
      await for (final chunk in response.stream) {
        if (_cancelled) throw UpdateCancelled();
        sink.add(chunk);
        hasher.add(chunk);
        received += chunk.length;
        if (total > 0) onProgress?.call(received / total);
      }
    } catch (_) {
      await sink.close();
      if (file.existsSync()) file.deleteSync();
      rethrow;
    }
    await sink.close();
    hasher.close();

    if (apk.size > 0 && received != apk.size) {
      file.deleteSync();
      throw const FormatException('Unduhan tidak lengkap. Coba lagi.');
    }
    if (expectedHash != null && digestSink.value.toString() != expectedHash) {
      file.deleteSync();
      throw const FormatException('Berkas pembaruan rusak atau tidak cocok. Coba lagi.');
    }
    return file;
  }

  Future<String?> _expectedHash(ReleaseAsset checksums, String apkName) async {
    try {
      final res = await _client.get(Uri.parse(checksums.url)).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return null;
      return parseChecksum(res.body, apkName);
    } catch (_) {
      return null;
    }
  }

  /// Format SHA256SUMS: "<hash>  <nama berkas>" per baris.
  static String? parseChecksum(String body, String fileName) {
    for (final line in body.split('\n')) {
      final parts = line.trim().split(RegExp(r'\s+'));
      if (parts.length >= 2 && parts.last.replaceFirst('*', '') == fileName) {
        return parts.first.toLowerCase();
      }
    }
    return null;
  }
}

class _DigestSink implements Sink<Digest> {
  late Digest value;
  @override
  void add(Digest data) => value = data;
  @override
  void close() {}
}
