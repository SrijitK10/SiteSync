class DesktopPhoneAuthCancelledException implements Exception {
  const DesktopPhoneAuthCancelledException();

  @override
  String toString() => 'Phone verification was cancelled.';
}

class DesktopPhoneAuthTimeoutException implements Exception {
  const DesktopPhoneAuthTimeoutException();

  @override
  String toString() =>
      'Phone verification timed out. Please try sending the code again.';
}

class DesktopPhoneAuthSession {
  const DesktopPhoneAuthSession({
    required this.authUri,
    required this.idTokenFuture,
    required this.cancel,
  });

  final Uri authUri;
  final Future<String> idTokenFuture;
  final Future<void> Function() cancel;
}
