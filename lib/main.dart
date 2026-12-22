import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app.dart';
import 'core/l10n/app_lang.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LangController.instance.load();
  runApp(
    const ProviderScope(
      child: NihKompressApp(),
    ),
  );
}
