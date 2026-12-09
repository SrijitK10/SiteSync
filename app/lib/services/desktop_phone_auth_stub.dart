import 'desktop_phone_auth_types.dart';

Future<DesktopPhoneAuthSession> startDesktopPhoneAuthPlatform({
  required String phoneNumber,
  String mode = 'login',
  Duration timeout = const Duration(minutes: 5),
}) {
  throw UnsupportedError(
    'Desktop browser phone verification is only supported on IO platforms.',
  );
}
