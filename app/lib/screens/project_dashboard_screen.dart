import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../l10n/app_localizations.dart';
import '../services/api_client.dart';
import '../services/platform_utils.dart';
import '../state/auth_provider.dart';
import '../state/location_provider.dart';
import '../state/projects_provider.dart';
import '../state/settings_provider.dart';
import '../state/unread_tracker_provider.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import '../widgets/desktop_sidebar.dart';
import '../widgets/notifications_inbox_sheet.dart';
import '../widgets/sync_status_pill.dart';
import 'attendance_screen.dart';
import 'calendar_screen.dart';
import 'gallery_tab.dart';
import 'material_requests_screen.dart';
import 'tasks_tab.dart';

class ProjectDashboardScreen extends ConsumerStatefulWidget {
  final String projectId;
  final String? projectName;
  final String? projectLocation;

  const ProjectDashboardScreen({
    super.key,
    required this.projectId,
    this.projectName,
    this.projectLocation,
  });

  @override
  ConsumerState<ProjectDashboardScreen> createState() =>
      _ProjectDashboardScreenState();
}

class _ProjectDashboardScreenState
    extends ConsumerState<ProjectDashboardScreen> {
  int _currentIndex = 0;
  List<dynamic> _progressImages = [];
  bool? _sidebarExpandedPreference;

  @override
  void initState() {
    super.initState();
    _refreshProgressImages();
  }

  @override
  void didUpdateWidget(covariant ProjectDashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.projectId != widget.projectId) {
      _currentIndex = 0;
      _progressImages = [];
      _refreshProgressImages();
    }
  }

  Future<void> _refreshProgressImages() async {
    final currentUser = ref.read(authProvider).currentUser;
    final canViewProgress =
        currentUser != null && currentUser.role.value != 'viewer';
    if (!canViewProgress) return;

    try {
      final res = await apiClient.get('/projects/${widget.projectId}/images');
      if (!mounted) return;
      setState(() {
        _progressImages = List<dynamic>.from(res.data as List<dynamic>);
      });
    } catch (e) {
      debugPrint('Failed to load progress badge state: $e');
    }
  }

  void _handleProgressImagesViewed(List<dynamic> images) {
    if (!mounted) return;
    setState(() {
      _progressImages = List<dynamic>.from(images);
    });
  }

  void _onTabChanged(int index, {required bool isViewer, String? userId}) {
    setState(() => _currentIndex = index);

    final progressIndex = isViewer ? null : 4;
    if (progressIndex != null && index == progressIndex && userId != null) {
      ref
          .read(unreadTrackerProvider.notifier)
          .markProgressVisited(
            userId: userId,
            projectId: widget.projectId,
            images: _progressImages,
          );
    }
  }

  void _cycleThemeMode(ThemeMode current) {
    final next = switch (current) {
      ThemeMode.system => ThemeMode.light,
      ThemeMode.light => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.system,
    };
    ref.read(appSettingsProvider.notifier).setThemeMode(next);
  }

  Widget _buildProjectSwitcherHeader(
    BuildContext context, {
    required String resolvedProjectName,
    required String? resolvedProjectLocation,
    required Color accentColor,
    required List<Map<String, dynamic>> activeProjects,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final l = AppLocalizations.of(context)!;
    final hasOtherProjects = activeProjects.length > 1;

    final titleRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: accentColor,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            resolvedProjectName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (hasOtherProjects) ...[
          const SizedBox(width: 4),
          Icon(
            Icons.unfold_more_rounded,
            size: 18,
            color: cs.onSurfaceVariant,
          ),
        ],
      ],
    );

    final titleWidget = hasOtherProjects
        ? PopupMenuButton<String>(
            tooltip: l.switchAction,
            onSelected: (pid) {
              if (pid != widget.projectId) {
                final target = activeProjects.firstWhere(
                  (p) => (p['id'] ?? '').toString() == pid,
                  orElse: () => <String, dynamic>{},
                );
                context.go(
                  '/projects/$pid',
                  extra: {
                    'name': target['name'],
                    'location': target['location'],
                    'accent_color': target['accent_color'],
                  },
                );
              }
            },
            itemBuilder: (_) => activeProjects.map((p) {
              final pid = (p['id'] ?? '').toString();
              final pName = (p['name'] ?? l.projectLabel).toString();
              final pColor = AppTheme.colorFromHex(p['accent_color']);
              final isCurrent = pid == widget.projectId;
              return PopupMenuItem<String>(
                value: pid,
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: pColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        pName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight:
                              isCurrent ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ),
                    if (isCurrent) ...[
                      const SizedBox(width: 8),
                      Icon(Icons.check_rounded, size: 16, color: cs.primary),
                    ],
                  ],
                ),
              );
            }).toList(),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppTheme.secondarySurfaceColor(context),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppTheme.outlineColor(context)),
              ),
              child: titleRow,
            ),
          )
        : titleRow;

    return Row(
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/projects');
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.arrow_back_rounded,
                  size: 16,
                  color: cs.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Text(
                  l.navProjects,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text(
            '/',
            style: TextStyle(color: cs.onSurfaceVariant, fontSize: 16),
          ),
        ),
        Flexible(child: titleWidget),
        if (resolvedProjectLocation != null &&
            resolvedProjectLocation.isNotEmpty) ...[
          const SizedBox(width: 12),
          Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.location_on_outlined,
                  size: 14,
                  color: cs.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    resolvedProjectLocation,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final settings = ref.watch(appSettingsProvider);
    final currentUser = ref.watch(authProvider).currentUser;
    ref.watch(unreadTrackerProvider);
    final isViewer = currentUser == null || currentUser.role.value == 'viewer';
    final isAdmin = currentUser?.role.isAdmin ?? false;

    final projects =
        ref.watch(projectsProvider).asData?.value ??
        const <Map<String, dynamic>>[];
    final activeProjects =
        ref.watch(activeProjectsProvider).asData?.value ??
        const <Map<String, dynamic>>[];
    final currentProject = projects.firstWhere(
      (p) => p['id'] == widget.projectId,
      orElse: () => <String, dynamic>{},
    );

    final accentColor = AppTheme.colorFromHex(currentProject['accent_color']);
    final mismatchProject =
        ref.watch(activeGeofenceMismatchProvider(widget.projectId));
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 640;
    final canToggleExpand = width >= 840;
    final expanded = canToggleExpand
        ? (_sidebarExpandedPreference ?? width >= 1040)
        : false;
    final hideBackOnMobile =
        !isWide &&
        activeProjects.length <= 1 &&
        (currentUser?.role.value == 'site_manager' || isViewer);

    final resolvedProjectName =
        widget.projectName ??
        (currentProject['name'] as String?) ??
        l.activeWorkspace;
    final resolvedProjectLocation =
        widget.projectLocation ?? (currentProject['location'] as String?);
    final progressTabIndex = isViewer ? null : 4;
    final progressUnreadCount = currentUser == null || isViewer
        ? 0
        : ref
            .read(unreadTrackerProvider.notifier)
            .unseenProgressItemCount(
              userId: currentUser.id,
              projectId: widget.projectId,
              images: _progressImages,
            );
    final effectiveProgressUnreadCount =
        progressTabIndex != null && _currentIndex == progressTabIndex
        ? 0
        : progressUnreadCount;

    final tabs = <_ProjectTab>[
      _ProjectTab(
        label: l.tasksTitle,
        icon: Icons.assignment_outlined,
        selectedIcon: Icons.assignment,
        page: TasksTab(projectId: widget.projectId),
      ),
      _ProjectTab(
        label: l.materialsTitle,
        icon: Icons.inventory_2_outlined,
        selectedIcon: Icons.inventory_2,
        page: MaterialRequestsScreen(projectId: widget.projectId),
      ),
      _ProjectTab(
        label: l.calendarTitle,
        icon: Icons.calendar_month_outlined,
        selectedIcon: Icons.calendar_month,
        page: CalendarScreen(projectId: widget.projectId),
      ),
      if (!isViewer)
        _ProjectTab(
          label: l.attendanceTitle,
          icon: Icons.co_present_outlined,
          selectedIcon: Icons.co_present,
          page: AttendanceScreen(projectId: widget.projectId),
        ),
      if (!isViewer)
        _ProjectTab(
          label: l.progressTitle,
          icon: Icons.photo_library_outlined,
          selectedIcon: Icons.photo_library,
          unreadCount: effectiveProgressUnreadCount,
          page: GalleryTab(
            projectId: widget.projectId,
            projectName: resolvedProjectName,
            onImagesViewed: _handleProgressImagesViewed,
          ),
        ),
    ];

    if (_currentIndex >= tabs.length) {
      _currentIndex = 0;
    }

    final activePage = SmoothTabSwitcher(
      child: KeyedSubtree(
        key: ValueKey('${widget.projectId}_$_currentIndex'),
        child: tabs[_currentIndex].page,
      ),
    );

    if (isWide) {
      final shortcutPrefix = isMacOSDesktop ? '⌘' : 'Ctrl+';
      final shortcuts = <ShortcutActivator, VoidCallback>{
        for (int i = 0; i < tabs.length; i++)
          SingleActivator(
            LogicalKeyboardKey(LogicalKeyboardKey.digit1.keyId + i),
            meta: isMacOSDesktop,
            control: !isMacOSDesktop,
          ): () => _onTabChanged(
            i,
            isViewer: isViewer,
            userId: currentUser?.id,
          ),
        SingleActivator(
          LogicalKeyboardKey.comma,
          meta: isMacOSDesktop,
          control: !isMacOSDesktop,
        ): () => context.push('/settings'),
      };

      final primaryItems = [
        for (int i = 0; i < tabs.length; i++)
          DesktopNavItemData(
            label: tabs[i].label,
            icon: tabs[i].icon,
            selectedIcon: tabs[i].selectedIcon,
            isSelected: i == _currentIndex,
            unreadCount: tabs[i].unreadCount,
            shortcutHint: '$shortcutPrefix${i + 1}',
            onTap: () => _onTabChanged(
              i,
              isViewer: isViewer,
              userId: currentUser?.id,
            ),
          ),
      ];

      final secondaryItems = <DesktopNavItemData>[
        DesktopNavItemData(
          label: l.navProjects,
          icon: Icons.apartment_outlined,
          selectedIcon: Icons.apartment,
          isSelected: false,
          onTap: () => context.go('/projects'),
        ),
        if (isAdmin)
          DesktopNavItemData(
            label: l.adminConsoleTitle,
            icon: Icons.admin_panel_settings_outlined,
            selectedIcon: Icons.admin_panel_settings,
            isSelected: false,
            onTap: () => context.push('/super-admin'),
          ),
        DesktopNavItemData(
          label: l.settings,
          icon: Icons.settings_outlined,
          selectedIcon: Icons.settings,
          isSelected: false,
          shortcutHint: '$shortcutPrefix,',
          onTap: () => context.push('/settings'),
        ),
      ];

      final isDark = theme.brightness == Brightness.dark;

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
                  accentColor: accentColor,
                  onToggleExpand: canToggleExpand
                      ? () => setState(
                            () => _sidebarExpandedPreference = !expanded,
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
                                resolvedProjectName,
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
                  userName: currentUser?.name,
                  userRoleRaw: currentUser?.role.value,
                  themeMode: settings.themeMode,
                  onCycleTheme: () => _cycleThemeMode(settings.themeMode),
                  onLogout: () async =>
                      ref.read(authProvider.notifier).logout(),
                ),
                Expanded(
                  child: Scaffold(
                    backgroundColor: theme.scaffoldBackgroundColor,
                    appBar: AppBar(
                      automaticallyImplyLeading: false,
                      titleSpacing: 20,
                      bottom: PreferredSize(
                        preferredSize: const Size.fromHeight(4),
                        child: Container(height: 4, color: accentColor),
                      ),
                      title: _buildProjectSwitcherHeader(
                        context,
                        resolvedProjectName: resolvedProjectName,
                        resolvedProjectLocation: resolvedProjectLocation,
                        accentColor: accentColor,
                        activeProjects: activeProjects,
                      ),
                      actions: [
                        const SyncStatusPill(),
                        const SizedBox(width: 6),
                        const NotificationsBellButton(),
                        IconButton(
                          icon: const Icon(Icons.settings_outlined),
                          tooltip: l.settingsTitle,
                          onPressed: () => context.push('/settings'),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ),
                    body: Column(
                      children: [
                        if (mismatchProject != null)
                          _buildGeofenceBanner(context, l, mismatchProject),
                        Expanded(child: activePage),
                      ],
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
      appBar: AppBar(
        centerTitle: false,
        automaticallyImplyLeading: !hideBackOnMobile,
        leading: hideBackOnMobile
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/projects');
                  }
                },
              ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: Container(height: 4, color: accentColor),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              resolvedProjectName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium,
            ),
            if (resolvedProjectLocation != null &&
                resolvedProjectLocation.isNotEmpty)
              Text(
                resolvedProjectLocation,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
          ],
        ),
        actions: [
          const SyncStatusPill(),
          const SizedBox(width: 4),
          const NotificationsBellButton(),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: l.settingsTitle,
            onPressed: () => context.push('/settings'),
          ),
        ],
      ),
      body: Column(
        children: [
          if (mismatchProject != null)
            _buildGeofenceBanner(context, l, mismatchProject),
          Expanded(child: activePage),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: theme.dividerColor, width: 1),
          ),
        ),
        child: NavigationBar(
          selectedIndex: _currentIndex,
          onDestinationSelected: (idx) => _onTabChanged(
            idx,
            isViewer: isViewer,
            userId: currentUser?.id,
          ),
          destinations: tabs
              .map(
                (tab) => NavigationDestination(
                  icon: _NavTabIcon(
                    icon: tab.icon,
                    unreadCount: tab.unreadCount,
                  ),
                  selectedIcon: _NavTabIcon(
                    icon: tab.selectedIcon,
                    unreadCount: tab.unreadCount,
                  ),
                  label: tab.label,
                ),
              )
              .toList(),
        ),
      ),
    );
  }

  Widget _buildGeofenceBanner(
    BuildContext context,
    AppLocalizations l,
    Map<String, dynamic> mismatchProject,
  ) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.statusWarning(context).withValues(alpha: 0.12),
        border: Border(
          bottom: BorderSide(color: AppTheme.outlineColor(context)),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.location_on_outlined,
            color: AppTheme.statusWarning(context),
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l.geofenceSwitchPrompt(
                (mismatchProject['name'] ?? l.projectLabel).toString(),
              ),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          TextButton(
            onPressed: () => context.go('/projects/${mismatchProject['id']}'),
            child: Text(l.switchAction),
          ),
        ],
      ),
    );
  }
}

class _ProjectTab {
  const _ProjectTab({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.page,
    this.unreadCount = 0,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final Widget page;
  final int unreadCount;
}

class _NavTabIcon extends StatelessWidget {
  final IconData icon;
  final int unreadCount;

  const _NavTabIcon({required this.icon, required this.unreadCount});

  @override
  Widget build(BuildContext context) {
    if (unreadCount <= 0) {
      return Icon(icon);
    }

    final visibleCount = unreadCount > 99 ? '99+' : unreadCount.toString();
    return Badge(
      label: Text(visibleCount),
      backgroundColor: AppTheme.statusDanger(context),
      child: Icon(icon),
    );
  }
}
