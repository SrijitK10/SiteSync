import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app/l10n/app_localizations.dart';
import 'package:app/models/user_role.dart';
import 'package:app/screens/flat_tasks_screen.dart';
import 'package:app/screens/my_tasks_screen.dart';
import 'package:app/screens/tasks_tab.dart';
import 'package:app/services/api_client.dart';
import 'package:app/state/auth_provider.dart';
import 'package:app/state/sync_queue_provider.dart';
import 'package:app/theme/app_theme.dart';
import 'package:app/widgets/task_detail_sheet.dart';
import 'package:app/widgets/task_form_sheet.dart';

class _StubAuthNotifier extends AuthNotifier {
  final AuthState _initial;
  _StubAuthNotifier(this._initial);

  @override
  AuthState build() => _initial;
}

class _TasksTestAdapter implements HttpClientAdapter {
  List<Map<String, dynamic>> tasks = [
    {
      'id': 't1',
      'title': 'Pour Slab Concrete',
      'status': 'todo',
      'project_id': 'p1',
      'project': {'id': 'p1', 'name': 'Sunrise Residency'},
      'flat_id': 'f1',
      'flat': {'id': 'f1', 'flat_number': '101', 'area_type': 'flat'},
      'milestone_name': 'Structure',
      'subtasks': [],
      'notes': [],
    },
    {
      'id': 't2',
      'title': 'Lay Electrical Conduits',
      'status': 'in_progress',
      'project_id': 'p1',
      'project': {'id': 'p1', 'name': 'Sunrise Residency'},
      'flat_id': 'f1',
      'flat': {'id': 'f1', 'flat_number': '101', 'area_type': 'flat'},
      'milestone_name': 'Structure',
      'subtasks': [],
      'notes': [],
    },
    {
      'id': 't3',
      'title': 'Plaster Bedroom Walls',
      'status': 'todo',
      'project_id': 'p1',
      'project': {'id': 'p1', 'name': 'Sunrise Residency'},
      'flat_id': 'f1',
      'flat': {'id': 'f1', 'flat_number': '101', 'area_type': 'flat'},
      'milestone_name': 'Structure',
      'subtasks': [],
      'notes': [],
    },
  ];

  final List<String> deletedSingleIds = [];
  final List<List<String>> batchDeletedCalls = [];

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.path;

    if (path.startsWith('/tasks/batch-delete') && options.method == 'POST') {
      final data = options.data as Map?;
      final ids = ((data?['taskIds'] as List?) ?? [])
          .map((e) => e.toString())
          .toList();
      batchDeletedCalls.add(ids);
      tasks.removeWhere((t) => ids.contains(t['id']));
      return _json({'deletedCount': ids.length});
    }

    if (path.startsWith('/tasks/') && options.method == 'DELETE') {
      final id = path.replaceFirst('/tasks/', '');
      deletedSingleIds.add(id);
      tasks.removeWhere((t) => t['id'] == id);
      return _json({'ok': true});
    }

    if (path.startsWith('/tasks/my-assigned')) {
      return _json(tasks);
    }

    if (path.startsWith('/tasks/') && path.endsWith('/attachments')) {
      return _json([]);
    }

    if (path == '/tasks/t1' && options.method == 'GET') {
      final match = tasks.where((t) => t['id'] == 't1').toList();
      return _json(match.isNotEmpty ? match.first : tasks.first);
    }

    if (path.startsWith('/tasks')) {
      return _json(tasks);
    }

    if (path.startsWith('/flats')) {
      return _json([
        {'id': 'f1', 'flat_number': '101', 'area_type': 'flat'},
      ]);
    }

    if (path.startsWith('/milestones')) {
      return _json([
        {'id': 'm1', 'title': 'Structure', 'status': 'pending'},
      ]);
    }

    if (path.startsWith('/projects')) {
      return _json([
        {
          'id': 'p1',
          'name': 'Sunrise Residency',
          'location': 'Kolkata',
          'status': 'active',
        },
      ]);
    }

