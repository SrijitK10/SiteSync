import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'desktop_phone_auth_types.dart';

const String kDesktopOtpPageUrl =
    'https://sitesync-1vv.pages.dev/desktop-otp.html';

String _generateSecureState() {
  final random = Random.secure();
  final bytes = List<int>.generate(32, (_) => random.nextInt(256));
  return base64UrlEncode(bytes).replaceAll('=', '');
}

bool _constantTimeEquals(String a, String b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return diff == 0;
}

bool _looksLikeJwt(String token) {
  final parts = token.split('.');
  return parts.length == 3 && parts.every((part) => part.isNotEmpty);
}

Map<String, String> _parseCallbackBody(HttpRequest request, String rawBody) {
  final mime = request.headers.contentType?.mimeType.toLowerCase() ?? '';
  if (mime == 'application/x-www-form-urlencoded') {
    return Uri.splitQueryString(rawBody);
  }
  final decoded = jsonDecode(rawBody);
  if (decoded is! Map) {
    throw const FormatException('Invalid request body');
  }
  return decoded.map(
    (key, value) => MapEntry(key.toString(), value?.toString() ?? ''),
  );
}

String _escapeHtml(String input) {
  return input
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&#39;');
}

String _buildCallbackResultHtml({
  required String title,
  required String message,
  required bool success,
}) {
  final accent = success ? '#15803d' : '#dc2626';
  final bg = success ? '#f0fdf4' : '#fef2f2';
  final autoCloseScript = success
      ? '<script>setTimeout(function () { window.close(); }, 800);</script>'
      : '';
  return '''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>${_escapeHtml(title)}</title>
  <style>
    body {
      margin: 0;
      min-height: 100vh;
      display: flex;
      align-items: center;
      justify-content: center;
      padding: 24px;
      background: #f1f5f9;
      color: #0f172a;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
    }
    .card {
      width: 100%;
      max-width: 420px;
      background: #ffffff;
      border: 1px solid #e2e8f0;
      border-radius: 16px;
      padding: 28px;
      box-shadow: 0 12px 32px rgba(15, 23, 42, 0.08);
    }
    .pill {
      display: inline-block;
      padding: 6px 10px;
      border-radius: 8px;
      background: $bg;
      color: $accent;
      font-size: 13px;
      font-weight: 700;
      margin-bottom: 12px;
    }
    h1 { margin: 0 0 8px; font-size: 20px; }
    p { margin: 0; font-size: 14px; line-height: 1.5; color: #475569; }
  </style>
</head>
<body>
  <main class="card">
    <div class="pill">Rupayan SiteSync</div>
    <h1>${_escapeHtml(title)}</h1>
    <p>${_escapeHtml(message)}</p>
  </main>
  $autoCloseScript
</body>
</html>
''';
}

