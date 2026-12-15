import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'platform_utils.dart';
import 'windows_installer_runner_stub.dart'
    if (dart.library.io) 'windows_installer_runner_io.dart';

const String kAppVersion = String.fromEnvironment(
  'APP_VERSION',
  defaultValue: '1.0.0',
);
const int kAppBuildNumber = int.fromEnvironment(
  'APP_BUILD_NUMBER',
  defaultValue: 3,
);
const String kAppCommitSha = String.fromEnvironment(
  'APP_COMMIT_SHA',
  defaultValue: '',
);

const String kGitHubOwner = 'SrijitK10';
const String kGitHubRepo = 'SiteSync';
const String kLatestManifestUrl =
    'https://github.com/$kGitHubOwner/$kGitHubRepo/releases/latest/download/latest-windows.json';
const String kLatestAndroidManifestUrl =
    'https://github.com/$kGitHubOwner/$kGitHubRepo/releases/latest/download/latest-android.json';
const String kLatestReleaseApiUrl =
    'https://api.github.com/repos/$kGitHubOwner/$kGitHubRepo/releases/latest';

class InstalledAppBuild {
  const InstalledAppBuild({
    required this.version,
    required this.buildNumber,
    this.commitSha = '',
  });

  final String version;
  final int buildNumber;
  final String commitSha;

  String get displayVersion => '$version+$buildNumber';
}

const InstalledAppBuild kInstalledAppBuild = InstalledAppBuild(
  version: kAppVersion,
  buildNumber: kAppBuildNumber,
  commitSha: kAppCommitSha,
);

class WindowsReleaseInfo {
  const WindowsReleaseInfo({
    required this.version,
    required this.buildNumber,
    required this.fullVersion,
    required this.tagName,
    required this.downloadUrl,
    this.commitSha = '',
    this.expectedSha256,
    this.expectedSize,
    this.releaseUrl,
    this.publishedAt,
  });

  final String version;
  final int buildNumber;
  final String fullVersion;
  final String tagName;
  final String downloadUrl;
  final String commitSha;
  final String? expectedSha256;
  final int? expectedSize;
  final String? releaseUrl;
  final DateTime? publishedAt;

  static WindowsReleaseInfo? tryFromManifestJson(
    Map<String, dynamic> json, {
    bool isAndroid = false,
  }) {
    final version = (json['version'] ?? '').toString().trim();
    if (version.isEmpty) return null;

    final buildNumberRaw = json['buildNumber'];
    final buildNumber = buildNumberRaw is int
        ? buildNumberRaw
        : int.tryParse(buildNumberRaw?.toString() ?? '') ?? 1;

    final fullVersion =
        (json['fullVersion'] ?? '$version+$buildNumber').toString().trim();
    final tagName = (json['tagName'] ?? '').toString().trim();
    final defaultAsset =
        isAndroid ? 'RupayanSiteSync.apk' : 'RupayanSetup.exe';
    final installerAsset = (json['installerAsset'] ??
            json['apkAsset'] ??
            defaultAsset)
        .toString()
        .trim();

    final downloadUrl = tagName.isNotEmpty
        ? 'https://github.com/$kGitHubOwner/$kGitHubRepo/releases/download/$tagName/$installerAsset'
        : 'https://github.com/$kGitHubOwner/$kGitHubRepo/releases/latest/download/$installerAsset';

    final sizeRaw = json['installerSize'] ?? json['apkSize'];
    final expectedSize = sizeRaw is int
        ? sizeRaw
        : int.tryParse(sizeRaw?.toString() ?? '');

    final shaRaw =
        (json['installerSha256'] ?? json['apkSha256'])?.toString().trim().toLowerCase();
    final publishedRaw = json['publishedAt']?.toString();

    return WindowsReleaseInfo(
      version: version,
      buildNumber: buildNumber,
      fullVersion: fullVersion,
      tagName: tagName,
      downloadUrl: downloadUrl,
      commitSha: (json['commitSha'] ?? '').toString().trim(),
      expectedSha256: (shaRaw != null && shaRaw.isNotEmpty) ? shaRaw : null,
      expectedSize: expectedSize,
      releaseUrl: json['releaseUrl']?.toString(),
      publishedAt:
          publishedRaw != null ? DateTime.tryParse(publishedRaw) : null,
    );
  }

