import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_theme.dart';
import '../widgets/app_button.dart';
import '../state/projects_provider.dart';
import '../state/auth_provider.dart';
import '../services/api_client.dart';
import '../services/platform_utils.dart';
import '../l10n/app_localizations.dart';
import '../state/unread_tracker_provider.dart';
import '../widgets/blueprint_wizard_dialog.dart';
import '../widgets/pin_delete_dialog.dart';

class ProjectsScreen extends ConsumerStatefulWidget {
  const ProjectsScreen({super.key});

  @override
  ConsumerState<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends ConsumerState<ProjectsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  int _selectedTab = 0; // 0 = Active, 1 = Archived

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _toggleArchive(
    BuildContext context,
    WidgetRef ref,
    String projectId,
    bool archive,
  ) async {
    try {
      await apiClient.patch('/projects/$projectId/archive', data: {'archive': archive});
      ref.invalidate(projectsProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              archive ? 'Project moved to Archived tab.' : 'Project restored to Active list.',
            ),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update project: ${extractErrorMessage(e)}')),
        );
      }
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    String projectId,
    String projectName,
  ) async {
    await PinDeleteDialog.show(context, projectId: projectId, projectName: projectName);
  }

  void _showChangePasswordDialog(BuildContext context, WidgetRef ref) {
    final oldPasswordController = TextEditingController();
    final newPasswordController = TextEditingController();
    final confirmPasswordController = TextEditingController();
    bool isSubmitting = false;
    final l = AppLocalizations.of(context)!;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (bottomSheetContext) {
        return StatefulBuilder(
          builder: (context, setState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
                left: 24,
                right: 24,
                top: 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(l.changePassword, style: AppTheme.heading),
                  const SizedBox(height: 24),
                  TextField(
                    controller: oldPasswordController,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: l.currentPassword,
                      filled: true,
                      fillColor: AppTheme.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: newPasswordController,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: l.newPassword,
                      hintText: l.newPasswordHint,
                      filled: true,
                      fillColor: AppTheme.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: confirmPasswordController,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: l.confirmNewPassword,
                      filled: true,
                      fillColor: AppTheme.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  isSubmitting
                      ? const CircularProgressIndicator()
                      : AppButton(
                          text: l.updatePassword,
                          onPressed: () async {
                            final oldPw = oldPasswordController.text;
                            final newPw = newPasswordController.text;
                            final confirmPw = confirmPasswordController.text;

                            if (oldPw.isEmpty || newPw.isEmpty) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(l.fillAllFields)),
                              );
                              return;
                            }
                            if (newPw.length < 6) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(l.passwordMinLength)),
                              );
                              return;
                            }
                            if (newPw != confirmPw) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(l.passwordsDoNotMatch)),
                              );
                              return;
                            }

                            setState(() => isSubmitting = true);
                            try {
                              await ref
                                  .read(authProvider.notifier)
                                  .changePassword(oldPw, newPw);
                              if (context.mounted) {
                                Navigator.pop(context);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(l.passwordChangedSuccess),
                                  ),
                                );
                              }
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(extractErrorMessage(e)),
                                  ),
                                );
                              }
                            } finally {
                              if (context.mounted) {
                                setState(() => isSubmitting = false);
                              }
                            }
                          },
                        ),
                  const SizedBox(height: 24),
                ],
              ),
            );
          },
        );
      },
    );
  }

  List<Map<String, dynamic>> _filterProjects(
    List<Map<String, dynamic>> projects,
  ) {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return projects;

    return projects.where((project) {
      final name = (project['name'] ?? '').toString().toLowerCase();
      final location = (project['location'] ?? '').toString().toLowerCase();
      return name.contains(query) || location.contains(query);
    }).toList();
  }

  Widget _buildDesktopHeader(
    BuildContext context,
    AppLocalizations l, {
    required int totalProjects,
    required int visibleProjects,
    required bool canManageProjects,
  }) {
    final queryIsActive = _searchQuery.trim().isNotEmpty;

    return AppTheme.buildGlassContainer(
      context,
      padding: const EdgeInsets.all(28),
      radius: 32,
      emphasized: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 1080;
          final left = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Project workspace',
                style: AppTheme.label.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.3,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'All projects in one desktop view',
                style: Theme.of(context).textTheme.displayLarge?.copyWith(
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Search projects quickly, open the right workspace faster, and keep unread activity visible without stretching a mobile layout across a desktop screen.',
                style: AppTheme.body.copyWith(
                  fontSize: 15,
                  color: AppTheme.textSecondary,
                  height: 1.55,
                ),
              ),
              const SizedBox(height: 22),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _DesktopMetricPill(
                    icon: Icons.folder_copy_outlined,
                    label:
                        '$totalProjects ${totalProjects == 1 ? l.projectName : 'projects'}',
                  ),
                  _DesktopMetricPill(
                    icon: Icons.filter_alt_outlined,
                    label: queryIsActive
                        ? '$visibleProjects matching search'
                        : 'Showing all projects',
                  ),
                  _DesktopMetricPill(
                    icon: canManageProjects
                        ? Icons.admin_panel_settings_outlined
                        : Icons.visibility_outlined,
                    label: canManageProjects
                        ? 'Project admin access'
                        : 'Viewer access',
                  ),
                ],
              ),
            ],
          );

          final right = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _DesktopSearchBox(
                controller: _searchController,
                hintText: 'Search by project or location',
                onChanged: (value) => setState(() => _searchQuery = value),
                onClear: _searchQuery.isEmpty
                    ? null
                    : () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton.icon(
                    onPressed: () {
                      ref.read(authProvider.notifier).refreshCurrentUser();
                      ref.invalidate(projectsProvider);
                    },
                    icon: const Icon(Icons.refresh),
                    label: Text(l.refresh),
                  ),
                  if (canManageProjects) ...[
                    const SizedBox(width: 12),
                    FilledButton.icon(
                      onPressed: () => BlueprintWizardDialog.show(context),
                      icon: const Icon(Icons.add),
                      label: Text(l.createProject),
                    ),
                  ],
                ],
              ),
            ],
          );

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [left, const SizedBox(height: 22), right],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 11, child: left),
              const SizedBox(width: 24),
              Expanded(flex: 7, child: right),
            ],
          );
        },
      ),
    );
  }

  Widget _buildDesktopEmptyState(
    BuildContext context, {
    required bool searching,
  }) {
    return Center(
      child: AppTheme.buildGlassContainer(
        context,
        padding: const EdgeInsets.all(28),
        radius: 30,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: Theme.of(
                  context,
                ).colorScheme.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Icon(
                searching
                    ? Icons.search_off_rounded
                    : Icons.folder_open_rounded,
                size: 30,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              searching
                  ? 'No projects match your search'
                  : 'No projects found yet',
              style: Theme.of(context).textTheme.displayLarge?.copyWith(
                fontSize: 24,
                fontWeight: FontWeight.w700,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              searching
                  ? 'Try a different project name or location to surface the workspace you need.'
                  : 'Create the first workspace to give your team a cleaner desktop hub for tasks, attendance, and progress tracking.',
              style: AppTheme.body.copyWith(
                color: AppTheme.textSecondary,
                height: 1.55,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final projectsAsync = ref.watch(projectsProvider);
    final user = ref.watch(authProvider).currentUser;
    final canManageProjects = user != null && user.role.isAdmin;
    final l = AppLocalizations.of(context)!;
    final showPasswordActions = usesPasswordAuth;

    final isMobile = !isWindowsDesktop && MediaQuery.of(context).size.width <= 600;

    return Scaffold(
      backgroundColor: isWindowsDesktop ? Colors.transparent : AppTheme.background,
      appBar: AppBar(
        backgroundColor: isWindowsDesktop
            ? Colors.transparent
            : AppTheme.surface,
        centerTitle: false,
        toolbarHeight: isWindowsDesktop ? 72 : kToolbarHeight,
        titleSpacing: isWindowsDesktop ? 24 : 16,
        title: Image.asset(
          'assets/images/rppl.png',
          height: isWindowsDesktop ? 52 : 36,
          fit: BoxFit.contain,
        ),
        actions: [
          if (canManageProjects)
            IconButton(
              icon: const Icon(Icons.add_circle_outline),
              tooltip: l.createProject,
              padding: isMobile ? const EdgeInsets.all(8) : null,
              constraints: isMobile ? const BoxConstraints() : null,
              onPressed: () => BlueprintWizardDialog.show(context),
            ),
          if (canManageProjects)
            IconButton(
              icon: const Icon(Icons.people),
              tooltip: l.manageUsers,
              padding: isMobile ? const EdgeInsets.all(8) : null,
              constraints: isMobile ? const BoxConstraints() : null,
              onPressed: () => context.push('/users'),
            ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: l.refresh,
            padding: isMobile ? const EdgeInsets.all(8) : null,
            constraints: isMobile ? const BoxConstraints() : null,
            onPressed: () {
              ref.read(authProvider.notifier).refreshCurrentUser();
              ref.invalidate(projectsProvider);
            },
          ),
          PopupMenuButton<String>(
            padding: isMobile ? const EdgeInsets.all(8) : const EdgeInsets.all(12),
            onSelected: (value) async {
              if (value == 'change_password') {
                _showChangePasswordDialog(context, ref);
              } else if (value == 'settings') {
                context.push('/settings');
              } else if (value == 'logout') {
                await ref.read(authProvider.notifier).logout();
              }
            },
            itemBuilder: (context) => [
              if (showPasswordActions)
                PopupMenuItem(
                  value: 'change_password',
                  child: Row(
                    children: [
                      const Icon(Icons.lock_outline, size: 20),
                      const SizedBox(width: 8),
                      Text(l.changePassword),
                    ],
                  ),
                ),
              PopupMenuItem(
                value: 'settings',
                child: Row(
                  children: [
                    const Icon(Icons.settings_outlined, size: 20),
                    const SizedBox(width: 8),
                    Text(l.settings),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'logout',
                child: Row(
                  children: [
                    const Icon(Icons.logout, size: 20),
                    const SizedBox(width: 8),
                    Text(l.logOut),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: projectsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, size: 48, color: Colors.red),
                const SizedBox(height: 16),
                Text(
                  l.connectionError,
                  style: AppTheme.heading.copyWith(color: Colors.red),
                ),
                const SizedBox(height: 8),
                Text(
                  err.toString(),
                  textAlign: TextAlign.center,
                  style: AppTheme.body,
                ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    ElevatedButton.icon(
                      onPressed: () => ref.read(projectsProvider.notifier).refresh(),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await ref.read(authProvider.notifier).logout();
                      },
                      icon: const Icon(Icons.logout),
                      label: const Text('Sign Out & Re-login'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        data: (projects) {
          final filteredProjects = _filterProjects(projects);

          if (isWindowsDesktop) {
            return SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
                child: Column(
                  children: [
                    _buildDesktopHeader(
                      context,
                      l,
                      totalProjects: projects.length,
                      visibleProjects: filteredProjects.length,
                      canManageProjects: canManageProjects,
                    ),
                    const SizedBox(height: 22),
                    Expanded(
                      child: filteredProjects.isEmpty
                          ? _buildDesktopEmptyState(
                              context,
                              searching: _searchQuery.trim().isNotEmpty,
                            )
                          : Scrollbar(
                              child: GridView.builder(
                                padding: const EdgeInsets.only(bottom: 12),
                                gridDelegate:
                                    const SliverGridDelegateWithMaxCrossAxisExtent(
                                      maxCrossAxisExtent: 380,
                                      mainAxisSpacing: 18,
                                      crossAxisSpacing: 18,
                                      mainAxisExtent: 220,
                                    ),
                                itemCount: filteredProjects.length,
                                itemBuilder: (context, index) => _DesktopProjectCard(
                                  project: filteredProjects[index],
                                  canManageProjects: canManageProjects,
                                  onOpen: () => context.push(
                                    '/projects/${filteredProjects[index]['id']}',
                                    extra: {
                                      'name': filteredProjects[index]['name'],
                                      'location':
                                          filteredProjects[index]['location'],
                                      'accent_color':
                                          filteredProjects[index]['accent_color'],
                                    },
                                  ),
                                  onArchive: () {
                                    final isArchived = (filteredProjects[index]['status'] ?? 'active') == 'archived';
                                    _toggleArchive(context, ref, filteredProjects[index]['id'].toString(), !isArchived);
                                  },
                                  onDelete: () => _confirmDelete(
                                    context,
                                    ref,
                                    filteredProjects[index]['id'].toString(),
                                    filteredProjects[index]['name'] ?? 'Project',
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            );
          }

          if (projects.isEmpty) {
            return Center(child: Text(l.noProjectsFound));
          }

          final activeCount = projects.where((p) => (p['status'] ?? 'active') != 'archived').length;
          final archivedCount = projects.where((p) => (p['status'] ?? 'active') == 'archived').length;

          Widget buildProjectCard(Map<String, dynamic> p) {
            final accentColor = AppTheme.colorFromHex(p['accent_color']);
            final isArchived = (p['status'] ?? 'active') == 'archived';

            return GestureDetector(
              onTap: () => context.push(
                '/projects/${p['id']}',
                extra: {
                  'name': p['name'],
                  'location': p['location'],
                  'accent_color': p['accent_color'],
                },
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: AppTheme.surface,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withAlpha(10),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: 6,
                          decoration: BoxDecoration(
                            color: accentColor,
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Text(
                                      p['name'] ?? l.untitled,
                                      style: AppTheme.heading.copyWith(fontSize: 18),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (canManageProjects)
                                    PopupMenuButton<String>(
                                      icon: Icon(Icons.more_vert, size: 20, color: AppTheme.textSecondary),
                                      onSelected: (val) {
                                        if (val == 'archive') {
                                          _toggleArchive(context, ref, p['id'].toString(), !isArchived);
                                        } else if (val == 'delete') {
                                          _confirmDelete(context, ref, p['id'].toString(), p['name'] ?? 'Project');
                                        }
                                      },
                                      itemBuilder: (_) => [
                                        PopupMenuItem(
                                          value: 'archive',
                                          child: Row(
                                            children: [
                                              Icon(isArchived ? Icons.unarchive_outlined : Icons.archive_outlined, size: 18),
                                              const SizedBox(width: 8),
                                              Text(isArchived ? 'Restore to Active' : 'Archive Project'),
                                            ],
                                          ),
                                        ),
                                        const PopupMenuItem(
                                          value: 'delete',
                                          child: Row(
                                            children: [
                                              Icon(Icons.delete_outline, color: Colors.red, size: 18),
                                              SizedBox(width: 8),
                                              Text('Permanent Delete', style: TextStyle(color: Colors.red)),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Icon(
                                    Icons.location_on,
                                    size: 16,
                                    color: AppTheme.textSecondary,
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      p['location'] ?? '',
                                      style: AppTheme.body.copyWith(
                                        color: AppTheme.textSecondary,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    bottom: -6,
                    right: -6,
                    child: Consumer(
                      builder: (context, ref, child) {
                        final unreadCountAsync = ref.watch(
                          projectUnreadCountProvider(p['id']?.toString() ?? ''),
                        );
                        return unreadCountAsync.maybeWhen(
                          data: (count) {
                            if (count <= 0) return const SizedBox.shrink();
                            final label = count > 99 ? '99+' : count.toString();
                            return Container(
                              padding: const EdgeInsets.all(6),
                              constraints: const BoxConstraints(
                                minWidth: 24,
                                minHeight: 24,
                              ),
                              decoration: const BoxDecoration(
                                color: Colors.red,
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                label,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            );
                          },
                          orElse: () => const SizedBox.shrink(),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          }

          final bottomPadding = MediaQuery.of(context).padding.bottom;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        avatar: Icon(Icons.domain_rounded, size: 16, color: _selectedTab == 0 ? Colors.white : AppTheme.textSecondary),
                        label: Text('Active ($activeCount)'),
                        selected: _selectedTab == 0,
                        selectedColor: AppTheme.primary,
                        labelStyle: TextStyle(
                          color: _selectedTab == 0 ? Colors.white : AppTheme.textPrimary,
                          fontWeight: _selectedTab == 0 ? FontWeight.bold : FontWeight.normal,
                          fontSize: 12,
                        ),
                        onSelected: (_) => setState(() => _selectedTab = 0),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        avatar: Icon(Icons.archive_outlined, size: 16, color: _selectedTab == 1 ? Colors.white : AppTheme.textSecondary),
                        label: Text('Archived ($archivedCount)'),
                        selected: _selectedTab == 1,
                        selectedColor: AppTheme.primary,
                        labelStyle: TextStyle(
                          color: _selectedTab == 1 ? Colors.white : AppTheme.textPrimary,
                          fontWeight: _selectedTab == 1 ? FontWeight.bold : FontWeight.normal,
                          fontSize: 12,
                        ),
                        onSelected: (_) => setState(() => _selectedTab = 1),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: filteredProjects.isEmpty
                    ? Center(
                        child: Text(
                          _selectedTab == 1 ? 'No archived projects found' : l.noProjectsFound,
                        ),
                      )
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          if (constraints.maxWidth > 600) {
                            return GridView.builder(
                              padding: EdgeInsets.fromLTRB(24, 16, 24, 24 + bottomPadding),
                              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 380,
                                mainAxisSpacing: 16,
                                crossAxisSpacing: 16,
                                mainAxisExtent: 110,
                              ),
                              itemCount: filteredProjects.length,
                              itemBuilder: (context, index) =>
                                  buildProjectCard(filteredProjects[index]),
                            );
                          }
                          return ListView.separated(
                            padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + bottomPadding),
                            itemCount: filteredProjects.length,
                            separatorBuilder: (context, index) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, index) =>
                                buildProjectCard(filteredProjects[index]),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _DesktopMetricPill extends StatelessWidget {
  const _DesktopMetricPill({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final resolvedIconColor = Theme.of(context).colorScheme.primary;
    final resolvedTextColor = AppTheme.textPrimary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.1),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: resolvedIconColor),
          const SizedBox(width: 8),
          Text(
            label,
            style: AppTheme.body.copyWith(
              fontWeight: FontWeight.w600,
              color: resolvedTextColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _DesktopSearchBox extends StatelessWidget {
  const _DesktopSearchBox({
    required this.controller,
    required this.hintText,
    required this.onChanged,
    this.onClear,
  });

  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String> onChanged;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      style: AppTheme.body.copyWith(fontSize: 15),
      decoration: InputDecoration(
        hintText: hintText,
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: onClear == null
            ? null
            : IconButton(
                onPressed: onClear,
                icon: const Icon(Icons.close_rounded),
              ),
        filled: true,
        fillColor: Theme.of(
          context,
        ).colorScheme.surface.withValues(alpha: 0.68),
      ),
    );
  }
}

class _DesktopProjectCard extends ConsumerStatefulWidget {
  const _DesktopProjectCard({
    required this.project,
    required this.canManageProjects,
    required this.onOpen,
    required this.onDelete,
    required this.onArchive,
  });

  final Map<String, dynamic> project;
  final bool canManageProjects;
  final VoidCallback onOpen;
  final VoidCallback onDelete;
  final VoidCallback onArchive;

  @override
  ConsumerState<_DesktopProjectCard> createState() =>
      _DesktopProjectCardState();
}

class _DesktopProjectCardState extends ConsumerState<_DesktopProjectCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final projectId = widget.project['id']?.toString() ?? '';
    final unreadCountAsync = ref.watch(projectUnreadCountProvider(projectId));
    final name = (widget.project['name'] ?? 'Untitled').toString();
    final location = (widget.project['location'] ?? '').toString();
    final accentColor = AppTheme.colorFromHex(widget.project['accent_color']);
    final isArchived = (widget.project['status'] ?? 'active') == 'archived';
    final primary = Theme.of(context).colorScheme.primary;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(0, _isHovered ? -6 : 0, 0),
        child: AppTheme.buildGlassContainer(
          context,
          radius: 28,
          emphasized: _isHovered,
          child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(28),
            onTap: widget.onOpen,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top accent strip
                Container(
                  height: 6,
                  decoration: BoxDecoration(
                    color: accentColor,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(22, 16, 22, 22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.displayLarge?.copyWith(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w700,
                                      height: 1.2,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    location.isEmpty ? 'Location not added yet' : location,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTheme.body.copyWith(
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (widget.canManageProjects)
                              PopupMenuButton<String>(
                                icon: const Icon(Icons.more_vert_rounded),
                                tooltip: 'Project actions',
                                onSelected: (val) {
                                  if (val == 'archive') {
                                    widget.onArchive();
                                  } else if (val == 'delete') {
                                    widget.onDelete();
                                  }
                                },
                                itemBuilder: (_) => [
                                  PopupMenuItem(
                                    value: 'archive',
                                    child: Row(
                                      children: [
                                        Icon(isArchived ? Icons.unarchive_outlined : Icons.archive_outlined, size: 18),
                                        const SizedBox(width: 8),
                                        Text(isArchived ? 'Restore to Active' : 'Archive Project'),
                                      ],
                                    ),
                                  ),
                                  const PopupMenuItem(
                                    value: 'delete',
                                    child: Row(
                                      children: [
                                        Icon(Icons.delete_outline, color: Colors.red, size: 18),
                                        SizedBox(width: 8),
                                        Text('Permanent Delete', style: TextStyle(color: Colors.red)),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                        const Spacer(),
                        Row(
                          children: [
                            Expanded(
                              child: unreadCountAsync.when(
                                data: (count) {
                                  final label = count <= 0
                                      ? 'All caught up'
                                      : count == 1
                                      ? '1 unread update'
                                      : '$count unread updates';
                                  return Text(
                                    label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTheme.body.copyWith(
                                      color: count > 0
                                          ? const Color(0xFFD94B4B)
                                          : AppTheme.textSecondary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  );
                                },
                                loading: () => Text(
                                  'Checking updates...',
                                  style: AppTheme.body.copyWith(
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                                error: (_, _) => const SizedBox.shrink(),
                              ),
                            ),
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: primary.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(
                                Icons.arrow_forward_rounded,
                                size: 18,
                                color: primary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  }
}
