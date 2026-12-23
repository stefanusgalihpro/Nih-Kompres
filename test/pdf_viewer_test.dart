import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nih_kompress/presentation/screens/pdf_viewer/pdf_viewer_screen.dart';

void main() {
  testWidgets('tiap halaman hanya digambar sekali walau layar dibangun ulang', (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    const pdf = MethodChannel('com.nihkompress.app/pdf_service');
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    final rendered = <int>[];
    final gates = <Completer<void>>[];
    messenger.setMockMethodCallHandler(paths, (_) async => Directory.systemTemp.path);
    messenger.setMockMethodCallHandler(pdf, (call) async {
      if (call.method == 'countPdfPages') return 3;
      final page = call.arguments['from'] as int;
      rendered.add(page);
      final gate = Completer<void>();
      gates.add(gate);
      await gate.future;
      return ['${Directory.systemTemp.path}/tidak_ada_$page.jpg'];
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(pdf, null);
      messenger.setMockMethodCallHandler(paths, null);
    });

    await tester.pumpWidget(const MaterialApp(home: PdfViewerScreen(path: 'contoh.pdf')));
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      // Layar dibangun ulang saat halaman masih digambar.
      tester.element(find.byType(PdfViewerScreen)).markNeedsBuild();
      await tester.pump(const Duration(milliseconds: 50));
      if (i.isOdd && gates.isNotEmpty && !gates.last.isCompleted) gates.last.complete();
    }
    expect(rendered, isNotEmpty);
    expect(rendered.toSet().length, rendered.length, reason: 'halaman digambar berulang: $rendered');
  });
}
