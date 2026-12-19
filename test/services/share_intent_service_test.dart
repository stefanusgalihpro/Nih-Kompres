import 'package:flutter_test/flutter_test.dart';
import 'package:nih_kompress/services/share/share_intent_service.dart';

void main() {
  test('parse mengenali foto dan PDF, membuang entri rusak', () {
    final files = ShareIntentService.parse([
      {'path': '/c/a.jpg', 'name': 'a.jpg', 'mime': 'image/jpeg'},
      {'path': '/c/b.pdf', 'name': 'b.PDF', 'mime': ''},
      {'name': 'tanpa-path'},
      'bukan map',
    ]);
    expect(files, hasLength(2));
    expect(files[0].isImage, isTrue);
    expect(files[1].isPdf, isTrue);
  });
}
