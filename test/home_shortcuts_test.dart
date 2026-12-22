import 'package:flutter_test/flutter_test.dart';
import 'package:nih_kompress/presentation/screens/home/home_shortcuts.dart';

void main() {
  test('parse: default, unknown names, duplicates, max 4', () {
    expect(HomeShortcutsNotifier.parse(null), kDefaultShortcuts);
    expect(HomeShortcutsNotifier.parse(['nope']), kDefaultShortcuts);
    expect(HomeShortcutsNotifier.parse(['scan', 'scan', 'ktp']), [HomeTool.scan, HomeTool.ktp]);
    expect(HomeShortcutsNotifier.parse(['scan', 'ktp', 'merge', 'split', 'exif', 'crop', 'ocr']).length, kMaxShortcuts);
    expect(HomeShortcutsNotifier.parse(['compressImage', 'compressPdf']), kDefaultShortcuts);
  });
}
