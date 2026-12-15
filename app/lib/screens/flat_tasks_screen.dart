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
import '../state/unread_tracker_provider.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import '../widgets/ai_milestone_generator_sheet.dart';
import '../widgets/app_card.dart';
import '../widgets/assignee_selector.dart';
import '../widgets/audio_read_aloud_button.dart';
import '../widgets/sync_status_pill.dart';
import '../widgets/task_attachments_widget.dart';
import '../widgets/task_dependency_badge.dart';
import '../widgets/task_detail_sheet.dart';
import '../widgets/task_form_sheet.dart';
import '../widgets/task_selection_bar.dart';

/// Focused flat/area task checklist screen opening the unified [TaskDetailSheet].
class FlatTasksScreen extends ConsumerStatefulWidget {
  final String projectId;
  final String flatId;
  final String flatNumber;
  final bool isCommonArea;

  const FlatTasksScreen({
    super.key,
    required this.projectId,
    required this.flatId,
    required this.flatNumber,
    this.isCommonArea = false,
  });

  @override
  ConsumerState<FlatTasksScreen> createState() => _FlatTasksScreenState();
}

class _FlatTasksScreenState extends ConsumerState<FlatTasksScreen> {
  List<Map<String, dynamic>> _tasks = [];
  List<dynamic> _flats = [];
  List<dynamic> _milestones = [];
  List<dynamic> _users = [];
  bool _isLoading = true;
  String? _loadError;
  String _activeFilter = 'all';
  bool _isSelectionMode = false;
  bool _isDeletingSelected = false;
  final Set<String> _selectedTaskIds = {};
  String? _selectionAnchorId;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  Future<void> _loadInitialData({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = _tasks.isEmpty;
        _loadError = null;
      });
    }

    try {
      final responses = await Future.wait([
        apiClient.get(
          '/tasks?projectId=${widget.projectId}&flatId=${widget.flatId}',
        ),
        apiClient.get('/flats?projectId=${widget.projectId}'),
        apiClient.get('/milestones?projectId=${widget.projectId}'),
        apiClient
            .get('/users/assignable')
            .catchError((_) => apiClient.get('/users')),
      ]);

      if (!mounted) return;
      final loadedTasks = (responses[0].data as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

      setState(() {
        _tasks = loadedTasks;
        final validIds = loadedTasks
            .map(TaskSelectionHelper.taskIdOf)
            .where((id) => id.isNotEmpty)
            .toSet();
        _selectedTaskIds.removeWhere((id) => !validIds.contains(id));
        _flats = responses[1].data is List
            ? List<dynamic>.from(responses[1].data as List)
            : [];
        _milestones = responses[2].data is List
            ? List<dynamic>.from(responses[2].data as List)
            : [];
        _users = responses[3].data is List
            ? List<dynamic>.from(responses[3].data as List)
            : [];
        _isLoading = false;
      });

      final userId = ref.read(authProvider).currentUser?.id;
      if (userId != null) {
        await ref.read(unreadTrackerProvider.notifier).markFlatVisited(
          userId: userId,
          projectId: widget.projectId,
          flatId: widget.flatId,
          tasks: loadedTasks,
        );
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
        allTasks: _tasks,
      );
      if (!ok || !mounted) return;
    }

    final id = (task['id'] ?? task['_id'] ?? '').toString();
    if (id.isEmpty) return;

    final prevTasks = List<Map<String, dynamic>>.from(_tasks);
    setState(() {
      _tasks = _tasks.map((t) {
        final tid = (t['id'] ?? t['_id'] ?? '').toString();
        if (tid == id) return {...t, 'status': newStatus};
        return t;
      }).toList();
    });

    try {
      await apiClient.patch('/tasks/$id', data: {'status': newStatus});
      if (newStatus == 'completed' && !kIsWeb) {
        await TaskAttachmentsWidget.deleteLocalFiles(id);
      }
      unawaited(_loadInitialData(silent: true));
    } catch (e) {
      if (mounted) {
        setState(() => _tasks = prevTasks);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(extractErrorMessage(e))),
        );
      }
    }
  }

  Future<void> _openAddTaskSheet() async {
    final saved = await TaskFormSheet.show(
      context,
      projectId: widget.projectId,
      lockedFlatId: widget.isCommonArea ? null : widget.flatId,
      lockedCommonArea: widget.isCommonArea,
      initialAreaName: widget.flatNumber,
      flats: _flats,
      milestones: _milestones,
      assignableUsers: _users,
    );
    if (saved == true && mounted) {
      await _loadInitialData();
    }
  }

  void _openTaskDetail(Map<String, dynamic> task) {
    final projectName = TaskViewHelpers.resolveProjectName(
      ref,
      widget.projectId,
    );
    TaskDetailSheet.show(
      context,
      task: task,
      projectId: widget.projectId,
      projectName: projectName,
      allTasks: _tasks,
      flats: _flats,
      milestones: _milestones,
      assignableUsers: _users,
      onUpdated: _loadInitialData,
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
    final selectedTasks = _tasks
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
        _tasks = _tasks
            .where((t) => !deletedSet.contains(TaskSelectionHelper.taskIdOf(t)))
            .toList();
      });
      unawaited(_loadInitialData(silent: true));
    } else {
      setState(() => _isDeletingSelected = false);
    }
  }

  Future<void> _showReplicateTasksSheet() async {
    final l = AppLocalizations.of(context)!;
    final otherFlats = _flats
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .where((f) => f['id']?.toString() != widget.flatId)
        .toList();

    if (otherFlats.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.noOtherFlats)),
      );
      return;
    }

    final Set<String> selectedIds = {};
    bool submitting = false;

    await AppTheme.showAdaptiveSheet<void>(
      context: context,
      maxWidth: 520,
      builder: (ctx) => StatefulBuilder(
        builder: (sCtx, setSheetState) {
          final cs = Theme.of(sCtx).colorScheme;
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(sCtx).height * 0.78,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l.copyTasksToFlatsTitle,
                          style: Theme.of(sCtx)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      IconButton(
                        constraints:
                            const BoxConstraints(minWidth: 44, minHeight: 44),
                        icon: const Icon(Icons.close_rounded),
                        onPressed:
                            submitting ? null : () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  Text(
                    l.copyTasksToFlatsSubtitle,
                    style: Theme.of(sCtx).textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: otherFlats.length,
                      itemBuilder: (_, idx) {
                        final f = otherFlats[idx];
                        final id = f['id']?.toString() ?? '';
                        final numStr = (f['flat_number'] ?? '').toString();
                        final label = f['area_type'] == 'common_area'
                            ? numStr
                            : '${l.flat} $numStr';
                        return CheckboxListTile(
                          value: selectedIds.contains(id),
                          title: Text(label),
                          onChanged: submitting
                              ? null
                              : (checked) {
                                  setSheetState(() {
                                    if (checked == true) {
                                      selectedIds.add(id);
                                    } else {
                                      selectedIds.remove(id);
                                    }
                                  });
                                },
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    style:
                        FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                    onPressed: selectedIds.isEmpty || submitting
                        ? null
                        : () async {
                            setSheetState(() => submitting = true);
                            try {
                              await apiClient.post(
                                '/flats/${widget.flatId}/replicate-tasks',
                                data: {'targetFlatIds': selectedIds.toList()},
                              );
                              if (!ctx.mounted) return;
                              final messenger = ScaffoldMessenger.of(ctx);
                              Navigator.pop(ctx);
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    l.tasksCopiedCount(selectedIds.length),
                                  ),
                                ),
                              );
                            } catch (e) {
                              setSheetState(() => submitting = false);
                              if (sCtx.mounted) {
                                ScaffoldMessenger.of(sCtx).showSnackBar(
                                  SnackBar(
                                    content: Text(extractErrorMessage(e)),
                                  ),
                                );
                              }
                            }
                          },
                    child: submitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(l.copyToCountFlatsBtn(selectedIds.length)),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final userRole = ref.watch(authProvider).currentUser?.role;
    final canEdit = userRole?.canEdit ?? false;
    final canDelete = userRole?.canDelete ?? false;
    final isWide = MediaQuery.sizeOf(context).width >= 640;

    final totalTasks = _tasks.length;
    final completedTasks =
        _tasks.where((t) => t['status'] == 'completed').length;
    final progress = totalTasks > 0 ? completedTasks / totalTasks : 0.0;

    final visibleTasks = _tasks.where((t) {
      if (_activeFilter == 'completed') return t['status'] == 'completed';
      if (_activeFilter == 'pending') return t['status'] != 'completed';
      if (_activeFilter == 'follow_up') return t['needs_follow_up'] == true;
      return true;
    }).toList();

    final title = widget.isCommonArea
        ? widget.flatNumber
        : '${l.flat} ${widget.flatNumber}';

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
        title: Text(title),
        actions: [
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: SyncStatusPill(),
          ),
          if (canDelete && visibleTasks.isNotEmpty && !_isSelectionMode) ...[
            const SizedBox(width: 6),
            if (isWide)
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 44),
                ),
                onPressed: () => _enterSelectionMode(),
                icon: const Icon(Icons.check_box_outlined, size: 18),
                label: Text(l.selectTasksBtn),
              )
            else
              IconButton(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                tooltip: l.selectTasksBtn,
                icon: const Icon(Icons.check_box_outlined),
                onPressed: () => _enterSelectionMode(),
              ),
          ],
          if (canEdit && isWide && !_isSelectionMode) ...[
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: _openAddTaskSheet,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(l.addTaskBtn),
            ),
          ],
          if (canEdit && !_isSelectionMode)
            PopupMenuButton<String>(
              tooltip: l.moreActionsLabel,
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (value) {
                if (value == 'select') {
                  _enterSelectionMode();
                } else if (value == 'copy') {
                  _showReplicateTasksSheet();
                } else if (value == 'plan') {
                  AiMilestoneGeneratorSheet.show(
                    context,
                    projectId: widget.projectId,
                    flats: _flats
                        .whereType<Map>()
                        .map((e) => Map<String, dynamic>.from(e))
                        .toList(),
                    initialFlatId: widget.flatId,
                    onWorkflowApplied: _loadInitialData,
                  );
                } else if (value == 'refresh') {
                  _loadInitialData();
                }
              },
              itemBuilder: (_) => [
                if (canDelete && visibleTasks.isNotEmpty)
                  PopupMenuItem(
                    value: 'select',
                    child: Row(
                      children: [
                        const Icon(Icons.check_box_outlined, size: 18),
                        const SizedBox(width: 10),
                        Text(l.selectTasksBtn),
                      ],
                    ),
                  ),
                if (_tasks.isNotEmpty)
                  PopupMenuItem(
                    value: 'copy',
                    child: Row(
                      children: [
                        const Icon(Icons.copy_all_rounded, size: 18),
                        const SizedBox(width: 10),
                        Text(l.copyToFlatsMenu),
                      ],
                    ),
                  ),
                PopupMenuItem(
                  value: 'plan',
                  child: Row(
                    children: [
                      const Icon(Icons.playlist_add_check_rounded, size: 18),
                      const SizedBox(width: 10),
                      Text(l.suggestWorkPlanMenu),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'refresh',
                  child: Row(
                    children: [
                      const Icon(Icons.refresh_rounded, size: 18),
                      const SizedBox(width: 10),
                      Text(l.refresh),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null && _tasks.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_loadError!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: _loadInitialData,
                          child: Text(l.retry),
                        ),
                      ],
                    ),
                  ),
                )
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 960),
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
                        // Summary + Filter bar
                        Container(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                          decoration: BoxDecoration(
                            color: cs.surface,
                            border: Border(
                              bottom: BorderSide(
                                color: AppTheme.outlineColor(context),
                              ),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    l.flatProgressSummary(
                                      completedTasks,
                                      totalTasks,
                                    ),
                                    style: AppTheme.tabular(
                                      Theme.of(context)
                                          .textTheme
                                          .titleSmall!
                                          .copyWith(fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                  Text(
                                    '${(progress * 100).round()}%',
                                    style: AppTheme.tabular(
                                      TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: cs.primary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: progress,
                                  minHeight: 6,
                                ),
                              ),
                              const SizedBox(height: 10),
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    _filterChip('all', l.filterAll),
                                    const SizedBox(width: 8),
                                    _filterChip('pending', l.filterPending),
                                    const SizedBox(width: 8),
                                    _filterChip('follow_up', l.filterFollowUp),
                                    const SizedBox(width: 8),
                                    _filterChip('completed', l.statusCompleted),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: SmoothTabSwitcher(
                            child: visibleTasks.isEmpty
                                ? RefreshIndicator(
                                    key: ValueKey('empty_$_activeFilter'),
                                    onRefresh: _loadInitialData,
                                    child: ListView(
                                      children: [
                                        const SizedBox(height: 80),
                                        Center(
                                          child: Text(
                                            l.noTasksYet,
                                            style: TextStyle(
                                              color: cs.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                : RefreshIndicator(
                                    key: ValueKey('tasks_$_activeFilter'),
                                    onRefresh: _loadInitialData,
                                    child: ListView.separated(
                                      padding: const EdgeInsets.fromLTRB(
                                        16,
                                        16,
                                        16,
                                        96,
                                      ),
                                      itemCount: visibleTasks.length,
                                      separatorBuilder: (_, _) =>
                                          const SizedBox(height: 10),
                                      itemBuilder: (context, idx) =>
                                          _buildTaskRow(
                                            visibleTasks[idx],
                                            visibleTasks,
                                            canEdit,
                                            canDelete,
                                          ),
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
      floatingActionButton: (canEdit && !isWide && !_isSelectionMode)
          ? FloatingActionButton.extended(
              onPressed: _openAddTaskSheet,
              icon: const Icon(Icons.add_rounded),
              label: Text(l.addTaskBtn),
            )
          : null,
    ),
    ),
    );
  }

  Widget _filterChip(String key, String label) {
    return ChoiceChip(
      label: Text(label),
      selected: _activeFilter == key,
      onSelected: (selected) {
        if (selected) setState(() => _activeFilter = key);
      },
    );
  }

  Widget _buildTaskRow(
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
    final milestone = (task['milestone_name'] ?? '').toString().trim();
    final subtasks = (task['subtasks'] as List?) ?? [];
    final doneSub =
        subtasks.where((s) => s is Map && s['status'] == 'completed').length;
    final needsFollowUp = task['needs_follow_up'] == true;
    final dueDt = DateTime.tryParse((task['due_date'] ?? '').toString());
    final assignees = (task['assignees'] as List?) ?? [];
    final assigneeName = assignees.isNotEmpty
        ? AssigneeSelector.getUserName(assignees.first, l)
        : (task['assignee'] != null
              ? AssigneeSelector.getUserName(task['assignee'], l)
              : '');

    return AppCard(
      padding: const EdgeInsets.fromLTRB(8, 12, 12, 12),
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
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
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
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (milestone.isNotEmpty)
                      Text(
                        milestone,
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    if (assigneeName.isNotEmpty)
                      Text(
                        '· $assigneeName',
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    if (subtasks.isNotEmpty)
                      Text(
                        '· ${l.stepsProgressLabel(doneSub, subtasks.length)}',
                        style: AppTheme.tabular(
                          TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                        ),
                      ),
                    if (dueDt != null)
                      Text(
                        '· ${DateFormat('dd MMM').format(dueDt.toLocal())}',
                        style: AppTheme.tabular(
                          TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                        ),
                      ),
                    if (needsFollowUp)
                      Text(
                        '· ${l.needsFollowUpBadge}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.statusWarning(context),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                TaskDependencyBadge(task: task, allTasks: _tasks),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant),
        ],
      ),
    );
  }
}
