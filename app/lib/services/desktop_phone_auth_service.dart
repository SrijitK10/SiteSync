import 'package:url_launcher/url_launcher.dart';

import 'desktop_phone_auth_stub.dart'
    if (dart.library.io) 'desktop_phone_auth_io.dart';
import 'desktop_phone_auth_types.dart';

export 'desktop_phone_auth_types.dart';

class DesktopPhoneAuthService {
  static Future<DesktopPhoneAuthSession> startPhoneVerification({
    required String phoneNumber,
    String mode = 'login',
    Duration timeout = const Duration(minutes: 5),
  }) {
    return startDesktopPhoneAuthPlatform(
      phoneNumber: phoneNumber,
      mode: mode,
      timeout: timeout,
    );
  }

  /// Starts a loopback browser verification session, launches the system
  /// browser, and invokes [onVerified] with the resulting Firebase ID token.
  static Future<void> runVerificationFlow({
    required String phoneNumber,
    required String mode,
    required DesktopPhoneAuthSession? Function() getCurrentSession,
    required void Function(DesktopPhoneAuthSession? session) setSession,
    required void Function(bool loading) setLoading,
    required bool Function() isMounted,
    required Future<void> Function(String idToken) onVerified,
    required void Function(Object error) onError,
  }) async {
    await getCurrentSession()?.cancel();
    setLoading(true);

    DesktopPhoneAuthSession? session;
    try {
      session = await startPhoneVerification(
        phoneNumber: phoneNumber,
        mode: mode,
      );
      if (!isMounted()) {
        await session.cancel();
        return;
      }
      setLoading(false);
      setSession(session);

      await launchUrl(session.authUri, mode: LaunchMode.externalApplication);
      final idToken = await session.idTokenFuture;
      if (!isMounted()) return;

      setSession(null);
      setLoading(true);
      await onVerified(idToken);
    } on DesktopPhoneAuthCancelledException {
      if (isMounted()) {
        setSession(null);
        setLoading(false);
      }
    } catch (e) {
      await session?.cancel();
      if (isMounted()) {
        setSession(null);
        setLoading(false);
        onError(e);
      }
    }
  }
}
