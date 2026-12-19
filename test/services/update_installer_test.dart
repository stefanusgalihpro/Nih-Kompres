import 'package:flutter_test/flutter_test.dart';
import 'package:nih_kompress/services/update/update_installer.dart';
import 'package:nih_kompress/services/update/update_service.dart';

const _base = 'https://github.com/stefanusgalihpro/Nih-Kompres/releases/download/v1.2.0';

ReleaseAsset _a(String name, {String? url}) =>
    ReleaseAsset(name: name, url: url ?? '$_base/$name', size: 100);

void main() {
  final info = AppUpdateInfo(
    version: '1.2.0',
    releaseNotes: '',
    releaseUrl: '',
    assets: [
      _a('NihKompress-v1.2.0-armeabi-v7a.apk'),
      _a('NihKompress-v1.2.0-arm64-v8a.apk'),
      _a('NihKompress-v1.2.0-x86_64.apk'),
      _a('SHA256SUMS.txt'),
    ],
  );

  test('picks APK matching the first supported ABI', () {
    expect(info.apkFor(['arm64-v8a', 'armeabi-v7a'])!.name, contains('arm64-v8a'));
    expect(info.apkFor(['armeabi-v7a'])!.name, contains('armeabi-v7a'));
    expect(info.apkFor(['mips']), isNull);
    expect(info.checksums!.name, 'SHA256SUMS.txt');
  });

  test('only trusts downloads from this repo releases', () {
    expect(_a('x.apk').isTrusted, isTrue);
    expect(_a('x.apk', url: 'https://evil.example/x.apk').isTrusted, isFalse);
    expect(_a('x.apk', url: 'https://github.com/other/repo/releases/download/v1/x.apk').isTrusted, isFalse);
  });

  test('parses SHA256SUMS lines', () {
    const body = 'aaa111  NihKompress-v1.2.0-arm64-v8a.apk\nBBB222  NihKompress-v1.2.0-x86_64.apk\n';
    expect(UpdateInstaller.parseChecksum(body, 'NihKompress-v1.2.0-x86_64.apk'), 'bbb222');
    expect(UpdateInstaller.parseChecksum(body, 'missing.apk'), isNull);
  });

  test('parseLatestRelease reads assets', () {
    const body = '{"tag_name":"v9.0.0","body":"","html_url":"h","assets":[{"name":"a.apk","browser_download_url":"$_base/a.apk","size":5}]}';
    final parsed = UpdateService.parseLatestRelease(body, '1.0.0')!;
    expect(parsed.assets.single.size, 5);
  });
}
