import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app/l10n/app_localizations.dart';
import 'package:app/models/user_role.dart';
import 'package:app/screens/projects_screen.dart';
import 'package:app/services/api_client.dart';
import 'package:app/state/auth_provider.dart';
import 'package:app/state/projects_provider.dart';

class _FakeAuthNotifier extends AuthNotifier {
  final AuthState _initial;
  _FakeAuthNotifier(this._initial);

  @override
  AuthState build() => _initial;
}

class _StubHttpAdapter implements HttpClientAdapter {
  _StubHttpAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return handler(options);
  }
}

ResponseBody _jsonResponse(Object data, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(data),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late HttpClientAdapter originalAdapter;

  setUp(() {
    originalAdapter = apiClient.httpClientAdapter;
    SharedPreferences.setMockInitialValues({'jwt': 'test-token'});
  });

  tearDown(() {
    apiClient.httpClientAdapter = originalAdapter;
  });

  ProviderContainer createContainer({String userId = 'admin-1'}) {
    final user = User(
      id: userId,
      name: 'Admin User',
      role: UserRole.admin,
    );
    return ProviderContainer(
      overrides: [
        authProvider.overrideWith(
          () => _FakeAuthNotifier(
            AuthState(isAuthenticated: true, currentUser: user),
          ),
        ),
      ],
    );
  }

  test('loads both active and archived projects with status=all', () async {
    String? requestedStatus;
    apiClient.httpClientAdapter = _StubHttpAdapter((options) async {
      if (options.path == '/projects') {
        requestedStatus = options.queryParameters['status']?.toString();
        return _jsonResponse([
          {'id': 'p1', 'name': 'Active Site', 'status': 'active'},
          {'id': 'p2', 'name': 'Old Site', 'status': 'archived'},
        ]);
      }
      return _jsonResponse({});
    });

    final container = createContainer();
    addTearDown(container.dispose);

    final all = await container.read(projectsProvider.future);
    final active = container.read(activeProjectsProvider).asData?.value;

    expect(requestedStatus, 'all');
    expect(all.length, 2);
    expect(active?.length, 1);
    expect(active?.first['id'], 'p1');
  });

  test('toggleArchive moves project to archived immediately before network completes', () async {
    final patchCompleter = Completer<void>();
    apiClient.httpClientAdapter = _StubHttpAdapter((options) async {
      if (options.path == '/projects' && options.method == 'GET') {
        return _jsonResponse([
          {'id': 'p1', 'name': 'Tower A', 'status': 'active'},
        ]);
      }
      if (options.path == '/projects/p1/archive' && options.method == 'PATCH') {
        await patchCompleter.future;
        return _jsonResponse({'id': 'p1', 'name': 'Tower A', 'status': 'archived'});
      }
      return _jsonResponse({});
    });

    final container = createContainer();
    addTearDown(container.dispose);
    await container.read(projectsProvider.future);

    // Trigger archive without awaiting network response yet.
    final archiveFuture =
        container.read(projectsProvider.notifier).toggleArchive('p1', true);

    // Immediately updated in memory: appears as archived and removed from active.
    final immediateAll = container.read(projectsProvider).asData?.value ?? [];
    final immediateActive =
        container.read(activeProjectsProvider).asData?.value ?? [];
    expect(immediateAll.length, 1);
    expect(immediateAll.first['status'], 'archived');
    expect(immediateActive, isEmpty);

    patchCompleter.complete();
    await archiveFuture;

    final settledAll = container.read(projectsProvider).asData?.value ?? [];
    expect(settledAll.first['status'], 'archived');
  });

  test('toggleArchive rolls back if server request fails', () async {
    apiClient.httpClientAdapter = _StubHttpAdapter((options) async {
      if (options.path == '/projects' && options.method == 'GET') {
        return _jsonResponse([
          {'id': 'p1', 'name': 'Tower A', 'status': 'active'},
        ]);
      }
      if (options.path == '/projects/p1/archive' && options.method == 'PATCH') {
        return _jsonResponse({'message': 'Server error'}, statusCode: 500);
      }
      return _jsonResponse({});
    });

    final container = createContainer();
    addTearDown(container.dispose);
    await container.read(projectsProvider.future);

    await expectLater(
      container.read(projectsProvider.notifier).toggleArchive('p1', true),
      throwsA(isA<DioException>()),
    );

    final all = container.read(projectsProvider).asData?.value ?? [];
    expect(all.first['status'], 'active');
  });

  test('upsertProject and removeProject update state immediately', () async {
    apiClient.httpClientAdapter = _StubHttpAdapter((options) async {
      if (options.path == '/projects' && options.method == 'GET') {
        return _jsonResponse([
          {'id': 'p1', 'name': 'Tower A', 'status': 'active'},
        ]);
      }
      return _jsonResponse({});
    });

    final container = createContainer();
    addTearDown(container.dispose);
    await container.read(projectsProvider.future);

    await container.read(projectsProvider.notifier).upsertProject({
      'id': 'p2',
      'name': 'Tower B',
      'status': 'active',
    });
    expect(
      container.read(projectsProvider).asData?.value.map((p) => p['id']),
      ['p2', 'p1'],
    );

    await container.read(projectsProvider.notifier).removeProject('p1');
    expect(
      container.read(projectsProvider).asData?.value.map((p) => p['id']),
      ['p2'],
    );
  });

  testWidgets('ProjectsScreen moves archived project to Archived tab immediately',
      (tester) async {
    apiClient.httpClientAdapter = _StubHttpAdapter((options) async {
      if (options.path == '/projects' && options.method == 'GET') {
        return _jsonResponse([
          {
            'id': 'p1',
            'name': 'Sunrise Residency',
            'location': 'Kolkata',
            'status': 'active',
            'accent_color': '#1E3A8A',
          },
        ]);
      }
      if (options.path == '/projects/p1/archive' && options.method == 'PATCH') {
        final body = options.data as Map;
        return _jsonResponse({
          'id': 'p1',
          'name': 'Sunrise Residency',
          'location': 'Kolkata',
          'status': body['archive'] == true ? 'archived' : 'active',
          'accent_color': '#1E3A8A',
        });
      }
      if (options.path == '/notifications/my') {
        return _jsonResponse({'notifications': [], 'unreadCount': 0});
      }
      return _jsonResponse([]);
    });

    final user = User(
      id: 'admin-1',
      name: 'Admin User',
      role: UserRole.admin,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(
            () => _FakeAuthNotifier(
              AuthState(isAuthenticated: true, currentUser: user),
            ),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const ProjectsScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Sunrise Residency'), findsOneWidget);
    expect(find.text('Active (1)'), findsOneWidget);
    expect(find.text('Archived (0)'), findsOneWidget);

    // Open project card menu and tap Archive Project
    await tester.tap(
      find.descendant(
        of: find.byType(GridView),
        matching: find.byIcon(Icons.more_vert),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive Project'));
    await tester.pumpAndSettle();

    // Active tab now has 0 and Archived tab immediately shows 1
    expect(find.text('Active (0)'), findsOneWidget);
    expect(find.text('Archived (1)'), findsOneWidget);
    expect(find.text('Sunrise Residency'), findsNothing);

    // Switch to Archived tab — archived project is present!
    await tester.tap(find.text('Archived (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Sunrise Residency'), findsOneWidget);

    // Restore from Archived tab — moves right back to Active tab!
    await tester.tap(
      find.descendant(
        of: find.byType(GridView),
        matching: find.byIcon(Icons.more_vert),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore to Active'));
    await tester.pumpAndSettle();

    expect(find.text('Active (1)'), findsOneWidget);
    expect(find.text('Archived (0)'), findsOneWidget);
    expect(find.text('Sunrise Residency'), findsNothing);

    await tester.tap(find.text('Active (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Sunrise Residency'), findsOneWidget);
  });
}
