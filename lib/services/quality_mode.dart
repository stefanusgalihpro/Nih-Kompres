import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum QualityMode {
  auto('Otomatis', 'Tinggi kalau RAM HP 6 GB ke atas'),
  saver('Hemat', 'Paling ringan, aman untuk HP lama'),
  high('Tinggi', 'Scan 4000 px, PDF ke Gambar 300 DPI');

  final String label;
  final String description;
  const QualityMode(this.label, this.description);
}

const _kKey = 'quality_mode';
const _channel = MethodChannel('com.nihkompress.app/pdf_service');

class QualityModeNotifier extends StateNotifier<QualityMode> {
  QualityModeNotifier() : super(QualityMode.auto) {
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final v = QualityMode.values.where((m) => m.name == p.getString(_kKey)).firstOrNull;
    if (v != null && mounted) state = v;
  }

  Future<void> set(QualityMode m) async {
    state = m;
    final p = await SharedPreferences.getInstance();
    await p.setString(_kKey, m.name);
  }
}

final qualityModeProvider =
    StateNotifierProvider<QualityModeNotifier, QualityMode>((ref) => QualityModeNotifier());

/// Dipakai oleh layar yang memproses berkas.
abstract final class Quality {
  static int? _ramMb;

  static Future<int> ramMb() async {
    if (_ramMb != null) return _ramMb!;
    try {
      _ramMb = await _channel.invokeMethod<int>('deviceMemoryMb') ?? 0;
    } catch (_) {
      _ramMb = 0;
    }
    return _ramMb!;
  }

  static Future<bool> isHigh() async {
    final p = await SharedPreferences.getInstance();
    final mode = QualityMode.values.where((m) => m.name == p.getString(_kKey)).firstOrNull ?? QualityMode.auto;
    return switch (mode) {
      QualityMode.high => true,
      QualityMode.saver => false,
      QualityMode.auto => await ramMb() >= 5800,
    };
  }

  /// Sisi terpanjang halaman scan.
  static Future<int> scanMaxSide() async => await isHigh() ? 4000 : 2400;
}
