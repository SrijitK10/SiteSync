import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'firebase_options.dart';

import 'services/keep_alive_service.dart';
import 'services/notification_service.dart';
import 'services/platform_utils.dart';
import 'theme/app_theme.dart';
import 'state/auth_provider.dart';
import 'state/notifications_provider.dart';
import 'state/settings_provider.dart';
import 'state/projects_provider.dart';
import 'state/location_provider.dart';
import 'l10n/app_localizations.dart';
import 'screens/login_screen.dart';
import 'screens/signup_screen.dart';
import 'screens/forgot_password_screen.dart';
import 'screens/project_dashboard_screen.dart';
import 'screens/admin_console_screen.dart';
import 'screens/projects_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/share_to_task_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/main_shell_screen.dart';
import 'screens/assistant_screen.dart';
import 'screens/my_tasks_screen.dart';

final _shellNavigatorKey = GlobalKey<NavigatorState>();

class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(this.ref) {
    ref.listen<AuthState>(authProvider, (previous, next) => notifyListeners());
    ref.listen<AsyncValue<List<Map<String, dynamic>>>>(
      projectsProvider,
      (previous, next) => notifyListeners(),
    );
  }

  final Ref ref;
  bool _hasCheckedInitialLanding = false;

  String? redirect(BuildContext context, GoRouterState state) {
    final authState = ref.read(authProvider);

    // While restoring session, don't redirect anywhere.
    if (authState.isLoading) return null;

    final isAuthRoute =
        state.matchedLocation == '/login' ||
        state.matchedLocation == '/signup' ||
        state.matchedLocation == '/forgot-password';

    if (!authState.isAuthenticated) {
      _hasCheckedInitialLanding = false;
      return isAuthRoute ? null : '/login';
    }

    if (isAuthRoute) {
      return '/projects';
    }

    // Role-Adaptive Initial Session Landing:
    // If user has already navigated or been evaluated, don't hijack routing.
    if (_hasCheckedInitialLanding) return null;

    if (state.matchedLocation != '/projects') {
      _hasCheckedInitialLanding = true;
      return null;
    }

    // If projects are still loading, wait before evaluating initial landing
    final projectsAsync = ref.read(projectsProvider);
    if (projectsAsync.isLoading) return null;

    final projects = projectsAsync.asData?.value ?? [];
    final currentUser = authState.currentUser;
    final role = currentUser?.role.value;

    if (role == 'site_manager' || role == 'viewer') {
      if (projects.length == 1) {
        final pid = projects.first['id']?.toString();
        if (pid != null && pid.isNotEmpty) {
          _hasCheckedInitialLanding = true;
          return '/projects/$pid';
        }
      } else if (projects.length >= 2) {
        final nearest = ref.read(nearestProjectProvider);
        if (nearest != null) {
          final pid = nearest['id']?.toString();
          if (pid != null && pid.isNotEmpty) {
            _hasCheckedInitialLanding = true;
            return '/projects/$pid';
          }
        }
      }
    }

    // If no single/nearest match, mark checked and remain on /projects
    if (projects.isNotEmpty) {
      _hasCheckedInitialLanding = true;
    }

    return null;
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    navigatorKey: _RupayanAppState.navigatorKey,
    initialLocation: '/projects',
    refreshListenable: refreshNotifier,
    redirect: refreshNotifier.redirect,
    routes: [
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(
        path: '/signup',
        builder: (context, state) => const SignupScreen(),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (context, state) => const ForgotPasswordScreen(),
      ),

      GoRoute(
        path: '/users',
        builder: (context, state) => const AdminConsoleScreen(initialTab: 0),
        redirect: (context, state) {
          final user = ref.read(authProvider).currentUser;
          if (user == null) return '/login';
          if (!user.role.isAdmin) return '/projects';
          return null;
        },
      ),
      GoRoute(
        path: '/super-admin',
        builder: (context, state) => AdminConsoleScreen(
          initialTab:
              int.tryParse(state.uri.queryParameters['tab'] ?? '') ?? 0,
        ),
        redirect: (context, state) {
          final user = ref.read(authProvider).currentUser;
          if (user == null) return '/login';
          if (!user.role.isSuperAdmin && !user.role.isAdmin) return '/projects';
          return null;
        },
      ),
      ShellRoute(
        navigatorKey: _shellNavigatorKey,
        builder: (context, state, child) => MainShellScreen(child: child),
        routes: [
          GoRoute(
            path: '/projects',
            builder: (context, state) => const ProjectsScreen(),
          ),
          GoRoute(
            path: '/my-tasks',
            builder: (context, state) => MyTasksScreen(
              initialTaskId: state.uri.queryParameters['taskId'],
              initialProjectId: state.uri.queryParameters['projectId'],
            ),
          ),
          GoRoute(
            path: '/dashboard',
            builder: (context, state) => const DashboardScreen(),
            redirect: (context, state) {
              final user = ref.read(authProvider).currentUser;
              if (user == null) return '/login';
              if (!user.role.canEdit) return '/projects';
              return null;
            },
          ),
          GoRoute(
            path: '/assistant',
            builder: (context, state) => const AssistantScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/projects/:id',
        builder: (context, state) {
          final projectId = state.pathParameters['id']!;
          final extra = state.extra as Map<String, dynamic>? ?? {};
          return ProjectDashboardScreen(
            projectId: projectId,
            projectName: extra['name'] as String?,
            projectLocation: extra['location'] as String?,
          );
        },
      ),
    ],
  );
});

