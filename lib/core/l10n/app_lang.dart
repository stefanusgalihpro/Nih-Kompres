import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Bahasa tampilan aplikasi.
enum AppLang {
  id('Bahasa Indonesia'),
  en('English');

  final String nativeName;
  const AppLang(this.nativeName);
}

const _kKey = 'app_lang';

/// Pilihan bahasa, disimpan di HP. Satu instance untuk seluruh aplikasi.
class LangController extends ValueNotifier<AppLang> {
  LangController._() : super(AppLang.id);
  static final instance = LangController._();

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    value = AppLang.values.where((l) => l.name == p.getString(_kKey)).firstOrNull ?? AppLang.id;
  }

  Future<void> set(AppLang lang) async {
    value = lang;
    final p = await SharedPreferences.getInstance();
    await p.setString(_kKey, lang.name);
  }
}

/// Dipasang di atas seluruh layar. Widget yang memanggil [BuildContextLang.tr]
/// ikut dibangun ulang saat bahasa berganti.
class LangScope extends InheritedNotifier<LangController> {
  LangScope({super.key, required super.child}) : super(notifier: LangController.instance);

  static AppLang of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LangScope>()?.notifier?.value ?? LangController.instance.value;
}

extension BuildContextLang on BuildContext {
  AppLang get lang => LangScope.of(this);

  /// Pilih teks sesuai bahasa aktif.
  String tr(String id, String en) => lang == AppLang.en ? en : id;
}
