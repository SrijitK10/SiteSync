import 'dart:async';

Future<void> cleanupOldInstallersPlatform() async {}

Future<String> getUpdateTempFilePathPlatform(String fileName) async {
  throw UnsupportedError('Windows self-update is only supported on Windows.');
}

Future<String> computeFileSha256Platform(String filePath) async {
  throw UnsupportedError('Windows self-update is only supported on Windows.');
}

Future<int> getFileSizePlatform(String filePath) async {
  throw UnsupportedError('Windows self-update is only supported on Windows.');
}

Future<void> deleteFileIfExistsPlatform(String filePath) async {}

Future<void> launchSilentInstallerAndExitPlatform(String installerPath) async {
  throw UnsupportedError('In-app self-update is only supported on Windows and Android.');
}

Future<void> launchAndroidApkInstallerPlatform(String apkPath) async {
  throw UnsupportedError('In-app self-update is only supported on Windows and Android.');
}
