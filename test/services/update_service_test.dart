import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:nih_kompress/services/update/update_service.dart';

String _release(String tag, {bool prerelease = false}) => jsonEncode({
      'tag_name': tag,
      'body': 'Perbaikan bug',
      'html_url': 'https://github.com/x/y/releases/tag/$tag',
      'draft': false,
      'prerelease': prerelease,
    });

void main() {
  test('compareVersions membandingkan per angka, bukan teks', () {
    expect(UpdateService.compareVersions('1.10.0', '1.9.0'), greaterThan(0));
    expect(UpdateService.compareVersions('1.1', '1.1.0'), 0);
    expect(UpdateService.compareVersions('1.1.0+5', '1.1.0'), 0);
    expect(UpdateService.compareVersions('1.0.9', '1.1.0'), lessThan(0));
  });

  test('rilis lebih baru dilaporkan, tag "v" dibuang', () {
    final info = UpdateService.parseLatestRelease(_release('v1.2.0'), '1.1.0');
    expect(info, isNotNull);
    expect(info!.version, '1.2.0');
    expect(info.releaseUrl, contains('v1.2.0'));
  });

  test('versi sama atau lebih lama tidak dilaporkan', () {
    expect(UpdateService.parseLatestRelease(_release('v1.1.0'), '1.1.0'), isNull);
    expect(UpdateService.parseLatestRelease(_release('v1.0.0'), '1.1.0'), isNull);
  });

  test('prerelease diabaikan', () {
    expect(UpdateService.parseLatestRelease(_release('v2.0.0', prerelease: true), '1.1.0'), isNull);
  });
}
