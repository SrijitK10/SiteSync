import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../l10n/app_localizations.dart';
import '../services/platform_utils.dart';
import '../state/auth_provider.dart';
import '../state/projects_provider.dart';
import '../state/unread_tracker_provider.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_card.dart';
import '../widgets/app_text_field.dart';
import '../widgets/blueprint_wizard_dialog.dart';
import '../widgets/notifications_inbox_sheet.dart';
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

  List<Map<String, dynamic>> _filterProjects(
    List<Map<String, dynamic>> projects,
  ) {
    final query = _searchQuery.trim().toLowerCase();
    return projects.where((project) {
      final isArchived = (project['status'] ?? 'active') == 'archived';
      if (_selectedTab == 0 && isArchived) return false;
      if (_selectedTab == 1 && !isArchived) return false;

      if (query.isEmpty) return true;
      final name = (project['name'] ?? '').toString().toLowerCase();
      final location = (project['location'] ?? '').toString().toLowerCase();
      return name.contains(query) || location.contains(query);
    }).toList();
  }

  Future<void> _toggleArchive(
    BuildContext context,
    String projectId,
    bool archive,
  ) async {
    final l = AppLocalizations.of(context)!;
    try {
      await ref
          .read(projectsProvider.notifier)
          .toggleArchive(projectId, archive);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              archive ? l.projectArchivedSuccess : l.projectRestoredSuccess,
            ),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l.projectUpdateFailed(extractErrorMessage(e))),
          ),
        );
      }
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    String projectId,
    String projectName,
  ) async {
    await PinDeleteDialog.show(
      context,
      projectId: projectId,
      projectName: projectName,
    );
  }

  void _showChangePasswordDialog(BuildContext context) {
    final oldPasswordController = TextEditingController();
    final newPasswordController = TextEditingController();
    final confirmPasswordController = TextEditingController();
    bool isSubmitting = false;
    String? errorMessage;
    final l = AppLocalizations.of(context)!;

    AppTheme.showAdaptiveSheet<void>(
      context: context,
      maxWidth: 440,
      builder: (sheetCtx) {
        return ModalDisposeScope(
          disposables: [
            oldPasswordController,
            newPasswordController,
            confirmPasswordController,
          ],
          child: StatefulBuilder(
            builder: (context, setSheetState) {
              Future<void> submit() async {
                final oldPw = oldPasswordController.text;
                final newPw = newPasswordController.text;
                final confirmPw = confirmPasswordController.text;

                if (oldPw.isEmpty || newPw.isEmpty) {
                  setSheetState(() => errorMessage = l.fillAllFields);
                  return;
                }
                if (newPw.length < 6) {
                  setSheetState(() => errorMessage = l.passwordMinLength);
                  return;
                }
                if (newPw != confirmPw) {
                  setSheetState(() => errorMessage = l.passwordsDoNotMatch);
                  return;
                }

                setSheetState(() {
                  isSubmitting = true;
                  errorMessage = null;
                });

                try {
                  await ref
                      .read(authProvider.notifier)
                      .changePassword(oldPw, newPw);
                  if (!mounted || !sheetCtx.mounted) return;
                  Navigator.pop(sheetCtx);
                  ScaffoldMessenger.of(this.context).showSnackBar(
                    SnackBar(content: Text(l.passwordChangedSuccess)),
                  );
                } catch (e) {
                  if (sheetCtx.mounted) {
                    setSheetState(() {
                      isSubmitting = false;
                      errorMessage = extractErrorMessage(e);
                    });
                  }
                }
              }

              final theme = Theme.of(context);
              return SafeArea(
                child: Padding(
                  padding: EdgeInsets.only(
                    left: 20,
                    right: 20,
                    top: 20,
                    bottom: MediaQuery.of(context).viewInsets.bottom + 20,
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                l.changePassword,
                                style: theme.textTheme.titleLarge,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () => Navigator.pop(sheetCtx),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        AppTextField(
                          label: l.currentPassword,
                          hint: l.passwordHint,
                          controller: oldPasswordController,
                          isPassword: true,
                          textInputAction: TextInputAction.next,
                        ),
                        const SizedBox(height: 14),
                        AppTextField(
                          label: l.newPassword,
                          hint: l.newPasswordHint,
                          controller: newPasswordController,
                          isPassword: true,
                          textInputAction: TextInputAction.next,
                        ),
                        const SizedBox(height: 14),
                        AppTextField(
                          label: l.confirmNewPassword,
                          hint: l.reenterPasswordHint,
                          controller: confirmPasswordController,
                          isPassword: true,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => submit(),
                          errorText: errorMessage,
                        ),
                        const SizedBox(height: 20),
                        AppButton(
                          text: l.updatePassword,
                          isLoading: isSubmitting,
                          onPressed: submit,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  void _openProject(BuildContext context, Map<String, dynamic> project) {
    context.push(
      '/projects/${project['id']}',
      extra: {
        'name': project['name'],
        'location': project['location'],
        'accent_color': project['accent_color'],
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final projectsAsync = ref.watch(projectsProvider);
    final user = ref.watch(authProvider).currentUser;
    final canManageProjects = user != null && user.role.isAdmin;
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final showPasswordActions = usesPasswordAuth;
    final isWide = MediaQuery.of(context).size.width >= 640;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: isWide ? 24 : 12,
        title: Row(
          children: [
            if (!isWide) ...[
              Container(
                padding: theme.brightness == Brightness.dark
                    ? const EdgeInsets.symmetric(horizontal: 6, vertical: 3)
                    : EdgeInsets.zero,
                decoration: theme.brightness == Brightness.dark
                    ? BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(8),
                      )
                    : null,
                child: Image.asset(
                  'assets/images/rppl.png',
                  height: 26,
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                l.navProjects,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: isWide
                    ? theme.textTheme.displayLarge
                    : theme.textTheme.titleLarge,
              ),
            ),
          ],
        ),
        actions: [
          const NotificationsBellButton(),
          if (canManageProjects)
            isWide
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: FilledButton.icon(
                      onPressed: () => BlueprintWizardDialog.show(context),
                      icon: const Icon(Icons.add, size: 18),
                      label: Text(l.createProject),
                    ),
                  )
                : IconButton(
                    icon: const Icon(Icons.add),
                    tooltip: l.createProject,
                    onPressed: () => BlueprintWizardDialog.show(context),
                  ),
          if (canManageProjects && isWide)
            IconButton(
              icon: const Icon(Icons.people_outline),
              tooltip: l.manageUsers,
              onPressed: () => context.push('/users'),
            ),
          if (isWide)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: l.refresh,
              onPressed: () {
                ref.read(authProvider.notifier).refreshCurrentUser();
                ref.read(projectsProvider.notifier).refresh();
              },
            ),
          PopupMenuButton<String>(
            onSelected: (value) async {
              if (value == 'manage_users') {
                context.push('/users');
              } else if (value == 'refresh') {
                ref.read(authProvider.notifier).refreshCurrentUser();
                ref.read(projectsProvider.notifier).refresh();
              } else if (value == 'change_password') {
                _showChangePasswordDialog(context);
              } else if (value == 'settings') {
                context.push('/settings');
              } else if (value == 'logout') {
                await ref.read(authProvider.notifier).logout();
              }
            },
            itemBuilder: (context) => [
              if (!isWide && canManageProjects)
                PopupMenuItem(
                  value: 'manage_users',
                  child: Row(
                    children: [
                      const Icon(Icons.people_outline, size: 20),
                      const SizedBox(width: 10),
                      Text(l.manageUsers),
                    ],
                  ),
                ),
              if (!isWide)
                PopupMenuItem(
                  value: 'refresh',
                  child: Row(
                    children: [
                      const Icon(Icons.refresh, size: 20),
                      const SizedBox(width: 10),
                      Text(l.refresh),
                    ],
                  ),
                ),
              if (showPasswordActions)
                PopupMenuItem(
                  value: 'change_password',
                  child: Row(
                    children: [
                      const Icon(Icons.lock_outline, size: 20),
                      const SizedBox(width: 10),
                      Text(l.changePassword),
                    ],
                  ),
                ),
              PopupMenuItem(
                value: 'settings',
                child: Row(
                  children: [
                    const Icon(Icons.settings_outlined, size: 20),
                    const SizedBox(width: 10),
                    Text(l.settings),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'logout',
                child: Row(
                  children: [
                    const Icon(Icons.logout, size: 20),
                    const SizedBox(width: 10),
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
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.error_outline,
                    size: 48,
                    color: AppTheme.statusDanger(context),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    l.connectionError,
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: AppTheme.statusDanger(context),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    extractErrorMessage(err),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 20),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      FilledButton.icon(
                        onPressed: () =>
                            ref.read(projectsProvider.notifier).refresh(),
                        icon: const Icon(Icons.refresh),
                        label: Text(l.retry),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          await ref.read(authProvider.notifier).logout();
                        },
                        icon: const Icon(Icons.logout),
                        label: Text(l.signOutReLogin),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        data: (projects) {
          final activeCount = projects
              .where((p) => (p['status'] ?? 'active') != 'archived')
              .length;
          final archivedCount = projects
              .where((p) => (p['status'] ?? 'active') == 'archived')
              .length;
          final filteredProjects = _filterProjects(projects);

          return SafeArea(
            top: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: Column(
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        isWide ? 24 : 16,
                        16,
                        isWide ? 24 : 16,
                        8,
                      ),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final rowControls = constraints.maxWidth >= 680;
                          final searchField = TextField(
                            controller: _searchController,
                            onChanged: (v) => setState(() => _searchQuery = v),
                            decoration: InputDecoration(
                              hintText: l.searchProjectsHint,
                              prefixIcon: const Icon(Icons.search),
                              suffixIcon: _searchQuery.isEmpty
                                  ? null
                                  : IconButton(
                                      icon: const Icon(Icons.close),
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() => _searchQuery = '');
                                      },
                                    ),
                            ),
                          );

                          final filterChips = SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                ChoiceChip(
                                  label: Text(l.activeTab(activeCount)),
                                  selected: _selectedTab == 0,
                                  onSelected: (_) =>
                                      setState(() => _selectedTab = 0),
                                ),
                                const SizedBox(width: 8),
                                ChoiceChip(
                                  label: Text(l.archivedTab(archivedCount)),
                                  selected: _selectedTab == 1,
                                  onSelected: (_) =>
                                      setState(() => _selectedTab = 1),
                                ),
                              ],
                            ),
                          );

                          if (rowControls) {
                            return Row(
                              children: [
                                Expanded(child: searchField),
                                const SizedBox(width: 16),
                                filterChips,
                              ],
                            );
                          }

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              searchField,
                              const SizedBox(height: 10),
                              filterChips,
                            ],
                          );
                        },
                      ),
                    ),
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: () =>
                            ref.read(projectsProvider.notifier).refresh(),
                        child: SmoothTabSwitcher(
                          child: filteredProjects.isEmpty
                              ? ListView(
                                  key: ValueKey(
                                    'empty_${_selectedTab}_${_searchQuery.isNotEmpty}',
                                  ),
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  padding: const EdgeInsets.all(32),
                                  children: [
                                    const SizedBox(height: 48),
                                    Center(
                                      child: Column(
                                        children: [
                                          Icon(
                                            _searchQuery.trim().isNotEmpty
                                                ? Icons.search_off_rounded
                                                : Icons.apartment_outlined,
                                            size: 48,
                                            color: theme
                                                .textTheme
                                                .bodySmall
                                                ?.color,
                                          ),
                                          const SizedBox(height: 12),
                                          Text(
                                            _searchQuery.trim().isNotEmpty
                                                ? l.noProjectsMatch
                                                : (_selectedTab == 1
                                                      ? l.noArchivedProjects
                                                      : l.noProjectsFound),
                                            style: theme.textTheme.bodyLarge,
                                            textAlign: TextAlign.center,
                                          ),
                                          if (canManageProjects &&
                                              _selectedTab == 0 &&
                                              _searchQuery
                                                  .trim()
                                                  .isEmpty) ...[
                                            const SizedBox(height: 16),
                                            FilledButton.icon(
                                              onPressed: () =>
                                                  BlueprintWizardDialog.show(
                                                    context,
                                                  ),
                                              icon: const Icon(Icons.add),
                                              label: Text(l.createProject),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                )
                              : LayoutBuilder(
                                  key: ValueKey('list_$_selectedTab'),
                                  builder: (context, constraints) {
                                    final textScale = MediaQuery.textScalerOf(
                                      context,
                                    ).scale(1.0);
                                    final gridExtent =
                                        (164 * textScale).clamp(164.0, 224.0);
                                    if (constraints.maxWidth >= 640) {
                                      return GridView.builder(
                                        physics:
                                            const AlwaysScrollableScrollPhysics(),
                                        padding: const EdgeInsets.fromLTRB(
                                          24,
                                          12,
                                          24,
                                          24,
                                        ),
                                        gridDelegate:
                                            SliverGridDelegateWithMaxCrossAxisExtent(
                                              maxCrossAxisExtent: 380,
                                              mainAxisSpacing: 14,
                                              crossAxisSpacing: 14,
                                              mainAxisExtent: gridExtent,
                                            ),
                                        itemCount: filteredProjects.length,
                                        itemBuilder: (context, index) {
                                          final project =
                                              filteredProjects[index];
                                          return StaggeredEntrance(
                                            index: index,
                                            child: _ProjectCard(
                                              key: ValueKey(project['id']),
                                              project: project,
                                              canManageProjects:
                                                  canManageProjects,
                                              onOpen: () => _openProject(
                                                context,
                                                project,
                                              ),
                                              onArchive: () {
                                                final isArchived =
                                                    (project['status'] ??
                                                        'active') ==
                                                    'archived';
                                                _toggleArchive(
                                                  context,
                                                  project['id'].toString(),
                                                  !isArchived,
                                                );
                                              },
                                              onDelete: () => _confirmDelete(
                                                context,
                                                project['id'].toString(),
                                                project['name']?.toString() ??
                                                    l.projectLabel,
                                              ),
                                            ),
                                          );
                                        },
                                      );
                                    }

                                    return ListView.separated(
                                      physics:
                                          const AlwaysScrollableScrollPhysics(),
                                      padding: const EdgeInsets.fromLTRB(
                                        16,
                                        8,
                                        16,
                                        24,
                                      ),
                                      itemCount: filteredProjects.length,
                                      separatorBuilder: (_, _) =>
                                          const SizedBox(height: 10),
                                      itemBuilder: (context, index) {
                                        final project = filteredProjects[index];
                                        return _ProjectCard(
                                          key: ValueKey(project['id']),
                                          project: project,
                                          canManageProjects: canManageProjects,
                                          onOpen: () =>
                                              _openProject(context, project),
                                          onArchive: () {
                                            final isArchived =
                                                (project['status'] ??
                                                    'active') ==
                                                'archived';
                                            _toggleArchive(
                                              context,
                                              project['id'].toString(),
                                              !isArchived,
                                            );
                                          },
                                          onDelete: () => _confirmDelete(
                                            context,
                                            project['id'].toString(),
                                            project['name']?.toString() ??
                                                l.projectLabel,
                                          ),
                                        );
                                      },
                                    );
                                  },
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ProjectCard extends ConsumerWidget {
  const _ProjectCard({
    super.key,
    required this.project,
    required this.canManageProjects,
    required this.onOpen,
    required this.onArchive,
    required this.onDelete,
  });

  final Map<String, dynamic> project;
  final bool canManageProjects;
  final VoidCallback onOpen;
  final VoidCallback onArchive;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final projectId = project['id']?.toString() ?? '';
    final name = (project['name'] ?? l.untitled).toString();
    final location = (project['location'] ?? '').toString();
    final accentColor = AppTheme.colorFromHex(project['accent_color']);
    final isArchived = (project['status'] ?? 'active') == 'archived';
    final unreadCountAsync = ref.watch(projectUnreadCountProvider(projectId));

    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 14),
      accentBandColor: accentColor,
      accentBandSide: AppCardAccentSide.top,
      onTap: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge,
                  ),
                ),
              ),
              if (canManageProjects)
                PopupMenuButton<String>(
                  icon: Icon(
                    Icons.more_vert,
                    color: theme.textTheme.bodySmall?.color,
                  ),
                  onSelected: (val) {
                    if (val == 'archive') {
                      onArchive();
                    } else if (val == 'delete') {
                      onDelete();
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'archive',
                      child: Row(
                        children: [
                          Icon(
                            isArchived
                                ? Icons.unarchive_outlined
                                : Icons.archive_outlined,
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              isArchived ? l.restoreProject : l.archiveProject,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(
                            Icons.delete_outline,
                            color: AppTheme.statusDanger(context),
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              l.permanentDelete,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppTheme.statusDanger(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                )
              else
                Padding(
                  padding: const EdgeInsets.only(top: 4, right: 8),
                  child: Icon(
                    Icons.chevron_right,
                    color: theme.textTheme.bodySmall?.color,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(
                Icons.location_on_outlined,
                size: 15,
                color: theme.textTheme.bodySmall?.color,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  location.isEmpty ? l.locationNotAdded : location,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          unreadCountAsync.maybeWhen(
            data: (count) {
              final label = count <= 0
                  ? l.upToDate
                  : count == 1
                  ? l.oneUpdate
                  : l.manyUpdates(count);
              final hasUpdates = count > 0;
              final statusColor = hasUpdates
                  ? AppTheme.statusDanger(context)
                  : AppTheme.statusSuccess(context);
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: hasUpdates
                      ? statusColor.withValues(alpha: 0.1)
                      : AppTheme.secondarySurfaceColor(context),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: hasUpdates
                            ? statusColor
                            : theme.textTheme.bodySmall?.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.tabular(
                          theme.textTheme.labelMedium!.copyWith(
                            color: hasUpdates
                                ? statusColor
                                : theme.textTheme.bodySmall?.color,
                            fontWeight: hasUpdates
                                ? FontWeight.w600
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
            orElse: () => Text(l.upToDate, style: theme.textTheme.labelMedium),
          ),
        ],
      ),
    );
  }
}
