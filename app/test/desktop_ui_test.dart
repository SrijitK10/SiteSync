import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app/l10n/app_localizations.dart';
import 'package:app/main.dart';
import 'package:app/models/user_role.dart';
import 'package:app/screens/dashboard_screen.dart';
import 'package:app/screens/main_shell_screen.dart';
import 'package:app/screens/project_dashboard_screen.dart';
import 'package:app/services/api_client.dart';
import 'package:app/state/auth_provider.dart';
import 'package:app/theme/app_motion.dart';
import 'package:app/theme/app_theme.dart';
import 'package:app/widgets/app_card.dart';
import 'package:app/widgets/desktop_sidebar.dart';

class _StubAuthNotifier extends AuthNotifier {
  final AuthState _initial;
  _StubAuthNotifier(this._initial);

  @override
  AuthState build() => _initial;
}

class _DesktopStubAdapter implements HttpClientAdapter {
  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path == '/projects') {
      return _json([
        {
          'id': 'p1',
          'name': 'Sunrise Residency',
          'location': 'Kolkata',
          'status': 'active',
          'accent_color': '#1E3A8A',
        },
        {
          'id': 'p2',
          'name': 'Riverview Enclave',
          'location': 'Howrah',
          'status': 'active',
          'accent_color': '#0F766E',
        },
      ]);
    }
    if (options.path == '/notifications/my') {
      return _json({'notifications': [], 'unreadCount': 0});
    }
    if (options.path == '/dashboard/control-tower') {
      return _json({
        'summary': {
          'total_active_sites': 2,
          'total_workers_today': 42,
          'pending_approvals_count': 0,
        },
        'projects': [
          {
            'project_id': 'p1',
            'project_name': 'Sunrise Residency',
            'location': 'Kolkata',
            'accent_color': '#1E3A8A',
            'total_tasks': 10,
            'completed_tasks': 6,
          },
        ],
        'approval_inbox': [],
        'milestone_calendar': [],
      });
    }
    return _json([]);
  }

  ResponseBody _json(Object payload) {
    return ResponseBody.fromString(
      jsonEncode(payload),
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
    GoogleFonts.config.allowRuntimeFetching = false;
    originalAdapter = apiClient.httpClientAdapter;
    apiClient.httpClientAdapter = _DesktopStubAdapter();
    SharedPreferences.setMockInitialValues({'jwt': 'test-token'});
  });

  tearDown(() {
    apiClient.httpClientAdapter = originalAdapter;
  });

  testWidgets('Desktop shell shows persistent sidebar with admin and settings',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final admin = User(id: 'u1', name: 'Aarav Sen', role: UserRole.admin);
    final container = ProviderContainer(
      overrides: [
        authProvider.overrideWith(
          () => _StubAuthNotifier(
            AuthState(isAuthenticated: true, currentUser: admin),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    final router = container.read(routerProvider);
    router.go('/projects');

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: AppTheme.lightTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(MainShellScreen), findsOneWidget);
    expect(find.byType(DesktopSidebar), findsOneWidget);
    expect(find.text('SiteSync'), findsOneWidget);
    expect(find.text('Admin Console'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Aarav Sen'), findsOneWidget);
  });

  testWidgets('Project workspace renders desktop sidebar and breadcrumb switcher',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final admin = User(id: 'u1', name: 'Aarav Sen', role: UserRole.admin);
    final container = ProviderContainer(
      overrides: [
        authProvider.overrideWith(
          () => _StubAuthNotifier(
            AuthState(isAuthenticated: true, currentUser: admin),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    final router = container.read(routerProvider);
    router.go('/projects/p1');

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: AppTheme.lightTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ProjectDashboardScreen), findsOneWidget);
    expect(find.byType(DesktopSidebar), findsOneWidget);
    expect(find.text('Sunrise Residency'), findsWidgets);
  });

  testWidgets('Dashboard renders unified operational summary strip on desktop',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final admin = User(id: 'u1', name: 'Aarav Sen', role: UserRole.admin);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(
            () => _StubAuthNotifier(
              AuthState(isAuthenticated: true, currentUser: admin),
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const DashboardScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('42'), findsOneWidget);
    expect(find.text('Sunrise Residency'), findsOneWidget);
    expect(find.byType(AppCard), findsWidgets);
  });

  testWidgets('SmoothExpandable and AppCard respect reduced motion and taps',
      (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Column(
              children: [
                AppCard(
                  accentBandColor: const Color(0xFF1E3A8A),
                  onTap: () => tapped = true,
                  child: const Text('Site Card'),
                ),
                const SmoothExpandable(
                  expanded: true,
                  child: Text('Expanded Content'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('Site Card'), findsOneWidget);
    expect(find.text('Expanded Content'), findsOneWidget);
    await tester.tap(find.text('Site Card'));
    expect(tapped, isTrue);
  });
}
