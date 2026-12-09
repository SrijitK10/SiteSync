import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../firebase_options.dart';
import 'desktop_phone_auth_types.dart';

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

  final htmlBody = _buildAuthHtml();

  Future<void> handleRequest(HttpRequest request) async {
    final res = request.response;
    res.headers.set('Cache-Control', 'no-store');
    res.headers.set('X-Content-Type-Options', 'nosniff');

    try {
      if (request.method == 'GET' && request.uri.path == '/') {
        res.statusCode = HttpStatus.ok;
        res.headers.contentType = ContentType.html;
        res.write(htmlBody);
        await res.close();
        return;
      }

      if (request.method == 'POST' && request.uri.path == '/callback') {
        final rawBody = await utf8.decoder.bind(request).join();
        if (rawBody.length > 32768) {
          res.statusCode = HttpStatus.requestEntityTooLarge;
          res.headers.contentType = ContentType.json;
          res.write(jsonEncode({'error': 'Payload too large'}));
          await res.close();
          return;
        }

        final decoded = jsonDecode(rawBody);
        if (decoded is! Map) {
          res.statusCode = HttpStatus.badRequest;
          res.headers.contentType = ContentType.json;
          res.write(jsonEncode({'error': 'Invalid request body'}));
          await res.close();
          return;
        }

        final state = decoded['state']?.toString() ?? '';
        final idToken = decoded['idToken']?.toString().trim() ?? '';

        if (!_constantTimeEquals(state, expectedState)) {
          res.statusCode = HttpStatus.forbidden;
          res.headers.contentType = ContentType.json;
          res.write(jsonEncode({'error': 'Invalid verification state'}));
          await res.close();
          return;
        }

        if (!_looksLikeJwt(idToken)) {
          res.statusCode = HttpStatus.badRequest;
          res.headers.contentType = ContentType.json;
          res.write(jsonEncode({'error': 'Invalid Firebase ID token'}));
          await res.close();
          return;
        }

        res.statusCode = HttpStatus.ok;
        res.headers.contentType = ContentType.json;
        res.write(jsonEncode({'ok': true}));
        await res.close();

        await closeServers();
        if (!completer.isCompleted) {
          completer.complete(idToken);
        }
        return;
      }

      if (request.method == 'POST' && request.uri.path == '/cancel') {
        final rawBody = await utf8.decoder.bind(request).join();
        final decoded = rawBody.isNotEmpty ? jsonDecode(rawBody) : null;
        final state =
            decoded is Map ? (decoded['state']?.toString() ?? '') : '';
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

  final authUri = Uri(
    scheme: 'http',
    host: 'localhost',
    port: v4Server.port,
    path: '/',
    queryParameters: {
      'phone': phoneNumber,
      'state': expectedState,
      'mode': mode,
    },
  );

  return DesktopPhoneAuthSession(
    authUri: authUri,
    idTokenFuture: completer.future,
    cancel: cancel,
  );
}

String _buildAuthHtml() {
  final web = DefaultFirebaseOptions.web;
  final firebaseConfigJson = jsonEncode({
    'apiKey': web.apiKey,
    'authDomain': web.authDomain,
    'projectId': web.projectId,
    'storageBucket': web.storageBucket,
    'messagingSenderId': web.messagingSenderId,
    'appId': web.appId,
  });

  return '''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Rupayan SiteSync — Mobile OTP Verification</title>
  <style>
    :root {
      color-scheme: light dark;
      --bg: #f1f5f9;
      --card: #ffffff;
      --border: #e2e8f0;
      --text: #0f172a;
      --muted: #475569;
      --primary: #1e3a8a;
      --primary-hover: #1e40af;
      --danger: #dc2626;
      --danger-bg: #fef2f2;
      --success: #15803d;
      --success-bg: #f0fdf4;
    }
    @media (prefers-color-scheme: dark) {
      :root {
        --bg: #0b1324;
        --card: #111c33;
        --border: #233252;
        --text: #f8fafc;
        --muted: #94a3b8;
        --primary: #3b82f6;
        --primary-hover: #2563eb;
        --danger: #f87171;
        --danger-bg: rgba(220, 38, 38, 0.14);
        --success: #4ade80;
        --success-bg: rgba(21, 128, 61, 0.16);
      }
    }
    * { box-sizing: border-box; }
    body {
      margin: 0;
      min-height: 100vh;
      display: flex;
      align-items: center;
      justify-content: center;
      padding: 24px;
      background: var(--bg);
      color: var(--text);
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
    }
    .card {
      width: 100%;
      max-width: 440px;
      background: var(--card);
      border: 1px solid var(--border);
      border-radius: 16px;
      padding: 28px;
      box-shadow: 0 12px 32px rgba(15, 23, 42, 0.08);
    }
    .badge {
      display: inline-block;
      font-size: 12px;
      font-weight: 700;
      letter-spacing: 0.04em;
      text-transform: uppercase;
      color: var(--primary);
      margin-bottom: 8px;
    }
    h1 {
      margin: 0 0 6px;
      font-size: 22px;
      font-weight: 700;
    }
    p.subtitle {
      margin: 0 0 20px;
      font-size: 14px;
      line-height: 1.5;
      color: var(--muted);
    }
    label {
      display: block;
      font-size: 13px;
      font-weight: 600;
      margin-bottom: 6px;
    }
    input {
      width: 100%;
      padding: 12px 14px;
      border-radius: 10px;
      border: 1px solid var(--border);
      background: transparent;
      color: var(--text);
      font-size: 16px;
      outline: none;
    }
    input:focus {
      border-color: var(--primary);
      box-shadow: 0 0 0 3px rgba(59, 130, 246, 0.18);
    }
    input.otp {
      text-align: center;
      letter-spacing: 8px;
      font-size: 22px;
      font-weight: 700;
    }
    .btn {
      width: 100%;
      margin-top: 16px;
      padding: 12px 16px;
      border: none;
      border-radius: 10px;
      background: var(--primary);
      color: #ffffff;
      font-size: 15px;
      font-weight: 600;
      cursor: pointer;
    }
    .btn:hover:not(:disabled) { background: var(--primary-hover); }
    .btn:disabled { opacity: 0.6; cursor: not-allowed; }
    .btn-row {
      display: flex;
      gap: 10px;
      margin-top: 12px;
    }
    .btn-ghost {
      flex: 1;
      padding: 10px 12px;
      border-radius: 10px;
      border: 1px solid var(--border);
      background: transparent;
      color: var(--text);
      font-size: 13px;
      font-weight: 600;
      cursor: pointer;
    }
    .btn-ghost:disabled { opacity: 0.5; cursor: not-allowed; }
    .alert {
      margin-top: 14px;
      padding: 10px 12px;
      border-radius: 10px;
      font-size: 13px;
      line-height: 1.45;
      display: none;
    }
    .alert.error {
      display: block;
      color: var(--danger);
      background: var(--danger-bg);
    }
    .alert.success {
      display: block;
      color: var(--success);
      background: var(--success-bg);
    }
    #recaptcha-wrap {
      margin-top: 16px;
      display: flex;
      justify-content: center;
      min-height: 78px;
    }
    .hidden { display: none !important; }
    .footer-note {
      margin-top: 18px;
      font-size: 11px;
      color: var(--muted);
      text-align: center;
      line-height: 1.4;
    }
  </style>
  <script src="https://www.gstatic.com/firebasejs/10.14.1/firebase-app-compat.js"></script>
  <script src="https://www.gstatic.com/firebasejs/10.14.1/firebase-auth-compat.js"></script>
</head>
<body>
  <main class="card">
    <div class="badge">Rupayan SiteSync</div>
    <h1 id="title">Verify Mobile Number</h1>
    <p class="subtitle" id="subtitle">Complete the security check below to receive a 6-digit SMS code.</p>

    <section id="step-phone">
      <label for="phone-input">Mobile Number</label>
      <input id="phone-input" type="tel" autocomplete="tel" placeholder="+919876543210" />
      <div id="recaptcha-wrap">
        <div id="recaptcha-container"></div>
      </div>
      <button id="send-btn" class="btn" type="button">Send Verification Code</button>
    </section>

    <section id="step-otp" class="hidden">
      <label for="otp-input">6-Digit Code</label>
      <input id="otp-input" class="otp" type="text" inputmode="numeric" autocomplete="one-time-code" maxlength="6" placeholder="••••••" />
      <button id="verify-btn" class="btn" type="button">Verify &amp; Continue</button>
      <div class="btn-row">
        <button id="change-btn" class="btn-ghost" type="button">Change Number</button>
        <button id="resend-btn" class="btn-ghost" type="button">Resend Code</button>
      </div>
    </section>

    <section id="step-done" class="hidden">
      <div class="alert success" style="display:block; margin-top:0;">
        Verification complete! You can close this browser tab and return to the Rupayan SiteSync desktop app.
      </div>
    </section>

    <div id="status-box" class="alert"></div>
    <p class="footer-note">Protected by reCAPTCHA. Google Privacy Policy and Terms apply.</p>
  </main>

  <script>
    (function () {
      const firebaseConfig = $firebaseConfigJson;
      const params = new URLSearchParams(window.location.search);
      const state = params.get('state') || '';
      const mode = params.get('mode') || 'login';
      const initialPhone = (params.get('phone') || '').trim();

      const titleEl = document.getElementById('title');
      const subtitleEl = document.getElementById('subtitle');
      const stepPhone = document.getElementById('step-phone');
      const stepOtp = document.getElementById('step-otp');
      const stepDone = document.getElementById('step-done');
      const phoneInput = document.getElementById('phone-input');
      const otpInput = document.getElementById('otp-input');
      const sendBtn = document.getElementById('send-btn');
      const verifyBtn = document.getElementById('verify-btn');
      const changeBtn = document.getElementById('change-btn');
      const resendBtn = document.getElementById('resend-btn');
      const statusBox = document.getElementById('status-box');

      if (mode === 'reset') {
        titleEl.textContent = 'Reset Password via Mobile OTP';
      } else if (mode === 'signup') {
        titleEl.textContent = 'Create Account via Mobile OTP';
      }

      if (initialPhone) {
        phoneInput.value = initialPhone;
      }

      function showError(msg) {
        statusBox.className = 'alert error';
        statusBox.textContent = msg;
      }

      function clearStatus() {
        statusBox.className = 'alert';
        statusBox.textContent = '';
      }

      function formatPhone(raw) {
        const cleaned = raw.trim().replace(/[\\s\\-()]/g, '');
        if (!cleaned) return '';
        if (cleaned.startsWith('+')) return cleaned;
        if (/^\\d{10}\$/.test(cleaned)) return '+91' + cleaned;
        return '+' + cleaned;
      }

      function friendlyFirebaseError(err) {
        const code = (err && err.code) || '';
        switch (code) {
          case 'auth/invalid-phone-number':
            return 'That phone number does not look valid. Include country code (e.g. +91...).';
          case 'auth/too-many-requests':
            return 'Too many attempts. Please wait a bit before trying again.';
          case 'auth/invalid-verification-code':
            return 'That 6-digit code is incorrect. Please check and try again.';
          case 'auth/code-expired':
          case 'auth/session-expired':
            return 'The verification code has expired. Please request a new one.';
          case 'auth/quota-exceeded':
            return 'SMS quota exceeded. Please try again later.';
          case 'auth/network-request-failed':
            return 'Network error while reaching Firebase. Check your internet connection.';
          default:
            return (err && err.message) || 'Verification failed. Please try again.';
        }
      }

      if (typeof firebase === 'undefined' || !firebase.auth) {
        showError('Unable to load Firebase verification scripts. Check your internet connection and reload this page.');
        sendBtn.disabled = true;
        return;
      }

      firebase.initializeApp(firebaseConfig);
      const auth = firebase.auth();

      let confirmationResult = null;
      let recaptchaReady = false;
      let sending = false;
      let resendTimer = null;
      let resendSeconds = 0;

      function startResendCountdown() {
        if (resendTimer) clearInterval(resendTimer);
        resendSeconds = 30;
        resendBtn.disabled = true;
        resendBtn.textContent = 'Resend in ' + resendSeconds + 's';
        resendTimer = setInterval(function () {
          resendSeconds -= 1;
          if (resendSeconds <= 0) {
            clearInterval(resendTimer);
            resendTimer = null;
            resendBtn.disabled = false;
            resendBtn.textContent = 'Resend Code';
          } else {
            resendBtn.textContent = 'Resend in ' + resendSeconds + 's';
          }
        }, 1000);
      }

      function mountRecaptcha() {
        const wrap = document.getElementById('recaptcha-wrap');
        const container = document.createElement('div');
        container.id = 'recaptcha-container';
        wrap.replaceChildren(container);
        recaptchaReady = false;
        if (window.recaptchaVerifier) {
          try { window.recaptchaVerifier.clear(); } catch (_) {}
        }
        window.recaptchaVerifier = new firebase.auth.RecaptchaVerifier('recaptcha-container', {
          size: 'normal',
          callback: function () {
            recaptchaReady = true;
            clearStatus();
            if (phoneInput.value.trim()) {
              sendCode();
            }
          },
          'expired-callback': function () {
            recaptchaReady = false;
            showError('Security check expired. Please tick the checkbox again.');
          }
        });
        window.recaptchaVerifier.render().catch(function (err) {
          showError(friendlyFirebaseError(err));
        });
      }

      async function sendCode() {
        if (sending) return;
        clearStatus();
        const formatted = formatPhone(phoneInput.value);
        if (!/^\\+\\d{10,15}\$/.test(formatted)) {
          showError('Enter a valid 10-digit mobile number.');
          return;
        }
        if (!recaptchaReady || !window.recaptchaVerifier) {
          showError('Please complete the "I\\'m not a robot" check first.');
          return;
        }

        sending = true;
        sendBtn.disabled = true;
        sendBtn.textContent = 'Sending code...';

        try {
          confirmationResult = await auth.signInWithPhoneNumber(formatted, window.recaptchaVerifier);
          stepPhone.classList.add('hidden');
          stepOtp.classList.remove('hidden');
          subtitleEl.textContent = 'Enter the 6-digit code sent to ' + formatted;
          otpInput.value = '';
          otpInput.focus();
          startResendCountdown();
        } catch (err) {
          showError(friendlyFirebaseError(err));
          mountRecaptcha();
        } finally {
          sending = false;
          sendBtn.disabled = false;
          sendBtn.textContent = 'Send Verification Code';
        }
      }

      async function verifyCode() {
        clearStatus();
        const code = otpInput.value.trim();
        if (!/^\\d{6}\$/.test(code)) {
          showError('Enter the 6-digit verification code.');
          return;
        }
        if (!confirmationResult) {
          showError('Verification session expired. Please request a new code.');
          return;
        }

        verifyBtn.disabled = true;
        verifyBtn.textContent = 'Verifying...';

        try {
          const cred = await confirmationResult.confirm(code);
          const idToken = await cred.user.getIdToken();
          await auth.signOut().catch(function () {});

          const resp = await fetch('/callback', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ state: state, idToken: idToken })
          });

          if (!resp.ok) {
            throw new Error('Desktop app did not accept the verification response. Please try again.');
          }

          stepOtp.classList.add('hidden');
          stepDone.classList.remove('hidden');
          subtitleEl.textContent = 'You are now verified.';
          setTimeout(function () { window.close(); }, 600);
        } catch (err) {
          showError(friendlyFirebaseError(err));
          verifyBtn.disabled = false;
          verifyBtn.textContent = 'Verify & Continue';
        }
      }

      sendBtn.addEventListener('click', sendCode);
      verifyBtn.addEventListener('click', verifyCode);
      otpInput.addEventListener('keydown', function (e) {
        if (e.key === 'Enter') verifyCode();
      });
      phoneInput.addEventListener('keydown', function (e) {
        if (e.key === 'Enter') sendCode();
      });
      changeBtn.addEventListener('click', function () {
        clearStatus();
        stepOtp.classList.add('hidden');
        stepPhone.classList.remove('hidden');
        subtitleEl.textContent = 'Complete the security check below to receive a 6-digit SMS code.';
        mountRecaptcha();
      });
      resendBtn.addEventListener('click', function () {
        if (resendSeconds > 0) return;
        clearStatus();
        stepOtp.classList.add('hidden');
        stepPhone.classList.remove('hidden');
        subtitleEl.textContent = 'Complete the security check again to resend the 6-digit SMS code.';
        mountRecaptcha();
      });

      mountRecaptcha();
    })();
  </script>
</body>
</html>
''';
}
