import 'dart:io' show Platform;

bool get isRunningInFlutterTest =>
    Platform.environment['FLUTTER_TEST'] == 'true';