  static WindowsReleaseInfo? tryFromGitHubReleaseApi(
    Map<String, dynamic> json, {
    bool isAndroid = false,
  }) {
    final tagName = (json['tag_name'] ?? '').toString().trim();
    final assets = json['assets'];
    if (assets is! List) return null;

    Map<String, dynamic>? setupAsset;
    final preferredNames = isAndroid
        ? const ['rupayansitesync.apk', 'app-release.apk']
        : const ['rupayansetup.exe'];
    final fallbackExt = isAndroid ? '.apk' : '.exe';

    for (final item in assets) {
      if (item is Map<String, dynamic>) {
        final name = (item['name'] ?? '').toString().toLowerCase();
        if (preferredNames.contains(name)) {
          setupAsset = item;
          break;
        }
      }
    }
    setupAsset ??= assets.whereType<Map<String, dynamic>>().firstWhere(
          (a) => (a['name'] ?? '').toString().toLowerCase().endsWith(fallbackExt),
          orElse: () => <String, dynamic>{},
        );

    final downloadUrl = (setupAsset['browser_download_url'] ?? '').toString();
    if (downloadUrl.isEmpty) return null;

    final parsed = parseVersionFromTag(tagName);
    final sizeRaw = setupAsset['size'];
    final expectedSize = sizeRaw is int
        ? sizeRaw
        : int.tryParse(sizeRaw?.toString() ?? '');

    return WindowsReleaseInfo(
      version: parsed.version,
      buildNumber: parsed.buildNumber,
      fullVersion: '${parsed.version}+${parsed.buildNumber}',
      tagName: tagName,
      downloadUrl: downloadUrl,
      expectedSize: expectedSize,
      releaseUrl: json['html_url']?.toString(),
      publishedAt: json['published_at'] != null
          ? DateTime.tryParse(json['published_at'].toString())
          : null,
    );
  }

  static ({String version, int buildNumber}) parseVersionFromTag(String tag) {
    final match = RegExp(
      r'v?(\d+\.\d+\.\d+)(?:[+\-_.]?(?:build\.?)?(\d+))?',
      caseSensitive: false,
    ).firstMatch(tag);
    if (match == null) {
      return (version: '0.0.0', buildNumber: 0);
    }
    return (
      version: match.group(1)!,
      buildNumber: int.tryParse(match.group(2) ?? '') ?? 1,
    );
  }

  bool isNewerThan(InstalledAppBuild current) {
    final remoteParts = _parseSemver(version);
    final localParts = _parseSemver(current.version);

    for (var i = 0; i < 3; i++) {
      if (remoteParts[i] > localParts[i]) return true;
      if (remoteParts[i] < localParts[i]) return false;
    }

    if (buildNumber > current.buildNumber) return true;
    if (buildNumber < current.buildNumber) return false;

    if (commitSha.isNotEmpty &&
        current.commitSha.isNotEmpty &&
        commitSha.toLowerCase() != current.commitSha.toLowerCase()) {
      return true;
    }

    return false;
  }

  static List<int> _parseSemver(String raw) {
    final cleaned = raw.split('+').first.split('-').first.trim();
    final parts = cleaned.split('.');
    return List<int>.generate(
      3,
      (i) => i < parts.length ? (int.tryParse(parts[i]) ?? 0) : 0,
    );
  }
}

class WindowsUpdateService {
  WindowsUpdateService({
    Dio? dio,
    InstalledAppBuild? installedBuild,
    bool? targetAndroid,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(minutes: 5),
                followRedirects: true,
                maxRedirects: 5,
                headers: const {
                  'Accept': 'application/json',
                  'Cache-Control': 'no-cache',
                },
              ),
            ),
        _installedBuild = installedBuild ?? kInstalledAppBuild,
        _targetAndroidOverride = targetAndroid;

  final Dio _dio;
  final InstalledAppBuild _installedBuild;
  final bool? _targetAndroidOverride;

