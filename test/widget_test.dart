import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nih_kompress/presentation/screens/home/home_shortcuts.dart';
import 'package:nih_kompress/app.dart';
import 'package:nih_kompress/core/constants/app_strings.dart';
import 'package:nih_kompress/presentation/screens/home/widgets/quick_compress_card.dart';
import 'package:nih_kompress/presentation/screens/home/widgets/soft_tool_tile.dart';
import 'package:nih_kompress/presentation/screens/image_compress/image_compress_screen.dart';
import 'package:nih_kompress/presentation/screens/image_convert/image_convert_screen.dart';
import 'package:nih_kompress/presentation/screens/image_to_pdf/image_to_pdf_screen.dart';
import 'package:nih_kompress/presentation/screens/merge_pdf/merge_pdf_screen.dart';
import 'package:nih_kompress/presentation/screens/pdf_compress/pdf_compress_screen.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class MockPathProviderPlatform extends Fake
    with MockPlatformInterfaceMixin
    implements PathProviderPlatform {
  @override
  Future<String?> getApplicationDocumentsPath() async => '.';
  @override
  Future<String?> getTemporaryPath() async => '.';
}

void main() {
  setUpAll(() {
    PathProviderPlatform.instance = MockPathProviderPlatform();
  });

  testWidgets('Homepage renders Nih Kompress branding, Quick Compress, and More Tools',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(const ProviderScope(child: NihKompressApp()));

    // Layar pembuka menampilkan tanda ORCA STUDIO, lalu pindah ke beranda.
    expect(find.text(AppStrings.studioName), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1300));
    await tester.pump(const Duration(milliseconds: 400));

    // 1. Verifikasi Branding & Header
    expect(find.text(AppStrings.appName), findsOneWidget);

    // 2. Pintasan di atas
    expect(find.text('Pintasan'), findsOneWidget);
    expect(find.byType(QuickCompressCard), findsNWidgets(2));
    expect(find.text(AppStrings.compressImageTitle), findsWidgets);

    // 3. Alat dikelompokkan menurut tujuan
    expect(find.text(ToolGroup.berkas.label), findsOneWidget);
    expect(find.text(ToolGroup.scan.label), findsOneWidget);
    expect(find.byType(SoftToolTile), findsWidgets);

    // 3b. Pencarian: "pas foto" hanya menampilkan alat yang cocok
    await tester.enterText(find.byType(TextField), 'pas foto');
    await tester.pump();
    expect(find.text('Hasil pencarian'), findsOneWidget);
    expect(find.text(HomeTool.pasFotoBg.title), findsOneWidget);
    expect(find.text(HomeTool.merge.title), findsNothing);
    await tester.enterText(find.byType(TextField), 'zzzz');
    await tester.pump();
    expect(find.textContaining('Tidak ada alat yang cocok'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();

    // 4. Verifikasi Navigasi Bottom Navigation
    expect(find.text(AppStrings.navHome), findsOneWidget);
    expect(find.text(AppStrings.navHistory), findsOneWidget);
    expect(find.text(AppStrings.navSettings), findsOneWidget);

    // 5. Test Navigasi ke Layar Kompres Gambar
    await tester.tap(find.text(AppStrings.compressImageTitle).first);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(ImageCompressScreen), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));

    // 6. Test Navigasi ke Layar Kompres PDF
    await tester.tap(find.text(AppStrings.compressPdfTitle).first);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(PdfCompressScreen), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));

    // 7. Test Navigasi ke Layar Ubah Format
    await tester.tap(find.text(AppStrings.convertImageTitle).first);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(ImageConvertScreen), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));

    // 8. Test Navigasi ke Layar Foto ke PDF
    await tester.tap(find.text(AppStrings.imageToPdfTitle).first);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(ImageToPdfScreen), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));

    // 9. Test Navigasi ke Layar Gabung PDF
    await tester.tap(find.text(AppStrings.mergePdfTitle).first);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(MergePdfScreen), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));

    // 10. Test Tab Riwayat & Pengaturan
    await tester.tap(find.text(AppStrings.navHistory));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text(AppStrings.historyEmptyTitle), findsOneWidget);

    await tester.tap(find.text(AppStrings.navSettings));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text(AppStrings.settingsPrivacy), findsOneWidget);
  });
}
