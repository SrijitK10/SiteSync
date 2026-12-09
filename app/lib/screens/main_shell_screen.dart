import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../l10n/app_localizations.dart';
import '../services/platform_utils.dart';
import '../state/auth_provider.dart';
import '../state/settings_provider.dart';
import '../theme/app_motion.dart';
import '../widgets/desktop_sidebar.dart';

class MainShellScreen extends ConsumerStatefulWidget {
  final Widget child;

  const MainShellScreen({super.key, required this.child});

  @override
  ConsumerState<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends ConsumerState<MainShellScreen> {
  bool? _userExpandedPreference;

  void _cycleThemeMode(ThemeMode current) {
    final next = switch (current) {
      ThemeMode.system => ThemeMode.light,
      ThemeMode.light => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.system,
    };
    ref.read(appSettingsProvider.notifier).setThemeMode(next);
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final user = auth.currentUser;
    if (auth.isLoading || !auth.isAuthenticated || user == null) {
      return const SizedBox.shrink();
    }

    final l = AppLocalizations.of(context)!;
    final settings = ref.watch(appSettingsProvider);
    final canViewOverview = user.role.canEdit;
    final isAdmin = user.role.isAdmin;
    final location = GoRouterState.of(context).uri.path;

    final destinations = <_ShellDestination>[
      _ShellDestination(
        path: '/projects',
        label: l.navProjects,
        icon: Icons.apartment_outlined,
        selectedIcon: Icons.apartment,
      ),
      _ShellDestination(
        path: '/my-tasks',
        label: l.navMyTasks,
        icon: Icons.checklist_outlined,
        selectedIcon: Icons.checklist_rounded,
      ),
      if (canViewOverview)
        _ShellDestination(
          path: '/dashboard',
          label: l.navDashboard,
          icon: Icons.dashboard_outlined,
          selectedIcon: Icons.dashboard,
        ),
      _ShellDestination(
        path: '/assistant',
        label: l.navAssistant,
        icon: Icons.mic_none_rounded,
        selectedIcon: Icons.mic_rounded,
      ),
    ];

    int currentIndex = destinations.indexWhere(
      (d) => location.startsWith(d.path),
    );
    if (currentIndex < 0) currentIndex = 0;

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 640;
    final canToggleExpand = width >= 840;
    final expanded = canToggleExpand
        ? (_userExpandedPreference ?? width >= 1040)
        : false;
    final shortcutPrefix = isMacOSDesktop ? '⌘' : 'Ctrl+';

    if (isWide) {
      final primaryItems = [
        for (int i = 0; i < destinations.length; i++)
          DesktopNavItemData(
            label: destinations[i].label,
            icon: destinations[i].icon,
            selectedIcon: destinations[i].selectedIcon,
            isSelected: i == currentIndex,
            shortcutHint: '$shortcutPrefix${i + 1}',
            onTap: () {
              final path = destinations[i].path;
              if (!location.startsWith(path)) {
                context.go(path);
              }
            },
          ),
      ];

      final secondaryItems = <DesktopNavItemData>[
        if (isAdmin)
          DesktopNavItemData(
            label: l.adminConsoleTitle,
            icon: Icons.admin_panel_settings_outlined,
            selectedIcon: Icons.admin_panel_settings,
            isSelected: location.startsWith('/super-admin') ||
                location.startsWith('/users'),
            onTap: () => context.push('/super-admin'),
          ),
        DesktopNavItemData(
          label: l.settings,
          icon: Icons.settings_outlined,
          selectedIcon: Icons.settings,
          isSelected: location.startsWith('/settings'),
          shortcutHint: '$shortcutPrefix,',
          onTap: () => context.push('/settings'),
        ),
      ];

      final shortcuts = <ShortcutActivator, VoidCallback>{
        for (int i = 0; i < destinations.length; i++)
          SingleActivator(
            LogicalKeyboardKey(LogicalKeyboardKey.digit1.keyId + i),
            meta: isMacOSDesktop,
            control: !isMacOSDesktop,
          ): () {
            final path = destinations[i].path;
            if (!location.startsWith(path)) context.go(path);
          },
        SingleActivator(
          LogicalKeyboardKey.comma,
          meta: isMacOSDesktop,
          control: !isMacOSDesktop,
        ): () => context.push('/settings'),
      };

      return CallbackShortcuts(
        bindings: shortcuts,
        child: Focus(
          autofocus: true,
          child: Scaffold(
            backgroundColor: theme.scaffoldBackgroundColor,
            body: Row(
              children: [
                DesktopSidebar(
                  expanded: expanded,
                  onToggleExpand: canToggleExpand
                      ? () => setState(
                            () => _userExpandedPreference = !expanded,
                          )
                      : null,
                  header: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.94)
                              : theme.colorScheme.surface,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: theme.dividerColor.withValues(alpha: 0.6),
                          ),
                        ),
                        child: Image.asset(
                          'assets/images/rppl.png',
                          height: 24,
                          width: 24,
                          fit: BoxFit.contain,
                        ),
                      ),
                      if (expanded) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'SiteSync',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                'Rupayan',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                  primaryItems: primaryItems,
                  secondaryItems: secondaryItems,
                  userName: user.name,
                  userRoleRaw: user.role.value,
                  themeMode: settings.themeMode,
                  onCycleTheme: () => _cycleThemeMode(settings.themeMode),
                  onLogout: () async => ref.read(authProvider.notifier).logout(),
                ),
                Expanded(
                  child: SmoothTabSwitcher(
                    child: KeyedSubtree(
                      key: ValueKey(location),
                      child: widget.child,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: widget.child,
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: theme.dividerColor, width: 1),
          ),
        ),
        child: NavigationBar(
          selectedIndex: currentIndex,
          onDestinationSelected: (index) {
            if (index != currentIndex) {
              context.go(destinations[index].path);
            }
          },
          destinations: destinations
              .map(
                (d) => NavigationDestination(
                  icon: Icon(d.icon),
                  selectedIcon: Icon(d.selectedIcon),
                  label: d.label,
                ),
              )
              .toList(),
        ),
      ),
    );
  }
}

class _ShellDestination {
  const _ShellDestination({
    required this.path,
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String path;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}
