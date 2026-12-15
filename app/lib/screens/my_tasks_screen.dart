import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../l10n/app_localizations.dart';
import '../services/api_client.dart';
import '../services/platform_utils.dart';
import '../state/auth_provider.dart';
import '../state/projects_provider.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import '../widgets/app_card.dart';
import '../widgets/audio_read_aloud_button.dart';
import '../widgets/task_attachments_widget.dart';
import '../widgets/task_dependency_badge.dart';
import '../widgets/task_detail_sheet.dart';
import '../widgets/task_selection_bar.dart';

/// User's assigned tasks across all sites, grouped by Open / Done tabs and
/// opening [TaskDetailSheet] on tap without N+1 per-card fetches.
class MyTasksScreen extends ConsumerStatefulWidget {
  final String? initialTaskId;
  final String? initialProjectId;

  const MyTasksScreen({super.key, this.initialTaskId, this.initialProjectId});

  @override
  ConsumerState<MyTasksScreen> createState() => _MyTasksScreenState();
}

class _MyTasksScreenState extends ConsumerState<MyTasksScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<Map<String, dynamic>> _allTasks = [];
  Map<String, Map<String, dynamic>> _projectsById = {};
  bool _isLoading = true;
  String? _loadError;
  String _selectedProjectFilter = 'all';
  bool _handledInitialTask = false;
  bool _isSelectionMode = false;
  bool _isDeletingSelected = false;
  final Set<String> _selectedTaskIds = {};
  String? _selectionAnchorId;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(_onTabChanged);
    if (widget.initialProjectId != null &&
        widget.initialProjectId!.trim().isNotEmpty) {
      _selectedProjectFilter = widget.initialProjectId!;
    }
    _loadTasks();
  }

  void _onTabChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadTasks({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = _allTasks.isEmpty;
        _loadError = null;
      });
    }
    try {
      final tasksRes = await apiClient.get('/tasks/my-assigned');
      dynamic rawProjectsData;
      try {
        final projectsRes = await apiClient.get(
          '/projects',
          queryParameters: {'status': 'all'},
        );
        rawProjectsData = projectsRes.data;
      } catch (_) {}

      final rawTasks = tasksRes.data is List
          ? (tasksRes.data as List)
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
          : <Map<String, dynamic>>[];

      final projectsMap = <String, Map<String, dynamic>>{};
      if (rawProjectsData is List) {
        for (final p in rawProjectsData) {
          if (p is Map) {
            final id = (p['id'] ?? p['_id'] ?? '').toString();
            if (id.isNotEmpty) projectsMap[id] = Map<String, dynamic>.from(p);
          }
        }
      }

      if (mounted) {
        setState(() {
          _allTasks = rawTasks;
          final validIds = rawTasks
              .map(TaskSelectionHelper.taskIdOf)
              .where((id) => id.isNotEmpty)
              .toSet();
          _selectedTaskIds.removeWhere((id) => !validIds.contains(id));
          _projectsById = projectsMap;
          _isLoading = false;
        });
        if (!_handledInitialTask && widget.initialTaskId != null) {
          _handledInitialTask = true;
          final match = rawTasks.cast<Map<String, dynamic>?>().firstWhere(
            (t) => (t?['id'] ?? t?['_id'])?.toString() == widget.initialTaskId,
            orElse: () => null,
          );
          if (match != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _openTaskDetail(match);
            });
          }
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadError = extractErrorMessage(e);
        });
      }
    }
  }

  Future<void> _toggleTaskStatus(Map<String, dynamic> task) async {
    final current = (task['status'] ?? 'todo').toString();
    final newStatus = current == 'completed' ? 'todo' : 'completed';

    if (current == 'todo' && newStatus != 'todo') {
      final ok = await TaskDependencyBadge.confirmIfDependencyPending(
        context,
        task: task,
        allTasks: _allTasks,
      );
      if (!ok || !mounted) return;
    }

    final taskId = (task['id'] ?? task['_id'] ?? '').toString();
    if (taskId.isEmpty) return;

    final prevTasks = List<Map<String, dynamic>>.from(_allTasks);
    setState(() {
      _allTasks = _allTasks.map((t) {
        final tid = (t['id'] ?? t['_id'] ?? '').toString();
        if (tid == taskId) return {...t, 'status': newStatus};
        return t;
      }).toList();
    });

    try {
      await apiClient.patch('/tasks/$taskId', data: {'status': newStatus});
      if (newStatus == 'completed' && !kIsWeb) {
        await TaskAttachmentsWidget.deleteLocalFiles(taskId);
      }
      unawaited(_loadTasks(silent: true));
    } catch (e) {
      if (mounted) {
        setState(() => _allTasks = prevTasks);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(extractErrorMessage(e))));
      }
    }
  }

  String _projectIdFor(Map<String, dynamic> task) {
    return (task['project']?['id'] ?? task['project_id'] ?? '').toString();
  }

  Map<String, dynamic>? _projectFor(String pid) {
    final fromMap = _projectsById[pid];
    if (fromMap != null) return fromMap;
    final cached = ref.read(projectsProvider).asData?.value ?? const [];
    for (final p in cached) {
      if ((p['id'] ?? p['_id'] ?? '').toString() == pid) return p;
    }
    return null;
  }

  String _projectNameFor(Map<String, dynamic> task) {
    final embedded = task['project']?['name']?.toString().trim();
    if (embedded != null && embedded.isNotEmpty) return embedded;
    final pid = _projectIdFor(task);
    return _projectFor(pid)?['name']?.toString() ?? 'SiteSync';
  }

  Color _projectColorFor(Map<String, dynamic> task, Color fallback) {
    final pid = _projectIdFor(task);
    final proj = _projectFor(pid);
    final raw =
        task['project']?['accent_color'] ??
        task['project']?['color_hex'] ??
        proj?['accent_color'] ??
        proj?['color_hex'];
    if (raw == null || raw.toString().trim().isEmpty) return fallback;
    return AppTheme.colorFromHex(raw);
  }

  void _openTaskDetail(Map<String, dynamic> task) {
    TaskDetailSheet.show(
      context,
      task: task,
      projectId: _projectIdFor(task),
      projectName: _projectNameFor(task),
      allTasks: _allTasks,
      onUpdated: _loadTasks,
    );
  }

  void _enterSelectionMode([Map<String, dynamic>? initialTask]) {
    HapticFeedback.selectionClick();
    setState(() {
      _isSelectionMode = true;
      if (initialTask != null) {
        final id = TaskSelectionHelper.taskIdOf(initialTask);
        if (id.isNotEmpty) {
          _selectedTaskIds.add(id);
          _selectionAnchorId = id;
        }
      }
    });
  }

  void _exitSelectionMode() {
    if (_isDeletingSelected) return;
    setState(() {
      _isSelectionMode = false;
      _selectedTaskIds.clear();
      _selectionAnchorId = null;
    });
  }

  void _toggleTaskSelection(
    Map<String, dynamic> task,
    List<Map<String, dynamic>> visibleTasks,
  ) {
    final id = TaskSelectionHelper.taskIdOf(task);
    if (id.isEmpty) return;
    setState(() {
      _selectionAnchorId = TaskSelectionHelper.toggleSelection(
        selectedIds: _selectedTaskIds,
        taskId: id,
        visibleTasks: visibleTasks,
        anchorTaskId: _selectionAnchorId,
      );
    });
  }

  Future<void> _deleteSelectedTasks() async {
    if (_isDeletingSelected || _selectedTaskIds.isEmpty) return;
    final selectedTasks = _allTasks
        .where((t) => _selectedTaskIds.contains(TaskSelectionHelper.taskIdOf(t)))
        .toList();
    if (selectedTasks.isEmpty) return;

    final deleted = await TaskSelectionHelper.confirmAndDeleteTasks(
      context,
      selectedTasks: selectedTasks,
      onConfirmed: () {
        if (mounted) setState(() => _isDeletingSelected = true);
      },
    );
    if (!mounted) return;
    if (deleted) {
      final deletedSet = selectedTasks.map(TaskSelectionHelper.taskIdOf).toSet();
      setState(() {
        _isDeletingSelected = false;
        _isSelectionMode = false;
        _selectedTaskIds.clear();
        _selectionAnchorId = null;
        _allTasks = _allTasks
            .where((t) => !deletedSet.contains(TaskSelectionHelper.taskIdOf(t)))
            .toList();
      });
      unawaited(_loadTasks(silent: true));
    } else {
      setState(() => _isDeletingSelected = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final userRole = ref.watch(authProvider).currentUser?.role;
    final canEdit = userRole?.canEdit ?? false;
    final canDelete = userRole?.canDelete ?? false;
    final liveProjects = ref.watch(projectsProvider).asData?.value;
    if (liveProjects != null) {
      for (final p in liveProjects) {
        final pid = (p['id'] ?? p['_id'] ?? '').toString();
        if (pid.isNotEmpty) _projectsById[pid] = p;
      }
    }

    final openTasks = _allTasks
        .where((t) => t['status'] != 'completed')
        .toList();
    final doneTasks = _allTasks
        .where((t) => t['status'] == 'completed')
        .toList();

    final distinctProjectIds = _allTasks
        .map(_projectIdFor)
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();

    final baseList = switch (_tabController.index) {
      1 => openTasks,
      2 => doneTasks,
      _ => _allTasks,
    };

    final visibleTasks = _selectedProjectFilter == 'all'
        ? baseList
        : baseList
              .where((t) => _projectIdFor(t) == _selectedProjectFilter)
              .toList();

    final isWide = MediaQuery.sizeOf(context).width >= 640;

    return PopScope(
      canPop: !_isSelectionMode,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isSelectionMode) {
          _exitSelectionMode();
        }
      },
      child: CallbackShortcuts(
        bindings: _isSelectionMode
            ? {
                const SingleActivator(LogicalKeyboardKey.escape):
                    _exitSelectionMode,
              }
            : {},
        child: Scaffold(
      appBar: AppBar(
        title: Text(l.myTasksTitle),
        actions: [
          if (canDelete && visibleTasks.isNotEmpty && !_isSelectionMode) ...[
            if (isWide)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 40),
                  ),
                  onPressed: () => _enterSelectionMode(),
                  icon: const Icon(Icons.check_box_outlined, size: 18),
                  label: Text(l.selectTasksBtn),
                ),
              )
            else
              IconButton(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                tooltip: l.selectTasksBtn,
                icon: const Icon(Icons.check_box_outlined),
                onPressed: () => _enterSelectionMode(),
              ),
          ],
          IconButton(
            tooltip: l.refresh,
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadTasks,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(text: l.filterAllCount(_allTasks.length)),
            Tab(text: l.openTasksTab(openTasks.length)),
            Tab(text: l.doneTasksTab(doneTasks.length)),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null && _allTasks.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l.connectionError,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(_loadError!, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: _loadTasks, child: Text(l.retry)),
                  ],
                ),
              ),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: Column(
                  children: [
                    if (_isSelectionMode)
                      TaskSelectionBar(
                        selectedCount: _selectedTaskIds.length,
                        allVisibleSelected:
                            TaskSelectionHelper.areAllVisibleSelected(
                              _selectedTaskIds,
                              visibleTasks,
                            ),
                        isDeleting: _isDeletingSelected,
                        onCancel: _exitSelectionMode,
                        onToggleSelectAll: () => setState(() {
                          TaskSelectionHelper.toggleSelectAllVisible(
                            _selectedTaskIds,
                            visibleTasks,
                          );
                        }),
                        onDeleteSelected: _deleteSelectedTasks,
                      ),
                    if (distinctProjectIds.length > 1)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                        decoration: BoxDecoration(
                          color: cs.surface,
                          border: Border(
                            bottom: BorderSide(
                              color: AppTheme.outlineColor(context),
                            ),
                          ),
                        ),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              ChoiceChip(
                                label: Text(l.filterAll),
                                selected: _selectedProjectFilter == 'all',
                                onSelected: (sel) {
                                  if (sel) {
                                    setState(
                                      () => _selectedProjectFilter = 'all',
                                    );
                                  }
                                },
                              ),
                              const SizedBox(width: 8),
                              ...distinctProjectIds.map((pid) {
                                final name =
                                    _projectsById[pid]?['name']?.toString() ??
                                    l.projectLabel;
                                return Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: ChoiceChip(
                                    label: Text(name),
                                    selected: _selectedProjectFilter == pid,
                                    onSelected: (sel) {
                                      if (sel) {
                                        setState(
                                          () => _selectedProjectFilter = pid,
                                        );
                                      }
                                    },
                                  ),
                                );
                              }),
                            ],
                          ),
                        ),
                      ),
                    Expanded(
                      child: SmoothTabSwitcher(
                        child: visibleTasks.isEmpty
                            ? RefreshIndicator(
                                key: ValueKey(
                                  'empty_${_tabController.index}_$_selectedProjectFilter',
                                ),
                                onRefresh: _loadTasks,
                                child: ListView(
                                  children: [
                                    const SizedBox(height: 80),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 24,
                                      ),
                                      child: Center(
                                        child: Column(
                                          children: [
                                            Icon(
                                              Icons.task_alt_rounded,
                                              size: 48,
                                              color: cs.onSurfaceVariant,
                                            ),
                                            const SizedBox(height: 12),
                                            Text(
                                              _allTasks.isEmpty
                                                  ? l.noAssignedTasksTitle
                                                  : l.noTasksInFilterTitle,
                                              textAlign: TextAlign.center,
                                              style: Theme.of(
                                                context,
                                              ).textTheme.titleMedium,
                                            ),
                                            if (_allTasks.isEmpty) ...[
                                              const SizedBox(height: 6),
                                              Text(
                                                l.noAssignedTasksSubtitle,
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  color: cs.onSurfaceVariant,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : RefreshIndicator(
                                key: ValueKey(
                                  'tasks_${_tabController.index}_$_selectedProjectFilter',
                                ),
                                onRefresh: _loadTasks,
                                child: LayoutBuilder(
                                  builder: (context, constraints) {
                                    if (constraints.maxWidth >= 820) {
                                      final itemWidth =
                                          (constraints.maxWidth - 48) / 2;
                                      return ListView(
                                        padding: const EdgeInsets.all(20),
                                        children: [
                                          Wrap(
                                            spacing: 12,
                                            runSpacing: 12,
                                            children: [
                                              for (int idx = 0;
                                                  idx < visibleTasks.length;
                                                  idx++)
                                                SizedBox(
                                                  width: itemWidth,
                                                  child: StaggeredEntrance(
                                                    index: idx,
                                                    child: _buildTaskCard(
                                                      visibleTasks[idx],
                                                      visibleTasks,
                                                      canEdit,
                                                      canDelete,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ],
                                      );
                                    }

                                    return ListView.separated(
                                      padding: const EdgeInsets.all(16),
                                      itemCount: visibleTasks.length,
                                      separatorBuilder: (_, _) =>
                                          const SizedBox(height: 10),
                                      itemBuilder: (context, idx) =>
                                          _buildTaskCard(
                                            visibleTasks[idx],
                                            visibleTasks,
                                            canEdit,
                                            canDelete,
                                          ),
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
    ),
    ),
    );
  }

  Widget _buildTaskCard(
    Map<String, dynamic> task,
    List<Map<String, dynamic>> visibleTasks,
    bool canEdit,
    bool canDelete,
  ) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final taskId = TaskSelectionHelper.taskIdOf(task);
    final isSelected = _selectedTaskIds.contains(taskId);
    final status = (task['status'] ?? 'todo').toString();
    final isDone = status == 'completed';
    final title = (task['title'] ?? l.untitled).toString();
    final projectName = _projectNameFor(task);
    final accent = _projectColorFor(task, cs.primary);
    final location = TaskViewHelpers.locationLabel(context, task);
    final subtasks = (task['subtasks'] as List?) ?? [];
    final doneSub = subtasks
        .where((s) => s is Map && s['status'] == 'completed')
        .length;

    final dueDt = DateTime.tryParse(
      (task['due_date'] ?? '').toString(),
    )?.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dueDay = dueDt != null
        ? DateTime(dueDt.year, dueDt.month, dueDt.day)
        : null;
    final isOverdue = !isDone && dueDay != null && dueDay.isBefore(today);
    final isDueToday = !isDone && dueDay != null && dueDay == today;

    return AppCard(
      padding: const EdgeInsets.fromLTRB(10, 12, 14, 12),
      accentBandColor: accent,
      accentBandSide: AppCardAccentSide.left,
      selected: _isSelectionMode && isSelected,
      onTap: _isSelectionMode
          ? () => _toggleTaskSelection(task, visibleTasks)
          : () => _openTaskDetail(task),
      onLongPress: canDelete
          ? () {
              if (_isSelectionMode) {
                _toggleTaskSelection(task, visibleTasks);
              } else {
                _enterSelectionMode(task);
              }
            }
          : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_isSelectionMode)
            SizedBox(
              width: 48,
              height: 48,
              child: Checkbox(
                value: isSelected,
                onChanged: (_) => _toggleTaskSelection(task, visibleTasks),
              ),
            )
          else
            IconButton(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              icon: Icon(
                isDone
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: TaskViewHelpers.statusColor(context, status),
              ),
              onPressed: canEdit ? () => _toggleTaskStatus(task) : null,
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$projectName · $location',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          decoration: isDone
                              ? TextDecoration.lineThrough
                              : null,
                          color: isDone ? cs.onSurfaceVariant : cs.onSurface,
                        ),
                      ),
                    ),
                    AudioReadAloudButton(
                      text: title,
                      translations: task['translations'] is Map
                          ? Map<String, dynamic>.from(
                              task['translations'] as Map,
                            )
                          : null,
                      iconSize: 18,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (subtasks.isNotEmpty)
                      Text(
                        l.stepsProgressLabel(doneSub, subtasks.length),
                        style: AppTheme.tabular(
                          TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                        ),
                      ),
                    if (dueDt != null)
                      Text(
                        isOverdue
                            ? l.overdueBadge
                            : (isDueToday
                                  ? l.dueTodayBadge
                                  : l.dueOnDate(
                                      DateFormat('dd MMM').format(dueDt),
                                    )),
                        style: AppTheme.tabular(
                          TextStyle(
                            fontSize: 12,
                            fontWeight: (isOverdue || isDueToday)
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: isOverdue
                                ? AppTheme.statusDanger(context)
                                : (isDueToday
                                      ? AppTheme.statusWarning(context)
                                      : cs.onSurfaceVariant),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
