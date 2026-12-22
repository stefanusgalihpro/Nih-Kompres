import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app.dart';
import 'core/l10n/app_lang.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LangController.instance.load();
  // Lisensi huruf Word ke PDF (SIL OFL 1.1 dan Liberation).
  LicenseRegistry.addLicense(() async* {
    for (final (pkg, file) in [
      ('Carlito', 'OFL-Carlito.txt'),
      ('Caladea', 'OFL-Caladea.txt'),
      ('Liberation Fonts', 'LICENSE-Liberation.txt'),
    ]) {
      yield LicenseEntryWithLineBreaks([pkg], await rootBundle.loadString('assets/fonts/docx/$file'));
    }
  });
  runApp(
    const ProviderScope(
      child: NihKompressApp(),
    ),
  );
}