class _CloudinaryHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(context)
      ..badCertificateCallback = (X509Certificate cert, String host, int port) {
        return host.contains('cloudinary.com');
      };
  }
}

void main() async {
  HttpOverrides.global = _CloudinaryHttpOverrides();
  WidgetsFlutterBinding.ensureInitialized();
  if (!isWindowsDesktop) {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      await NotificationService().initialize();
    } catch (e) {
      debugPrint('Firebase initialization error: $e');
    }
  }

  KeepAliveService.start();
  runApp(ProviderScope(child: RupayanApp()));
}

class RupayanApp extends ConsumerStatefulWidget {
  const RupayanApp({super.key});

  @override
  ConsumerState<RupayanApp> createState() => _RupayanAppState();
}

class _RupayanAppState extends ConsumerState<RupayanApp>
    with WidgetsBindingObserver {
  StreamSubscription<String>? _routeSubscription;
  StreamSubscription<RemoteMessage>? _foregroundMsgSubscription;
  StreamSubscription<List<SharedMediaFile>>? _shareSubscription;

  /// Global navigator key so we can push the share-to-task picker from any context.
  static final navigatorKey = GlobalKey<NavigatorState>();
  static final scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

  Widget _buildAppShell({
    required BuildContext context,
    required Widget? child,
    required AppSettingsState settings,
  }) {
    final mediaQuery = MediaQuery.of(context);
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;

    // Solid opaque colors for the system top & bottom bars matching app theme
    final topBarColor =
        isDark ? const Color(0xFF0F1B30) : const Color(0xFFFFFEFE);
    final navBarColor =
        isDark ? const Color(0xFF0F1B30) : const Color(0xFFFFFEFE);
    final dividerColor =
        isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
    final iconBrightness = isDark ? Brightness.light : Brightness.dark;

    final overlayStyle = SystemUiOverlayStyle(
      statusBarColor: topBarColor,
      statusBarIconBrightness: iconBrightness,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemStatusBarContrastEnforced: false,
      systemNavigationBarColor: navBarColor,
      systemNavigationBarDividerColor: dividerColor,
      systemNavigationBarIconBrightness: iconBrightness,
      systemNavigationBarContrastEnforced: false,
    );

    SystemChrome.setSystemUIOverlayStyle(overlayStyle);

    // Calculate physical top status bar and bottom navigation bar insets.
    final rawTopInset = mediaQuery.padding.top;
    final topInset = isWindowsDesktop ? 0.0 : rawTopInset;
    final showOpaqueTopBar = topInset > 0;

    final rawBottomInset = mediaQuery.viewPadding.bottom;
    final isKeyboardOpen = mediaQuery.viewInsets.bottom > 0;
    final bottomInset =
        (isKeyboardOpen || isWindowsDesktop) ? 0.0 : rawBottomInset;
    final showOpaqueBottomBar = bottomInset > 0;

    // Properly calculate available fitted screen height so screens scale and fit
    // cleanly without RenderFlex overflow or clumsy crowding across different devices.
    final fittedHeight = mediaQuery.size.height -
        (showOpaqueTopBar ? topInset : 0.0) -
        (showOpaqueBottomBar ? bottomInset : 0.0);
    final fittedSize = Size(mediaQuery.size.width, math.max(0.0, fittedHeight));

    // Scale text smoothly while honoring user setting and preventing overflow on small screens
    final baseTextScale = settings.textScalePreset.scale;
    // On narrower phones (< 360dp), scale slightly down so buttons and labels don't clip
    final widthFactor = mediaQuery.size.width < 360
        ? (mediaQuery.size.width / 360).clamp(0.85, 1.0)
        : 1.0;
    final effectiveTextScale = (baseTextScale * widthFactor).clamp(0.85, 1.35);

    // Remove top and bottom insets from child widgets so screens, AppBars,
    // BottomNavigationBar, modal sheets, and scroll views layout cleanly in the
    // fitted region without duplicate offsets or colliding with the phone's bars.
    final effectiveMediaQuery = mediaQuery.copyWith(
      size: fittedSize,
      textScaler: TextScaler.linear(effectiveTextScale),
      padding: mediaQuery.padding.copyWith(
        top: showOpaqueTopBar ? 0 : mediaQuery.padding.top,
        bottom: showOpaqueBottomBar ? 0 : mediaQuery.padding.bottom,
      ),
      viewPadding: mediaQuery.viewPadding.copyWith(
        top: showOpaqueTopBar ? 0 : mediaQuery.viewPadding.top,
        bottom: showOpaqueBottomBar ? 0 : mediaQuery.viewPadding.bottom,
      ),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: KeyedSubtree(
        key: ValueKey(
          '${settings.themeMode.name}-${settings.textScalePreset.name}-${brightness.name}-${settings.locale.languageCode}',
        ),
        child: Container(
          color: topBarColor,
          child: Column(
            children: [
              if (showOpaqueTopBar)
                Container(
                  height: topInset,
                  width: double.infinity,
                  color: topBarColor,
                ),
              Expanded(
                child: MediaQuery(
                  data: effectiveMediaQuery,
                  child: child ?? const SizedBox.shrink(),
                ),
              ),
              if (showOpaqueBottomBar)
                Container(
                  height: bottomInset,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: navBarColor,
                    border: Border(
                      top: BorderSide(
                        color: dividerColor,
                        width: 0.5,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _navigateNotificationRoute(String route) {
    final trimmed = route.trim();
    if (trimmed.isEmpty) return;
    final router = ref.read(routerProvider);
    final parsed = Uri.tryParse(trimmed);
    final path = parsed?.path ?? trimmed;
    const shellPaths = {'/projects', '/my-tasks', '/dashboard', '/assistant'};
    if (shellPaths.contains(path)) {
      router.go(trimmed);
    } else {
      router.push(trimmed);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _routeSubscription = NotificationService().onRoute.listen(
      _navigateNotificationRoute,
    );
    _foregroundMsgSubscription =
        NotificationService().onForegroundMessage.listen((message) {
      if (ref.read(authProvider).isAuthenticated) {
        ref.read(notificationsProvider.notifier).refresh();
      }
      final title =
          message.notification?.title ?? message.data['title']?.toString();
      final body =
          message.notification?.body ?? message.data['body']?.toString();
      final route = message.data['route']?.toString();
      if (kIsWeb && title != null && title.isNotEmpty) {
        scaffoldMessengerKey.currentState?.showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 6),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
                if (body != null && body.isNotEmpty)
                  Text(body, maxLines: 2, overflow: TextOverflow.ellipsis),
              ],
            ),
            action: route != null && route.isNotEmpty
                ? SnackBarAction(
                    label: 'View',
                    onPressed: () => _navigateNotificationRoute(route),
                  )
                : null,
          ),
        );
      }
    });
    final pendingRoute = NotificationService().consumePendingInitialRoute();
    if (pendingRoute != null && pendingRoute.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _navigateNotificationRoute(pendingRoute);
      });
    }
    if (!isWindowsDesktop) {
      _initShareListener();
    }
  }

  void _initShareListener() {
    // Handle files shared while app is open
    _shareSubscription = ReceiveSharingIntent.instance.getMediaStream().listen(
      (List<SharedMediaFile> files) {
        if (files.isNotEmpty) _handleSharedFiles(files);
      },
      onError: (e) => debugPrint('Share listener error: $e'),
    );

    // Handle files shared when app was closed
    ReceiveSharingIntent.instance.getInitialMedia().then((files) {
      if (files.isNotEmpty) _handleSharedFiles(files);
      ReceiveSharingIntent.instance.reset();
    });
  }

  void _handleSharedFiles(List<SharedMediaFile> sharedFiles) {
    final auth = ref.read(authProvider);
    if (!auth.isAuthenticated) return;

    final files = sharedFiles
        .where((f) => f.path.isNotEmpty)
        .map((f) => File(f.path))
        .where((f) => f.existsSync())
        .toList();

    if (files.isEmpty) return;

    // Push the share-to-task picker
    final ctx = navigatorKey.currentContext;
    if (ctx != null) {
      Navigator.of(ctx).push(
        MaterialPageRoute(
          builder: (_) => ShareToTaskScreen(sharedFiles: files),
        ),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _routeSubscription?.cancel();
    _foregroundMsgSubscription?.cancel();
    _shareSubscription?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // On every resume, re-fetch the current user so the local role cache
    // tracks whatever the backend says — even if an admin was promoted or
    // demoted while the app was in the background.
    if (state == AppLifecycleState.resumed) {
      final auth = ref.read(authProvider);
      if (auth.isAuthenticated) {
        ref.read(authProvider.notifier).refreshCurrentUser();
        ref.read(notificationsProvider.notifier).refresh();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final settings = ref.watch(appSettingsProvider);
    final router = ref.watch(routerProvider);

    if (authState.isLoading) {
      return MaterialApp(
        key: ValueKey('app-${settings.locale.languageCode}'),
        title: 'Rupayan',
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: settings.themeMode,
        locale: settings.locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        debugShowCheckedModeBanner: false,
        builder: (context, child) =>
            _buildAppShell(context: context, child: child, settings: settings),
        home: const Scaffold(body: Center(child: CircularProgressIndicator())),
      );
    }

    return MaterialApp.router(
      key: ValueKey('app-${settings.locale.languageCode}'),
      scaffoldMessengerKey: scaffoldMessengerKey,
      title: 'Rupayan',
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: settings.themeMode,
      locale: settings.locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
      debugShowCheckedModeBanner: false,
      builder: (context, child) =>
          _buildAppShell(context: context, child: child, settings: settings),
    );
  }
}
