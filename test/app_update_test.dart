import 'package:flutter_test/flutter_test.dart';
import 'package:minitela/src/update/app_update.dart';

void main() {
  test('compara versões ignorando o sufixo de build', () {
    expect(compareAppVersions('1.0.1', '1.0.0'), greaterThan(0));
    expect(compareAppVersions('v1.2.0+4', '1.2.0'), 0);
    expect(compareAppVersions('1.0.0', '1.1.0'), lessThan(0));
  });

  test('lê a versão e os instaladores da release do GitHub', () {
    final release = parseGitHubRelease({
      'tag_name': 'v1.3.0+9',
      'html_url':
          'https://github.com/itsrafaangelo/Minitela-Positivo-Vision-R15M/releases/tag/v1.3.0+9',
      'assets': [
        {
          'name': 'Minitela-x86_64.AppImage',
          'browser_download_url': 'https://example.test/app.AppImage',
        },
        {
          'name': 'Minitela-x86_64.AppImage.zsync',
          'browser_download_url': 'https://example.test/app.AppImage.zsync',
        },
        {
          'name': 'Minitela-Setup.exe',
          'browser_download_url': 'https://example.test/setup.exe',
        },
      ],
    });

    expect(release, isNotNull);
    expect(release!.version, '1.3.0');
    expect(release.appImageUrl, 'https://example.test/app.AppImage');
    expect(release.setupUrl, 'https://example.test/setup.exe');
    expect(
      release.pageUrl,
      'https://github.com/itsrafaangelo/Minitela-Positivo-Vision-R15M/releases/tag/v1.3.0+9',
    );
  });
}
