import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

Directory _updateCacheDir() =>
    Directory(p.join(Directory.systemTemp.path, 'RupayanSiteSyncUpdate'));

Future<void> cleanupOldInstallersPlatform() async {
  try {
    final dir = _updateCacheDir();
    if (!await dir.exists()) return;
    await for (final entity in dir.list()) {
      if (entity is File && entity.path.toLowerCase().endsWith('.exe')) {
        try {
          await entity.delete();
        } catch (_) {
          // Ignore locked files still finishing an update.
        }
      }
    }
  } catch (_) {}
}

Future<String> getUpdateTempFilePathPlatform(String fileName) async {
  final dir = _updateCacheDir();
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  return p.join(dir.path, safeName);
}

Future<String> computeFileSha256Platform(String filePath) async {
  final file = File(filePath);
  final digest = await sha256.bind(file.openRead()).first;
  return digest.toString().toLowerCase();
}

Future<int> getFileSizePlatform(String filePath) async {
  return File(filePath).length();
}

Future<void> deleteFileIfExistsPlatform(String filePath) async {
  try {
    final file = File(filePath);
    if (await file.exists()) {
      await file.delete();
    }
  } catch (_) {}
}

Future<void> launchSilentInstallerAndExitPlatform(String installerPath) async {
  await Process.start(
    installerPath,
    const [
      '/VERYSILENT',
      '/SUPPRESSMSGBOXES',
      '/NORESTART',
      '/CLOSEAPPLICATIONS',
    ],
    mode: ProcessStartMode.detached,
    runInShell: false,
  );
  // Give Windows a brief moment to spawn the child installer cleanly, then
  // exit so Inno Setup can overwrite rupayan.exe and relaunch it.
  await Future<void>.delayed(const Duration(milliseconds: 150));
  exit(0);
}
