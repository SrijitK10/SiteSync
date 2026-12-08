import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../l10n/app_localizations.dart';
import '../state/auth_provider.dart';

class MainShellScreen extends ConsumerWidget {
  final Widget child;

  const MainShellScreen({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final user = auth.currentUser;
    if (auth.isLoading || !auth.isAuthenticated || user == null) {
      return const SizedBox.shrink();
    }

    final l = AppLocalizations.of(context)!;
    final canViewOverview = user.role.canEdit;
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
    final isWide = MediaQuery.of(context).size.width >= 640;

    if (isWide) {
      return Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: currentIndex,
              onDestinationSelected: (index) {
                final path = destinations[index].path;
                if (!location.startsWith(path)) {
                  context.go(path);
                }
              },
              labelType: NavigationRailLabelType.all,
              backgroundColor: theme.colorScheme.surface,
              indicatorColor:
                  theme.colorScheme.primary.withValues(alpha: 0.12),
              selectedIconTheme:
                  IconThemeData(color: theme.colorScheme.primary),
              selectedLabelTextStyle: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
              unselectedIconTheme: IconThemeData(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.68),
              ),
              unselectedLabelTextStyle: theme.textTheme.labelMedium,
              destinations: destinations
                  .map(
                    (d) => NavigationRailDestination(
                      icon: Icon(d.icon),
                      selectedIcon: Icon(d.selectedIcon),
                      label: Text(d.label),
                    ),
                  )
                  .toList(),
            ),
            const VerticalDivider(thickness: 1, width: 1),
            Expanded(child: child),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: child,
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
