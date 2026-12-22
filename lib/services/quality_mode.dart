import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum QualityMode {
  auto('Otomatis', 'Menyesuaikan kemampuan HP. Kualitas tinggi aktif bila RAM 6 GB atau lebih.', 'Auto',
      'Adapts to your phone. High quality is used when RAM is 6 GB or more.'),
  saver('Hemat', 'Proses paling ringan. Cocok untuk HP dengan RAM kecil.', 'Light',
      'Lightest processing. Best for phones with less memory.'),
  high('Tinggi', 'Scan hingga 4000 px dan PDF ke Gambar 300 DPI. Proses lebih lama.', 'High',
      'Scans up to 4000 px and PDF to Image at 300 DPI. Takes longer.');

  final String label;
  final String description;
  final String labelEn;
  final String descriptionEn;
  const QualityMode(this.label, this.description, this.labelEn, this.descriptionEn);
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