Future<DesktopPhoneAuthSession> startDesktopPhoneAuthPlatform({
  required String phoneNumber,
  String mode = 'login',
  Duration timeout = const Duration(minutes: 5),
}) async {
  final v4Server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  HttpServer? v6Server;
  try {
    v6Server = await HttpServer.bind(
      InternetAddress.loopbackIPv6,
      v4Server.port,
    );
  } catch (_) {
    // Ignore if IPv6 loopback is unavailable or dual-stack bound by v4Server.
  }

  final expectedState = _generateSecureState();
  final completer = Completer<String>();
  Timer? timer;
  var closed = false;

  Future<void> closeServers() async {
    if (closed) return;
    closed = true;
    timer?.cancel();
    timer = null;
    await Future.wait([
      v4Server.close(force: true).catchError((_) {}),
      if (v6Server != null) v6Server.close(force: true).catchError((_) {}),
    ]);
  }

  Future<void> cancel() async {
    await closeServers();
    if (!completer.isCompleted) {
      completer.completeError(const DesktopPhoneAuthCancelledException());
    }
  }

  timer = Timer(timeout, () async {
    await closeServers();
    if (!completer.isCompleted) {
      completer.completeError(const DesktopPhoneAuthTimeoutException());
    }
  });

  Future<void> writeCallbackResponse(
    HttpResponse res, {
    required int statusCode,
    required bool isForm,
    required String title,
    required String message,
    required bool success,
  }) async {
    res.statusCode = statusCode;
    if (isForm) {
      res.headers.contentType = ContentType.html;
      res.write(
        _buildCallbackResultHtml(
          title: title,
          message: message,
          success: success,
        ),
      );
    } else {
      res.headers.contentType = ContentType.json;
      res.write(
        jsonEncode(success ? {'ok': true} : {'error': message}),
      );
    }
    await res.close();
  }

  Future<void> handleRequest(HttpRequest request) async {
    final res = request.response;
    res.headers.set('Cache-Control', 'no-store');
    res.headers.set('X-Content-Type-Options', 'nosniff');

    try {
      if (request.method == 'POST' && request.uri.path == '/callback') {
        final isForm = request.headers.contentType?.mimeType.toLowerCase() ==
            'application/x-www-form-urlencoded';
        final rawBody = await utf8.decoder.bind(request).join();
        if (rawBody.length > 32768) {
          await writeCallbackResponse(
            res,
            statusCode: HttpStatus.requestEntityTooLarge,
            isForm: isForm,
            title: 'Verification Error',
            message: 'Payload too large.',
            success: false,
          );
          return;
        }

        final fields = _parseCallbackBody(request, rawBody);
        final state = fields['state'] ?? '';
        final idToken = (fields['idToken'] ?? '').trim();

        if (!_constantTimeEquals(state, expectedState)) {
          await writeCallbackResponse(
            res,
            statusCode: HttpStatus.forbidden,
            isForm: isForm,
            title: 'Verification Rejected',
            message: 'Invalid verification state. Please try again from the desktop app.',
            success: false,
          );
          return;
        }

        if (!_looksLikeJwt(idToken)) {
          await writeCallbackResponse(
            res,
            statusCode: HttpStatus.badRequest,
            isForm: isForm,
            title: 'Verification Error',
            message: 'Invalid Firebase ID token.',
            success: false,
          );
          return;
        }

        await writeCallbackResponse(
          res,
          statusCode: HttpStatus.ok,
          isForm: isForm,
          title: 'Verification Complete',
          message:
              'You can close this browser tab and return to the Rupayan SiteSync desktop app.',
          success: true,
        );

        await closeServers();
        if (!completer.isCompleted) {
          completer.complete(idToken);
        }
        return;
      }

      if (request.method == 'POST' && request.uri.path == '/cancel') {
        final rawBody = await utf8.decoder.bind(request).join();
        final fields = rawBody.isNotEmpty
            ? _parseCallbackBody(request, rawBody)
            : <String, String>{};
        final state = fields['state'] ?? '';
        if (!_constantTimeEquals(state, expectedState)) {
          res.statusCode = HttpStatus.forbidden;
          await res.close();
          return;
        }
        res.statusCode = HttpStatus.ok;
        await res.close();
        await cancel();
        return;
      }

      res.statusCode = HttpStatus.notFound;
      await res.close();
    } catch (_) {
      try {
        res.statusCode = HttpStatus.badRequest;
        await res.close();
      } catch (_) {}
    }
  }

  v4Server.listen(handleRequest, onError: (_) {});
  v6Server?.listen(handleRequest, onError: (_) {});

  final authUri = Uri.parse(kDesktopOtpPageUrl).replace(
    queryParameters: {
      'port': v4Server.port.toString(),
      'state': expectedState,
      'phone': phoneNumber,
      'mode': mode,
    },
  );

  return DesktopPhoneAuthSession(
    authUri: authUri,
    idTokenFuture: completer.future,
    cancel: cancel,
  );
}
