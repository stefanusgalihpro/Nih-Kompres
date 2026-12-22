import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nih_kompress/presentation/screens/home/home_screen.dart';
import 'package:nih_kompress/presentation/screens/home/home_shortcuts.dart';
import 'package:nih_kompress/presentation/screens/home/tool_category_screen.dart';
import 'package:nih_kompress/core/l10n/app_lang.dart';
import 'package:nih_kompress/presentation/screens/settings/settings_screen.dart';
import 'package:nih_kompress/presentation/screens/ocr/ocr_screen.dart';
import 'package:nih_kompress/presentation/screens/pas_foto/pas_foto_background_screen.dart';
import 'package:nih_kompress/presentation/screens/pdf_viewer/pdf_viewer_screen.dart';
import 'package:nih_kompress/presentation/screens/pdf_password/pdf_password_screen.dart';
import 'package:nih_kompress/presentation/screens/pdf_sign/pdf_sign_screen.dart';
import 'package:nih_kompress/presentation/screens/stamp/stamp_screen.dart';
import 'package:nih_kompress/presentation/screens/watermark_clean/watermark_clean_screen.dart';
import 'package:nih_kompress/presentation/screens/pdf_organize/pdf_organize_screen.dart';
import 'package:nih_kompress/presentation/screens/portal/portal_presets_screen.dart';
import 'package:nih_kompress/presentation/screens/ktp_combine/ktp_combine_screen.dart';
import 'package:nih_kompress/presentation/screens/image_to_pdf/image_to_pdf_screen.dart';
import 'package:nih_kompress/presentation/screens/word_to_pdf/word_to_pdf_screen.dart';
import 'package:nih_kompress/presentation/screens/crop_rotate/crop_rotate_screen.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Paths extends Fake with MockPlatformInterfaceMixin implements PathProviderPlatform {
  @override
  Future<String?> getApplicationDocumentsPath() async => '.';
  @override
  Future<String?> getTemporaryPath() async => '.';
}

/// HP kecil + huruf besar: tidak boleh ada teks yang meluber.
void main() {
  setUpAll(() {
    PathProviderPlatform.instance = _Paths();
    SharedPreferences.setMockInitialValues({
      'home_shortcuts': [HomeTool.portal.name, HomeTool.sign.name, HomeTool.cleanMark.name, HomeTool.organize.name],
    });
  });

  for (final scale in [1.0, 1.5]) {
    testWidgets('Home has no overflow at text scale $scale on a 360dp phone', (t) async {
      t.view.physicalSize = const Size(360, 4000);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(size: const Size(360, 4000), textScaler: TextScaler.linear(scale)),
            child: const HomeScreen(),
          ),
        ),
      ));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      // Semua kategori tampil.
      for (final g in ToolGroup.values) {
        expect(find.text(g.label), findsOneWidget);
      }
    });
  }

  final screens = <String, Widget>{
    'Settings': const SettingsScreen(),
    'OCR': const OcrScreen(),
    'Pas foto': const PasFotoBackgroundScreen(),
    'PDF viewer': const PdfViewerScreen(),
    'Kunci PDF': const PdfPasswordScreen(),
    'Tanda tangan': const PdfSignScreen(),
    'Tandai KTP': const StampScreen(),
    'Hapus tanda scan': const WatermarkCleanScreen(),
    'Atur halaman': const PdfOrganizeScreen(),
    'Berkas pendaftaran': const PortalPresetsScreen(),
    'Gabung KTP': const KtpCombineScreen(),
    'Foto ke PDF': const ImageToPdfScreen(),
    'Potong & putar': const CropRotateScreen(),
    'Word ke PDF': const WordToPdfScreen(),
    for (final g in ToolGroup.values) 'Kategori ${g.name}': ToolCategoryScreen(group: g, onOpen: (_) {}),
  };
  for (final lang in AppLang.values)
  for (final e in screens.entries) {
    testWidgets('${e.key} (${lang.name}) has no overflow at text scale 1.5 on a 360dp phone', (t) async {
      await LangController.instance.set(lang);
      addTearDown(() => LangController.instance.set(AppLang.id));
      t.view.physicalSize = const Size(360, 3000);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
        child: MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: Size(360, 3000), textScaler: TextScaler.linear(1.5)),
            child: e.value,
          ),
        ),
      ));
      await t.pump(const Duration(milliseconds: 300));
      expect(t.takeException(), isNull);
    });
  }

  // Beranda dan menu Pengaturan muat di satu layar HP 360x760 tanpa digulir.
  for (final lang in AppLang.values) {
    for (final e in {'Home': const HomeScreen(), 'Settings menu': const SettingsScreen()}.entries) {
      testWidgets('${e.key} (${lang.name}) fits a 360x690 viewport without scrolling', (t) async {
        await LangController.instance.set(lang);
        addTearDown(() => LangController.instance.set(AppLang.id));
        t.view.physicalSize = const Size(360, 690);
        t.view.devicePixelRatio = 1.0;
        addTearDown(t.view.reset);
        await t.pumpWidget(ProviderScope(child: MaterialApp(home: LangScope(child: e.value))));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        if (e.key == 'Home') {
          final pos = t.state<ScrollableState>(find.byType(Scrollable).first).position;
          expect(pos.maxScrollExtent, 0, reason: 'must fit without scrolling');
        } else {
          // Semua menu terlihat; logo studio di bawahnya boleh lewat layar.
          final last = find.text(lang == AppLang.en ? 'About' : 'Tentang aplikasi');
          expect(t.getBottomLeft(last).dy, lessThan(690));
        }
      });
    }
  }

  for (final lang in AppLang.values) {
    testWidgets('Foto ke PDF (${lang.name}): label ukuran & orientasi tidak turun baris', (t) async {
      await LangController.instance.set(lang);
      addTearDown(() => LangController.instance.set(AppLang.id));
      t.view.physicalSize = const Size(360, 1600);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(const ProviderScope(child: MaterialApp(home: ImageToPdfScreen())));
      await t.pumpAndSettle();
      final labels = lang == AppLang.id
          ? ['A4', 'Ikuti Foto', 'Otomatis', 'Tegak', 'Mendatar']
          : ['A4', 'Photo Size', 'Auto', 'Portrait', 'Landscape'];
      for (final l in labels) {
        expect(t.getSize(find.text(l)).height, lessThan(24), reason: '"$l" turun ke baris kedua');
      }
      expect(find.text(lang == AppLang.id ? 'Ketuk untuk unggah' : 'Tap to upload'), findsOneWidget);
    });
  }
}
