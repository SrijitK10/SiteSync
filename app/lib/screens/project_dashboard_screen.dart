import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../l10n/app_localizations.dart';
import '../services/api_client.dart';
import '../state/auth_provider.dart';
import '../state/location_provider.dart';
import '../state/projects_provider.dart';
import '../state/unread_tracker_provider.dart';
import '../theme/app_theme.dart';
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

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final currentUser = ref.watch(authProvider).currentUser;
    ref.watch(unreadTrackerProvider);
    final isViewer = currentUser == null || currentUser.role.value == 'viewer';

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
    final isWide = MediaQuery.of(context).size.width >= 640;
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
            Container(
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
                    onPressed: () =>
                        context.go('/projects/${mismatchProject['id']}'),
                    child: Text(l.switchAction),
                  ),
                ],
              ),
            ),
          Expanded(
            child: isWide
                ? Row(
                    children: [
                      NavigationRail(
                        selectedIndex: _currentIndex,
                        onDestinationSelected: (idx) => _onTabChanged(
                          idx,
                          isViewer: isViewer,
                          userId: currentUser?.id,
                        ),
                        labelType: NavigationRailLabelType.all,
                        backgroundColor: theme.colorScheme.surface,
                        indicatorColor: theme.colorScheme.primary
                            .withValues(alpha: 0.12),
                        selectedIconTheme:
                            IconThemeData(color: theme.colorScheme.primary),
                        selectedLabelTextStyle:
                            theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                        unselectedIconTheme: IconThemeData(
                          color: theme.textTheme.bodySmall?.color,
                        ),
                        unselectedLabelTextStyle: theme.textTheme.labelMedium,
                        destinations: tabs
                            .map(
                              (tab) => NavigationRailDestination(
                                icon: _NavTabIcon(
                                  icon: tab.icon,
                                  unreadCount: tab.unreadCount,
                                ),
                                selectedIcon: _NavTabIcon(
                                  icon: tab.selectedIcon,
                                  unreadCount: tab.unreadCount,
                                ),
                                label: Text(tab.label),
                              ),
                            )
                            .toList(),
                      ),
                      const VerticalDivider(thickness: 1, width: 1),
                      Expanded(child: tabs[_currentIndex].page),
                    ],
                  )
                : tabs[_currentIndex].page,
          ),
        ],
      ),
      bottomNavigationBar: isWide
          ? null
          : Container(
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