    if (path.startsWith('/materials/requests')) {
      return _json([]);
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

Widget _wrapWithProviders(
  Widget child, {
  required UserRole role,
  Size size = const Size(1280, 800),
}) {
  final user = User(id: 'u1', name: 'Aarav Sen', role: role);
  final container = ProviderContainer(
    overrides: [
      authProvider.overrideWith(
        () => _StubAuthNotifier(
          AuthState(isAuthenticated: true, currentUser: user),
        ),
      ),
      syncQueueStatusProvider.overrideWithValue(const SyncQueueCounts()),
    ],
  );

  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: AppTheme.lightTheme,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: MediaQuery(
        data: MediaQueryData(size: size),
        child: child,
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late HttpClientAdapter originalAdapter;
  late _TasksTestAdapter adapter;

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    originalAdapter = apiClient.httpClientAdapter;
    adapter = _TasksTestAdapter();
    apiClient.httpClientAdapter = adapter;
    SharedPreferences.setMockInitialValues({'jwt': 'test-token'});
  });

  tearDown(() {
    apiClient.httpClientAdapter = originalAdapter;
  });

  testWidgets(
    'TasksTab: press-and-hold selects task, allows selecting more or all, and confirms before batch delete',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        _wrapWithProviders(
          const TasksTab(projectId: 'p1'),
          role: UserRole.admin,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pour Slab Concrete'), findsOneWidget);
      expect(find.text('Lay Electrical Conduits'), findsOneWidget);
      expect(find.text('Plaster Bedroom Walls'), findsOneWidget);

      // Press and hold first task to enter selection mode.
      await tester.longPress(find.text('Pour Slab Concrete'));
      await tester.pumpAndSettle();

      expect(find.text('1 selected'), findsOneWidget);
      expect(find.text('Delete (1)'), findsOneWidget);
      expect(find.text('Select all'), findsOneWidget);

      // Tap second task to select another one.
      await tester.tap(find.text('Lay Electrical Conduits'));
      await tester.pumpAndSettle();
      expect(find.text('2 selected'), findsOneWidget);

      // Click Select all to select the remaining task too.
      await tester.tap(find.text('Select all'));
      await tester.pumpAndSettle();
      expect(find.text('3 selected'), findsOneWidget);
      expect(find.text('Clear selection'), findsOneWidget);

      // Click Delete (3) -> confirmation dialog appears.
      await tester.tap(find.text('Delete (3)'));
      await tester.pumpAndSettle();

      expect(find.text('Delete 3 Tasks?'), findsOneWidget);
      expect(
        find.text('Permanently delete 3 selected tasks? This cannot be undone.'),
        findsOneWidget,
      );

      // Cancel first -> tasks must remain.
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(adapter.batchDeletedCalls, isEmpty);
      expect(find.text('Pour Slab Concrete'), findsOneWidget);

      // Click Delete (3) again and confirm.
      await tester.tap(find.text('Delete (3)'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(adapter.batchDeletedCalls.length, 1);
      expect(adapter.batchDeletedCalls.first, containsAll(['t1', 't2', 't3']));
      expect(find.text('Pour Slab Concrete'), findsNothing);
    },
  );

  testWidgets(
    'TasksTab: siteManager cannot enter selection mode or see delete controls',
    (tester) async {
      tester.view.physicalSize = const Size(420, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        _wrapWithProviders(
          const TasksTab(projectId: 'p1'),
          role: UserRole.siteManager,
          size: const Size(420, 820),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Select'), findsNothing);
      await tester.longPress(find.text('Pour Slab Concrete'));
      await tester.pumpAndSettle();

      expect(find.text('1 selected'), findsNothing);
      expect(find.byType(Checkbox), findsNothing);
    },
  );

  testWidgets(
    'TasksTab: viewer cannot enter selection mode or see delete controls',
    (tester) async {
      tester.view.physicalSize = const Size(420, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        _wrapWithProviders(
          const TasksTab(projectId: 'p1'),
          role: UserRole.viewer,
          size: const Size(420, 820),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Select'), findsNothing);
      await tester.longPress(find.text('Pour Slab Concrete'));
      await tester.pumpAndSettle();

      expect(find.text('1 selected'), findsNothing);
      expect(find.byType(Checkbox), findsNothing);
    },
  );

  testWidgets(
    'FlatTasksScreen: press-and-hold enters selection mode for admin and deletes selected tasks after confirmation',
    (tester) async {
      tester.view.physicalSize = const Size(420, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        _wrapWithProviders(
          const FlatTasksScreen(
            projectId: 'p1',
            flatId: 'f1',
            flatNumber: '101',
          ),
          role: UserRole.superAdmin,
          size: const Size(420, 820),
        ),
      );
      await tester.pumpAndSettle();

      await tester.longPress(find.text('Pour Slab Concrete'));
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsOneWidget);

      await tester.tap(find.text('Plaster Bedroom Walls'));
      await tester.pumpAndSettle();
      expect(find.text('2 selected'), findsOneWidget);

      await tester.tap(find.text('Delete (2)'));
      await tester.pumpAndSettle();
      expect(find.text('Delete 2 Tasks?'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(adapter.batchDeletedCalls.length, 1);
      expect(adapter.batchDeletedCalls.first, containsAll(['t1', 't3']));
      expect(find.text('Pour Slab Concrete'), findsNothing);
      expect(find.text('Lay Electrical Conduits'), findsOneWidget);
    },
  );

  testWidgets(
    'MyTasksScreen: select button and select all delete with confirmation',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        _wrapWithProviders(
          const MyTasksScreen(),
          role: UserRole.admin,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Select'));
      await tester.pumpAndSettle();
      expect(find.text('0 selected'), findsOneWidget);

      await tester.tap(find.text('Select all'));
      await tester.pumpAndSettle();
      expect(find.text('3 selected'), findsOneWidget);

      await tester.tap(find.text('Delete (3)'));
      await tester.pumpAndSettle();
      expect(find.text('Delete 3 Tasks?'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(adapter.batchDeletedCalls.length, 1);
      expect(adapter.batchDeletedCalls.first, containsAll(['t1', 't2', 't3']));
    },
  );

  testWidgets(
    'TaskDetailSheet exposes visible Delete Task button with confirmation',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        _wrapWithProviders(
          Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => TaskDetailSheet.show(
                    context,
                    task: adapter.tasks.first,
                    projectId: 'p1',
                    projectName: 'Sunrise Residency',
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
          role: UserRole.admin,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Delete Task'), findsOneWidget);
      await tester.tap(find.text('Delete Task'));
      await tester.pumpAndSettle();

      expect(find.text('Permanently delete "Pour Slab Concrete"?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(adapter.deletedSingleIds, ['t1']);
    },
  );

  testWidgets(
    'TaskDetailSheet and TaskFormSheet hide delete and assignee editing for siteManager',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      const assignableUsers = [
        {'id': 'u2', 'name': 'Raju Mistri', 'role': 'site_manager'},
      ];

      await tester.pumpWidget(
        _wrapWithProviders(
          Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  ElevatedButton(
                    onPressed: () => TaskDetailSheet.show(
                      context,
                      task: adapter.tasks.first,
                      projectId: 'p1',
                      projectName: 'Sunrise Residency',
                      assignableUsers: assignableUsers,
                    ),
                    child: const Text('Open Detail'),
                  ),
                  ElevatedButton(
                    onPressed: () => TaskFormSheet.show(
                      context,
                      projectId: 'p1',
                      assignableUsers: assignableUsers,
                    ),
                    child: const Text('Open Form'),
                  ),
                ],
              ),
            ),
          ),
          role: UserRole.siteManager,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Detail'));
      await tester.pumpAndSettle();
      expect(find.text('Delete Task'), findsNothing);
      expect(find.text('Edit Task'), findsOneWidget);
      // Assignee edit button should be hidden for site_manager
      expect(find.widgetWithText(TextButton, 'Edit'), findsNothing);

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Form'));
      await tester.pumpAndSettle();
      expect(find.text('Assign team (optional)'), findsNothing);
    },
  );
}
