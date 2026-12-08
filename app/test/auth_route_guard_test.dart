import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app/l10n/app_localizations.dart';
import 'package:app/main.dart';
import 'package:app/models/user_role.dart';
import 'package:app/screens/admin_console_screen.dart';
import 'package:app/screens/dashboard_screen.dart';
import 'package:app/screens/login_screen.dart';
import 'package:app/screens/projects_screen.dart';
import 'package:app/screens/settings_screen.dart';
import 'package:app/services/api_client.dart';
import 'package:app/state/auth_provider.dart';

class _TestAuthNotifier extends AuthNotifier {
  final AuthState _initial;
  _TestAuthNotifier(this._initial);

  @override
  AuthState build() => _initial;
}

class _StubAdapter implements HttpClientAdapter {
  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path == '/notifications/my') {
      return ResponseBody.fromString(
        jsonEncode({'notifications': [], 'unreadCount': 0}),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    return ResponseBody.fromString(
      jsonEncode([]),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late HttpClientAdapter originalAdapter;

  setUp(() {
    originalAdapter = apiClient.httpClientAdapter;
    apiClient.httpClientAdapter = _StubAdapter();
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    apiClient.httpClientAdapter = originalAdapter;
  });

  Future<ProviderContainer> pumpWithRoute(
    WidgetTester tester, {
    required AuthState authState,
    required String targetRoute,
  }) async {
    final container = ProviderContainer(
      overrides: [
        authProvider.overrideWith(() => _TestAuthNotifier(authState)),
      ],
    );
    addTearDown(container.dispose);

    final router = container.read(routerProvider);
    router.go(targetRoute);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('unauthenticated user opening any protected link goes directly to LoginScreen',
      (tester) async {
    final protectedLinks = [
      '/projects',
      '/projects/proj-123',
      '/dashboard',
      '/my-tasks',
      '/assistant',
      '/settings',
      '/users',
      '/super-admin',
      '/unknown-page',
    ];

    for (final link in protectedLinks) {
      await pumpWithRoute(
        tester,
        authState: AuthState(isAuthenticated: false, currentUser: null),
        targetRoute: link,
      );

      expect(find.byType(LoginScreen), findsOneWidget, reason: 'Failed for $link');
      expect(find.byType(ProjectsScreen), findsNothing);
      expect(find.byType(DashboardScreen), findsNothing);
      expect(find.byType(SettingsScreen), findsNothing);
      expect(find.byType(AdminConsoleScreen), findsNothing);
    }
  });

  testWidgets('authenticated admin can access protected routes directly',
      (tester) async {
    final admin = User(id: 'u1', name: 'Admin', role: UserRole.admin);
    final auth = AuthState(isAuthenticated: true, currentUser: admin);

    await pumpWithRoute(tester, authState: auth, targetRoute: '/settings');
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);

    await pumpWithRoute(tester, authState: auth, targetRoute: '/login');
    expect(find.byType(ProjectsScreen), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
  });

  testWidgets('authenticated viewer cannot open admin/dashboard routes',
      (tester) async {
    final viewer = User(id: 'u2', name: 'Viewer', role: UserRole.viewer);
    final auth = AuthState(isAuthenticated: true, currentUser: viewer);

    for (final restricted in ['/dashboard', '/users', '/super-admin']) {
      await pumpWithRoute(tester, authState: auth, targetRoute: restricted);
      expect(find.byType(ProjectsScreen), findsOneWidget,
          reason: 'Viewer should be redirected from $restricted');
      expect(find.byType(DashboardScreen), findsNothing);
      expect(find.byType(AdminConsoleScreen), findsNothing);
    }
  });
}
