import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:nih_kompress/presentation/shared_widgets/whats_new.dart';

void main() {
  test('every release has an in-app changelog entry and a CHANGELOG.md section', () {
    final version = RegExp(r'^version: (\d+\.\d+\.\d+)', multiLine: true)
        .firstMatch(File('pubspec.yaml').readAsStringSync())!
        .group(1)!;
    expect(kChangelog.first.version, version, reason: 'tambahkan entri kChangelog untuk v$version');
    expect(File('CHANGELOG.md').readAsStringSync(), contains('## v$version'));
    expect(File('docs/releases/v$version.md').existsSync(), isTrue);
  });
}
