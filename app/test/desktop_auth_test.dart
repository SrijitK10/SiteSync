import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app/l10n/app_localizations.dart';
import 'package:app/screens/login_screen.dart';
import 'package:app/services/api_client.dart';
import 'package:app/services/desktop_phone_auth_service.dart';
import 'package:app/state/auth_provider.dart';
import 'package:app/theme/app_theme.dart';

class _UnauthNotifier extends AuthNotifier {
  @override
  AuthState build() => AuthState(isAuthenticated: false, currentUser: null);
}

class _RealHttpOverrides extends HttpOverrides {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
  });

  group('resolveApiBaseUrl', () {
    test('returns production Vercel URL when local backend is disabled', () {
      expect(
        resolveApiBaseUrl(
          useLocalOverride: false,
          isWeb: false,
          platform: TargetPlatform.windows,
        ),
        kProductionBackendUrl,
      );
      expect(
        resolveApiBaseUrl(
          useLocalOverride: false,
          isWeb: false,
          platform: TargetPlatform.macOS,
        ),
        kProductionBackendUrl,
      );
    });

    test('returns loopback URL when local backend is enabled', () {
      expect(
        resolveApiBaseUrl(
          useLocalOverride: true,
          isWeb: false,
          platform: TargetPlatform.windows,
        ),
        'http://127.0.0.1:3000',
      );
      expect(
        resolveApiBaseUrl(
          useLocalOverride: true,
          isWeb: false,
          platform: TargetPlatform.android,
        ),
        'http://localhost:3000',
      );
    });
  });

  group('DesktopPhoneAuthService', () {
    test('uses HTTPS hosted verification page and resolves form callback',
        () async {
      await HttpOverrides.runWithHttpOverrides(() async {
        final session = await DesktopPhoneAuthService.startPhoneVerification(
          phoneNumber: '+919876543210',
          mode: 'login',
        );

        final client = HttpClient();
        try {
          expect(session.authUri.scheme, 'https');
          expect(session.authUri.host, 'sitesync-1vv.pages.dev');
          expect(session.authUri.path, '/desktop-otp.html');

          final port = int.parse(session.authUri.queryParameters['port']!);
          final state = session.authUri.queryParameters['state']!;
          final callbackUri =
              Uri.parse('http://127.0.0.1:$port/callback');

          // 1. Rejects wrong state
          final badStateReq = await client.postUrl(callbackUri);
          badStateReq.headers.contentType = ContentType.json;
          badStateReq.write(
            jsonEncode({'state': 'wrong-state', 'idToken': 'a.b.c'}),
          );
          final badStateRes = await badStateReq.close();
          expect(badStateRes.statusCode, HttpStatus.forbidden);

          // 2. Rejects malformed JWT
          final badJwtReq = await client.postUrl(callbackUri);
          badJwtReq.headers.contentType = ContentType.json;
          badJwtReq.write(
            jsonEncode({'state': state, 'idToken': 'not-a-jwt'}),
          );
          final badJwtRes = await badJwtReq.close();
          expect(badJwtRes.statusCode, HttpStatus.badRequest);

          // 3. Accepts form-urlencoded POST from hosted desktop-otp.html
          final okReq = await client.postUrl(callbackUri);
          okReq.headers.contentType = ContentType(
            'application',
            'x-www-form-urlencoded',
            charset: 'utf-8',
          );
          okReq.write(
            Uri(
              queryParameters: {
                'state': state,
                'idToken': 'header.payload.signature',
              },
            ).query,
          );
          final okRes = await okReq.close();
          expect(okRes.statusCode, HttpStatus.ok);
          final html = await utf8.decoder.bind(okRes).join();
          expect(html, contains('Verification Complete'));

          final token = await session.idTokenFuture;
          expect(token, 'header.payload.signature');
        } finally {
          client.close(force: true);
          await session.cancel();
        }
      }, _RealHttpOverrides());
    });

    test('completes with DesktopPhoneAuthCancelledException on cancel',
        () async {
      final session = await DesktopPhoneAuthService.startPhoneVerification(
        phoneNumber: '+919876543210',
      );
      final future = session.idTokenFuture;
      await session.cancel();
      await expectLater(
        future,
        throwsA(isA<DesktopPhoneAuthCancelledException>()),
      );
    });
  });

  testWidgets('Desktop LoginScreen switches between Email and Mobile OTP',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(() => _UnauthNotifier()),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const LoginScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Email & Password'), findsOneWidget);
    expect(find.text('Mobile & OTP'), findsOneWidget);
    expect(find.text('Email Address'), findsOneWidget);
    expect(find.text('Forgot Password?'), findsOneWidget);

    await tester.tap(find.text('Mobile & OTP'));
    await tester.pumpAndSettle();

    expect(find.text('Mobile Number'), findsOneWidget);
    expect(find.text('Send Code'), findsOneWidget);
    expect(find.text('Email Address'), findsNothing);
  });
}
