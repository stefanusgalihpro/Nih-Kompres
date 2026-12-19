import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _kAutoCheckKey = 'update_auto_check';
const _kLastCheckKey = 'update_last_check_ms';
const _kDismissedKey = 'update_dismissed_version';

/// Saklar "Cek pembaruan otomatis" (bawaan: aktif).
class UpdateAutoCheckNotifier extends StateNotifier<bool> {
  UpdateAutoCheckNotifier() : super(true) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    state = prefs.getBool(_kAutoCheckKey) ?? true;
  }

  Future<void> setEnabled(bool value) async {
    state = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAutoCheckKey, value);
  }
}

final updateAutoCheckProvider =
    StateNotifierProvider<UpdateAutoCheckNotifier, bool>((ref) => UpdateAutoCheckNotifier());

abstract final class UpdatePrefs {
  /// Cek otomatis paling sering sekali sehari, dan hanya bila saklar aktif.
  static Future<bool> shouldAutoCheck() async {
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool(_kAutoCheckKey) ?? true)) return false;
    final last = prefs.getInt(_kLastCheckKey) ?? 0;
    final elapsed = DateTime.now().millisecondsSinceEpoch - last;
    return elapsed > const Duration(days: 1).inMilliseconds;
  }

  static Future<void> markChecked() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kLastCheckKey, DateTime.now().millisecondsSinceEpoch);
  }

  /// Versi yang sudah dijawab "Nanti saja" tidak ditawarkan lagi otomatis.
  static Future<bool> isDismissed(String version) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kDismissedKey) == version;
  }

  static Future<void> dismiss(String version) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kDismissedKey, version);
  }
}
