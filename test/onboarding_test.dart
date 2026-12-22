import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nih_kompress/presentation/screens/onboarding/onboarding_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('perkenalan muncul sekali, lalu tidak lagi setelah selesai', (tester) async {
    SharedPreferences.setMockInitialValues({});
    expect(await OnboardingScreen.shouldShow(), isTrue);

    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const OnboardingScreen())),
          child: const Text('buka'),
        ),
      ),
    ));
    await tester.tap(find.text('buka'));
    await tester.pumpAndSettle();

    expect(find.text('Berkas Anda tetap di HP'), findsOneWidget);
    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mulai'));
    await tester.pumpAndSettle();

    expect(find.text('buka'), findsOneWidget);
    expect(await OnboardingScreen.shouldShow(), isFalse);
  });
}