  InstalledAppBuild get installedBuild => _installedBuild;

  bool get _isAndroid => _targetAndroidOverride ?? isAndroidDevice;

  bool get isSupported =>
      _targetAndroidOverride != null || isWindowsDesktop || isAndroidDevice;

  String get _manifestUrl =>
      _isAndroid ? kLatestAndroidManifestUrl : kLatestManifestUrl;

  Future<void> cleanupStaleInstallers() => cleanupOldInstallersPlatform();

  Future<WindowsReleaseInfo?> fetchLatestRelease() async {
    try {
      final response = await _dio.get<dynamic>(
        _manifestUrl,
        options: Options(responseType: ResponseType.plain),
      );
      final raw = response.data?.toString() ?? '';
      if (raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final parsed = WindowsReleaseInfo.tryFromManifestJson(
            decoded,
            isAndroid: _isAndroid,
          );
          if (parsed != null) return parsed;
        }
      }
    } catch (e) {
      debugPrint('Manifest fetch failed, falling back to GitHub API: $e');
    }

    final apiResponse = await _dio.get<dynamic>(
      kLatestReleaseApiUrl,
      options: Options(
        headers: const {'Accept': 'application/vnd.github+json'},
      ),
    );
    final apiData = apiResponse.data;
    if (apiData is Map<String, dynamic>) {
      return WindowsReleaseInfo.tryFromGitHubReleaseApi(
        apiData,
        isAndroid: _isAndroid,
      );
    }
    if (apiData is String && apiData.trim().isNotEmpty) {
      final decoded = jsonDecode(apiData);
      if (decoded is Map<String, dynamic>) {
        return WindowsReleaseInfo.tryFromGitHubReleaseApi(
          decoded,
          isAndroid: _isAndroid,
        );
      }
    }
    return null;
  }

  Future<WindowsReleaseInfo?> checkForUpdate() async {
    if (!isSupported) return null;
    await cleanupStaleInstallers();
    final latest = await fetchLatestRelease();
    if (latest == null) return null;
    return latest.isNewerThan(_installedBuild) ? latest : null;
  }

  Future<String> downloadAndVerifyInstaller(
    WindowsReleaseInfo release, {
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    if (!isSupported) {
      throw UnsupportedError(
        'In-app self-update is only supported on Windows and Android.',
      );
    }

    final tempFileName = _isAndroid
        ? 'RupayanSiteSync-${release.fullVersion}.apk'
        : 'RupayanSetup-${release.fullVersion}.exe';
    final targetPath = await getUpdateTempFilePathPlatform(tempFileName);
    await deleteFileIfExistsPlatform(targetPath);

    try {
      await _dio.download(
        release.downloadUrl,
        targetPath,
        cancelToken: cancelToken,
        onReceiveProgress: onProgress,
        options: Options(
          responseType: ResponseType.bytes,
          followRedirects: true,
          maxRedirects: 8,
        ),
      );

      final actualSize = await getFileSizePlatform(targetPath);
      if (actualSize <= 0) {
        throw Exception('Downloaded installer file is empty.');
      }
      if (release.expectedSize != null &&
          release.expectedSize! > 0 &&
          actualSize != release.expectedSize) {
        throw Exception(
          'Installer size mismatch (expected ${release.expectedSize} bytes, got $actualSize).',
        );
      }

      if (release.expectedSha256 != null && release.expectedSha256!.isNotEmpty) {
        final actualHash = await computeFileSha256Platform(targetPath);
        if (actualHash != release.expectedSha256!.toLowerCase()) {
          throw Exception('Installer checksum verification failed.');
        }
      }

      return targetPath;
    } catch (_) {
      await deleteFileIfExistsPlatform(targetPath);
      rethrow;
    }
  }

  Future<void> installAndRestart(String installerPath) async {
    if (!isSupported) {
      throw UnsupportedError(
        'In-app self-update is only supported on Windows and Android.',
      );
    }
    if (_isAndroid) {
      await launchAndroidApkInstallerPlatform(installerPath);
    } else {
      await launchSilentInstallerAndExitPlatform(installerPath);
    }
  }
}
