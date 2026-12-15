import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/services/windows_update_service.dart';

class _UpdateStubAdapter implements HttpClientAdapter {
  _UpdateStubAdapter(this.handler);
  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);
}

void main() {
  group('WindowsReleaseInfo', () {
    test('parses latest-windows.json manifest cleanly', () {
      final info = WindowsReleaseInfo.tryFromManifestJson({
        'version': '1.2.0',
        'buildNumber': 45,
        'fullVersion': '1.2.0+45',
        'commitSha': 'abcdef1234567890',
        'tagName': 'v1.2.0-build.45',
        'installerAsset': 'RupayanSetup.exe',
        'installerSize': 14555779,
        'installerSha256': 'ABCD1234',
        'releaseUrl':
            'https://github.com/SrijitK10/SiteSync/releases/tag/v1.2.0-build.45',
      });

      expect(info, isNotNull);
      expect(info!.version, '1.2.0');
      expect(info.buildNumber, 45);
      expect(info.fullVersion, '1.2.0+45');
      expect(info.expectedSha256, 'abcd1234');
      expect(info.expectedSize, 14555779);
      expect(
        info.downloadUrl,
        'https://github.com/SrijitK10/SiteSync/releases/download/v1.2.0-build.45/RupayanSetup.exe',
      );
    });

    test('parses GitHub Releases API payload fallback', () {
      final info = WindowsReleaseInfo.tryFromGitHubReleaseApi({
        'tag_name': 'v1.0.1-build.50',
        'html_url':
            'https://github.com/SrijitK10/SiteSync/releases/tag/v1.0.1-build.50',
        'assets': [
          {
            'name': 'RupayanSiteSync-Windows-Portable-v1.0.1+50.zip',
            'size': 20000000,
            'browser_download_url':
                'https://example.com/RupayanSiteSync-Windows-Portable.zip',
          },
          {
            'name': 'RupayanSetup.exe',
            'size': 15000000,
            'browser_download_url': 'https://example.com/RupayanSetup.exe',
          },
        ],
      });

      expect(info, isNotNull);
      expect(info!.version, '1.0.1');
      expect(info.buildNumber, 50);
      expect(info.downloadUrl, 'https://example.com/RupayanSetup.exe');
      expect(info.expectedSize, 15000000);
    });

    test('isNewerThan compares semver, buildNumber, and commitSha accurately',
        () {
      const current = InstalledAppBuild(
        version: '1.0.0',
        buildNumber: 43,
        commitSha: '1111aaaa',
      );

      const higherSemver = WindowsReleaseInfo(
        version: '1.0.1',
        buildNumber: 1,
        fullVersion: '1.0.1+1',
        tagName: 'v1.0.1-build.1',
        downloadUrl: 'https://example.com/RupayanSetup.exe',
      );
      expect(higherSemver.isNewerThan(current), isTrue);

      const higherBuild = WindowsReleaseInfo(
        version: '1.0.0',
        buildNumber: 44,
        fullVersion: '1.0.0+44',
        tagName: 'v1.0.0-build.44',
        downloadUrl: 'https://example.com/RupayanSetup.exe',
      );
      expect(higherBuild.isNewerThan(current), isTrue);

      const sameVersionDifferentCommit = WindowsReleaseInfo(
        version: '1.0.0',
        buildNumber: 43,
        commitSha: '2222bbbb',
        fullVersion: '1.0.0+43',
        tagName: 'v1.0.0-build.43',
        downloadUrl: 'https://example.com/RupayanSetup.exe',
      );
      expect(sameVersionDifferentCommit.isNewerThan(current), isTrue);

      const identical = WindowsReleaseInfo(
        version: '1.0.0',
        buildNumber: 43,
        commitSha: '1111aaaa',
        fullVersion: '1.0.0+43',
        tagName: 'v1.0.0-build.43',
        downloadUrl: 'https://example.com/RupayanSetup.exe',
      );
      expect(identical.isNewerThan(current), isFalse);

      const older = WindowsReleaseInfo(
        version: '0.9.9',
        buildNumber: 99,
        fullVersion: '0.9.9+99',
        tagName: 'v0.9.9-build.99',
        downloadUrl: 'https://example.com/RupayanSetup.exe',
      );
      expect(older.isNewerThan(current), isFalse);
    });

    test('parses latest-android.json manifest cleanly', () {
      final info = WindowsReleaseInfo.tryFromManifestJson({
        'version': '1.2.3',
        'buildNumber': 56,
        'fullVersion': '1.2.3+56',
        'commitSha': '1234abcd',
        'tagName': 'v1.2.3-build.56',
        'installerAsset': 'RupayanSiteSync.apk',
        'installerSize': 42000000,
        'installerSha256': 'DEADbeef',
        'releaseUrl':
            'https://github.com/SrijitK10/SiteSync/releases/tag/v1.2.3-build.56',
      }, isAndroid: true);

      expect(info, isNotNull);
      expect(info!.version, '1.2.3');
      expect(info.buildNumber, 56);
      expect(info.expectedSha256, 'deadbeef');
      expect(info.expectedSize, 42000000);
      expect(
        info.downloadUrl,
        'https://github.com/SrijitK10/SiteSync/releases/download/v1.2.3-build.56/RupayanSiteSync.apk',
      );
    });

    test('parses GitHub Releases API APK asset when isAndroid is true', () {
      final info = WindowsReleaseInfo.tryFromGitHubReleaseApi({
        'tag_name': 'v1.2.3-build.56',
        'html_url':
            'https://github.com/SrijitK10/SiteSync/releases/tag/v1.2.3-build.56',
        'assets': [
          {
            'name': 'RupayanSetup.exe',
            'size': 15000000,
            'browser_download_url': 'https://example.com/RupayanSetup.exe',
          },
          {
            'name': 'RupayanSiteSync-v1.2.3+56.apk',
            'size': 42000000,
            'browser_download_url':
                'https://example.com/RupayanSiteSync-v1.2.3+56.apk',
          },
          {
            'name': 'RupayanSiteSync.apk',
            'size': 42000000,
            'browser_download_url':
                'https://example.com/RupayanSiteSync.apk',
          },
        ],
      }, isAndroid: true);

      expect(info, isNotNull);
      expect(info!.version, '1.2.3');
      expect(info.buildNumber, 56);
      expect(info.downloadUrl, 'https://example.com/RupayanSiteSync.apk');
      expect(info.expectedSize, 42000000);
    });

    test('WindowsUpdateService checks latest-android.json when targetAndroid is true',
        () async {
      String? requestedUrl;
      final dio = Dio();
      dio.httpClientAdapter = _UpdateStubAdapter((options) async {
        requestedUrl = options.uri.toString();
        return ResponseBody.fromString(
          jsonEncode({
            'version': '1.2.3',
            'buildNumber': 56,
            'fullVersion': '1.2.3+56',
            'tagName': 'v1.2.3-build.56',
            'installerAsset': 'RupayanSiteSync.apk',
            'installerSize': 42000000,
            'installerSha256': 'abcd',
          }),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      final service = WindowsUpdateService(
        dio: dio,
        installedBuild: const InstalledAppBuild(version: '1.2.2', buildNumber: 55),
        targetAndroid: true,
      );

      final update = await service.checkForUpdate();
      expect(requestedUrl, kLatestAndroidManifestUrl);
      expect(update, isNotNull);
      expect(update!.fullVersion, '1.2.3+56');
      expect(
        update.downloadUrl,
        'https://github.com/SrijitK10/SiteSync/releases/download/v1.2.3-build.56/RupayanSiteSync.apk',
      );
    });
  });
}
