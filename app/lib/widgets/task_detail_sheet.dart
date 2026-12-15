import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../l10n/app_localizations.dart';
import '../services/api_client.dart';
import '../services/platform_utils.dart';
import '../state/auth_provider.dart';
import '../state/projects_provider.dart';
import '../theme/app_theme.dart';
import 'assignee_selector.dart';
import 'audio_read_aloud_button.dart';
import 'progress_photo_space.dart';
import 'task_attachments_widget.dart';
import 'task_dependency_badge.dart';
import 'task_form_sheet.dart';
import 'task_material_workflow.dart';
import 'task_reminders_sheet.dart';
import 'task_selection_bar.dart';

/// Shared task formatting utilities across list, board, detail, and calendar views.
class TaskViewHelpers {
  static String statusLabel(BuildContext context, String status) {
    final l = AppLocalizations.of(context)!;
    switch (status) {
      case 'completed':
        return l.statusCompleted;
      case 'in_progress':
        return l.statusInProgress;
      default:
        return l.statusPending;
    }
  }

  static Color statusColor(BuildContext context, String status) {
    final cs = Theme.of(context).colorScheme;
    switch (status) {
      case 'completed':
        return AppTheme.statusSuccess(context);
      case 'in_progress':
        return AppTheme.statusWarning(context);
      default:
        return cs.onSurfaceVariant;
    }
  }

  static String priorityLabel(BuildContext context, String priority) {
    final l = AppLocalizations.of(context)!;
    switch (priority.toLowerCase()) {
      case 'high':
        return l.priorityHigh;
      case 'low':
        return l.priorityLow;
      default:
        return l.priorityMedium;
    }
  }

  static String locationLabel(BuildContext context, Map<String, dynamic> task) {
    final l = AppLocalizations.of(context)!;
    final flat = task['flat'];
    if (flat is Map) {
      final flatNum = (flat['flat_number'] ?? '').toString().trim();
      if (flatNum.isNotEmpty) {
        return flat['area_type'] == 'common_area'
            ? flatNum
            : '${l.flat} $flatNum';
      }
    }
    final areaName = (task['area_name'] ?? '').toString().trim();
    if (areaName.isNotEmpty) return areaName;
    if (task['area_type'] == 'common_area') return l.commonAreaLabel;
    return l.projectWideLabel;
  }

  static String resolveProjectName(
    WidgetRef ref,
    String projectId, {
    String? fallback,
  }) {
    if (fallback != null && fallback.trim().isNotEmpty) return fallback;
    final projects = ref.watch(projectsProvider).value ?? const [];
    for (final p in projects) {
      if (p['id']?.toString() == projectId) {
        final name = p['name']?.toString().trim();
        if (name != null && name.isNotEmpty) return name;
      }
    }
    return 'SiteSync';
  }
}

/// Unified task detail view opened from Tasks tab, Flat checklist, My Tasks,
/// and Calendar so every surface offers the complete set of field actions.
class TaskDetailSheet extends ConsumerStatefulWidget {
  final Map<String, dynamic> initialTask;
  final String projectId;
  final String projectName;
  final List<dynamic> allTasks;
  final List<dynamic> flats;
  final List<dynamic> milestones;
  final List<dynamic> assignableUsers;
  final VoidCallback? onUpdated;

  const TaskDetailSheet({
    super.key,
    required this.initialTask,
    required this.projectId,
    required this.projectName,
    this.allTasks = const [],
    this.flats = const [],
    this.milestones = const [],
    this.assignableUsers = const [],
    this.onUpdated,
  });

  /// Opens [TaskDetailSheet] via [AppTheme.showAdaptiveSheet].
  static Future<void> show(
    BuildContext context, {
    required Map<String, dynamic> task,
    required String projectId,
    String? projectName,
    List<dynamic> allTasks = const [],
    List<dynamic> flats = const [],
    List<dynamic> milestones = const [],
    List<dynamic> assignableUsers = const [],
    VoidCallback? onUpdated,
  }) {
    return AppTheme.showAdaptiveSheet<void>(
      context: context,
      maxWidth: 680,
      builder: (_) => TaskDetailSheet(
        initialTask: Map<String, dynamic>.from(task),
        projectId: projectId,
        projectName: projectName ?? '',
        allTasks: allTasks,
        flats: flats,
        milestones: milestones,
        assignableUsers: assignableUsers,
        onUpdated: onUpdated,
      ),
    );
  }

  @override
  ConsumerState<TaskDetailSheet> createState() => _TaskDetailSheetState();
}

class _TaskDetailSheetState extends ConsumerState<TaskDetailSheet> {
  late Map<String, dynamic> _task;
  final TextEditingController _stepController = TextEditingController();
  List<dynamic> _users = [];
  bool _isBusy = false;

  String get _taskId => (_task['id'] ?? _task['_id'] ?? '').toString();

  @override
  void initState() {
    super.initState();
    _task = Map<String, dynamic>.from(widget.initialTask);
    _users = widget.assignableUsers;
    _reloadTask();
    if (_users.isEmpty) {
      _loadAssignableUsers();
    }
  }

  @override
  void dispose() {
    _stepController.dispose();
    super.dispose();
  }

  Future<void> _reloadTask() async {
    if (_taskId.isEmpty) return;
    try {
      final res = await apiClient.get('/tasks/$_taskId');
      if (mounted && res.data is Map) {
        setState(() {
          _task = Map<String, dynamic>.from(res.data as Map);
        });
      }
    } catch (_) {
      // Keep initial snapshot if single-task fetch fails.
    }
  }

  Future<void> _loadAssignableUsers() async {
    try {
      final res = await apiClient.get('/users/assignable');
      if (mounted && res.data is List) {
        setState(() => _users = List<dynamic>.from(res.data as List));
      }
    } catch (_) {}
  }

  Future<void> _updateStatus(String newStatus) async {
    final current = (_task['status'] ?? 'todo').toString();
    if (current == newStatus || _isBusy) return;

    if (current == 'todo' && newStatus != 'todo') {
      final ok = await TaskDependencyBadge.confirmIfDependencyPending(
        context,
        task: _task,
        allTasks: widget.allTasks,
      );
      if (!ok || !mounted) return;
    }

    setState(() {
      _isBusy = true;
      _task['status'] = newStatus;
    });

    try {
      await apiClient.patch('/tasks/$_taskId', data: {'status': newStatus});
      if (newStatus == 'completed' && !kIsWeb) {
        await TaskAttachmentsWidget.deleteLocalFiles(_taskId);
      }
      await _reloadTask();
      widget.onUpdated?.call();
    } catch (e) {
      if (mounted) {
        setState(() => _task['status'] = current);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(extractErrorMessage(e))));
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _editAssignees() async {
    if (_users.isEmpty) {
      await _loadAssignableUsers();
    }
    if (!mounted) return;

    final rawIds =
        (_task['assigned_user_ids'] as List?)
            ?.map((e) => e.toString())
            .toList() ??
        [];
    final assigneesList = (_task['assignees'] as List?) ?? [];
    final currentIds = rawIds.isNotEmpty
        ? rawIds
        : assigneesList.isNotEmpty
        ? assigneesList
              .map((a) => AssigneeSelector.getUserId(a))
              .where((id) => id.isNotEmpty)
              .toList()
        : (_task['assigned_to'] != null
              ? [_task['assigned_to'].toString()]
              : <String>[]);

    final updated = await AssigneeSelector.showPicker(
      context,
      users: _users,
      initialSelectedIds: currentIds,
    );
    if (updated == null || !mounted) return;

    try {
      await apiClient.patch(
        '/tasks/$_taskId',
        data: {'assignedUserIds': updated},
      );
      await _reloadTask();
      widget.onUpdated?.call();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(extractErrorMessage(e))));
      }
    }
  }

  Future<void> _toggleSubtask(String subtaskId, String currentStatus) async {
    final newStatus = currentStatus == 'completed' ? 'todo' : 'completed';
    try {
      await apiClient.patch(
        '/tasks/$_taskId/subtasks/$subtaskId',
        data: {'status': newStatus},
      );
      await _reloadTask();
      widget.onUpdated?.call();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(extractErrorMessage(e))));
      }
    }
  }

  Future<void> _addSubtask() async {
    final title = _stepController.text.trim();
    if (title.isEmpty) return;
    _stepController.clear();
    try {
      await apiClient.post('/tasks/$_taskId/subtasks', data: {'title': title});
      await _reloadTask();
      widget.onUpdated?.call();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(extractErrorMessage(e))));
      }
    }
  }

  Future<void> _showAddNoteDialog() async {
    final l = AppLocalizations.of(context)!;
    final controller = TextEditingController();
    bool needsFollowUp = false;
    bool submitting = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => ModalDisposeScope(
        disposables: [controller],
        child: StatefulBuilder(
          builder: (dCtx, setDialogState) => AlertDialog(
            title: Text(l.addNoteBtn),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: controller,
                  maxLines: 3,
                  autofocus: true,
                  decoration: InputDecoration(
                    hintText: l.noteHint,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: needsFollowUp,
                  onChanged: (v) => setDialogState(() => needsFollowUp = v),
                  title: Text(l.markNeedsFollowUp),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: submitting ? null : () => Navigator.pop(ctx),
                child: Text(l.cancel),
              ),
              FilledButton(
                onPressed: submitting
                    ? null
                    : () async {
                        final text = controller.text.trim();
                        if (text.isEmpty) return;
                        setDialogState(() => submitting = true);
                        try {
                          await apiClient.post(
                            '/tasks/$_taskId/notes',
                            data: {
                              'content': text,
                              'needs_follow_up': needsFollowUp,
                            },
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                          await _reloadTask();
                          widget.onUpdated?.call();
                        } catch (e) {
                          setDialogState(() => submitting = false);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(extractErrorMessage(e))),
                            );
                          }
                        }
                      },
                child: Text(l.saveBtn),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showResolveNoteDialog(Map<String, dynamic> note) async {
    final l = AppLocalizations.of(context)!;
    final controller = TextEditingController();
    bool submitting = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => ModalDisposeScope(
        disposables: [controller],
        child: StatefulBuilder(
          builder: (dCtx, setDialogState) => AlertDialog(
            title: Text(l.resolveNoteTitle),
            content: TextField(
              controller: controller,
              maxLines: 3,
              autofocus: true,
              decoration: InputDecoration(
                hintText: l.resolutionHint,
                border: const OutlineInputBorder(),
              ),
            ),
            actions: [
              TextButton(
                onPressed: submitting ? null : () => Navigator.pop(ctx),
                child: Text(l.cancel),
              ),
              FilledButton(
                onPressed: submitting
                    ? null
                    : () async {
                        final text = controller.text.trim();
                        if (text.isEmpty) return;
                        setDialogState(() => submitting = true);
                        try {
                          await apiClient.patch(
                            '/tasks/$_taskId/notes/${note['id']}/resolve',
                            data: {'follow_up_note': text},
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                          await _reloadTask();
                          widget.onUpdated?.call();
                        } catch (e) {
                          setDialogState(() => submitting = false);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(extractErrorMessage(e))),
                            );
                          }
                        }
                      },
                child: Text(l.resolveNoteBtn),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openEditSheet() async {
    final saved = await TaskFormSheet.show(
      context,
      projectId: widget.projectId,
      existingTask: _task,
      flats: widget.flats,
      milestones: widget.milestones,
      assignableUsers: _users,
    );
    if (saved == true && mounted) {
      await _reloadTask();
      widget.onUpdated?.call();
    }
  }

  Future<void> _confirmDelete() async {
    final deleted = await TaskSelectionHelper.confirmAndDeleteTasks(
      context,
      selectedTasks: [_task],
    );
    if (deleted && mounted) {
      Navigator.pop(context);
      widget.onUpdated?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final user = ref.watch(authProvider).currentUser;
    final canEdit = user?.role.canEdit ?? false;
    final canDelete = user?.role.canDelete ?? false;
    final isAdmin = user?.role.isAdmin ?? false;

    final effectiveProjectName = TaskViewHelpers.resolveProjectName(
      ref,
      widget.projectId,
      fallback: widget.projectName,
    );

    final title = (_task['title'] ?? l.untitled).toString();
    final description = (_task['description'] ?? '').toString().trim();
    final status = (_task['status'] ?? 'todo').toString();
    final priority = (_task['priority'] ?? 'medium').toString();
    final milestoneName = (_task['milestone_name'] ?? '').toString().trim();
    final location = TaskViewHelpers.locationLabel(context, _task);
    final dueDt = DateTime.tryParse((_task['due_date'] ?? '').toString());
    final subtasks = (_task['subtasks'] as List?) ?? [];
    final completedSub = subtasks
        .where((s) => s is Map && s['status'] == 'completed')
        .length;
    final notes = (_task['notes'] as List?) ?? [];
    final assigneesList = (_task['assignees'] as List?) ?? [];
    final fallbackAssignee = _task['assignee'] as Map?;
    final attachments =
        (_task['attachments'] as List?)
            ?.whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList() ??
        [];

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _MetaBadge(icon: Icons.place_outlined, label: location),
                        if (milestoneName.isNotEmpty)
                          _MetaBadge(
                            icon: Icons.layers_outlined,
                            label: milestoneName,
                          ),
                        _MetaBadge(
                          icon: Icons.flag_outlined,
                          label: TaskViewHelpers.priorityLabel(
                            context,
                            priority,
                          ),
                        ),
                        if (dueDt != null)
                          _MetaBadge(
                            icon: Icons.event_outlined,
                            label: l.dueOnDate(
                              DateFormat('dd MMM yyyy').format(dueDt.toLocal()),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              AudioReadAloudButton(
                text: description.isNotEmpty ? '$title. $description' : title,
                translations: _task['translations'] is Map
                    ? Map<String, dynamic>.from(_task['translations'] as Map)
                    : null,
              ),
              if (canEdit)
                PopupMenuButton<String>(
                  tooltip: l.moreActionsLabel,
                  icon: const Icon(Icons.more_vert_rounded),
                  onSelected: (value) {
                    if (value == 'edit') {
                      _openEditSheet();
                    } else if (value == 'remind') {
                      TaskRemindersSheet.showSingleTaskReminderDialog(
                        context,
                        task: _task,
                        projectName: effectiveProjectName,
                      );
                    } else if (value == 'delete') {
                      _confirmDelete();
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'edit',
                      child: Row(
                        children: [
                          const Icon(Icons.edit_outlined, size: 18),
                          const SizedBox(width: 10),
                          Text(l.editTaskTitle),
                        ],
                      ),
                    ),
                    if (isAdmin)
                      PopupMenuItem(
                        value: 'remind',
                        child: Row(
                          children: [
                            const Icon(
                              Icons.notifications_active_outlined,
                              size: 18,
                            ),
                            const SizedBox(width: 10),
                            Text(l.notifyAndMessageTitle),
                          ],
                        ),
                      ),
                    if (canDelete)
                      PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: cs.error,
                            ),
                            const SizedBox(width: 10),
                            Text(l.delete, style: TextStyle(color: cs.error)),
                          ],
                        ),
                      ),
                  ],
                ),
              IconButton(
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                icon: const Icon(Icons.close_rounded),
                tooltip: l.closeBtn,
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),

          if (canEdit) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                  ),
                  onPressed: _openEditSheet,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: Text(l.editTaskTitle),
                ),
                if (canDelete)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      foregroundColor: cs.error,
                      side: BorderSide(color: cs.error.withValues(alpha: 0.45)),
                    ),
                    onPressed: _confirmDelete,
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: Text(l.deleteTask),
                  ),
              ],
            ),
          ],

          if (description.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              description,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],

          if (widget.allTasks.isNotEmpty) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: TaskDependencyBadge(
                task: _task,
                allTasks: widget.allTasks,
              ),
            ),
          ],

          const SizedBox(height: 16),

          // Status chips
          Text(
            l.statusLabel,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children:
                [
                  ('todo', l.statusPending),
                  ('in_progress', l.statusInProgress),
                  ('completed', l.statusCompleted),
                ].map((pair) {
                  return ChoiceChip(
                    label: Text(pair.$2),
                    selected: status == pair.$1,
                    onSelected: canEdit
                        ? (selected) {
                            if (selected) _updateStatus(pair.$1);
                          }
                        : null,
                  );
                }).toList(),
          ),

          const SizedBox(height: 16),

          // Assignees
          Container(
            padding: const EdgeInsets.all(12),
            decoration: AppTheme.cardDecoration(context, radius: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.group_outlined,
                      size: 18,
                      color: cs.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l.assignedToLabel,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (isAdmin)
                      TextButton(
                        onPressed: _editAssignees,
                        child: Text(l.editBtn),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                if (assigneesList.isNotEmpty)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: assigneesList.map((a) {
                      final name = AssigneeSelector.getUserName(a, l);
                      final role = AssigneeSelector.formatRole(
                        context,
                        AssigneeSelector.getUserRole(a),
                      );
                      return Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text(role.isNotEmpty ? '$name ($role)' : name),
                      );
                    }).toList(),
                  )
                else if (fallbackAssignee != null)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      AssigneeSelector.getUserName(fallbackAssignee, l),
                    ),
                  )
                else
                  Text(
                    l.unassignedLabel,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                if (isAdmin &&
                    (assigneesList.isNotEmpty || fallbackAssignee != null)) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 44),
                          ),
                          onPressed: () =>
                              TaskRemindersSheet.showSingleTaskReminderDialog(
                                context,
                                task: _task,
                                projectName: effectiveProjectName,
                              ),
                          icon: const Icon(
                            Icons.notifications_active_outlined,
                            size: 18,
                          ),
                          label: Text(l.sendNotificationBtn),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                          ),
                          onPressed: () {
                            final resolvedAssignees =
                                TaskRemindersSheet.extractAssignees(_task);
                            final withPhone = resolvedAssignees
                                .where(
                                  (a) => (a['phone'] ?? '')
                                      .toString()
                                      .replaceAll(RegExp(r'[^\d]'), '')
                                      .isNotEmpty,
                                )
                                .toList();
                            if (resolvedAssignees.length == 1 &&
                                withPhone.isNotEmpty) {
                              TaskRemindersSheet.launchTaskWhatsApp(
                                context,
                                task: _task,
                                assignee: withPhone.first,
                                projectName: effectiveProjectName,
                              );
                            } else {
                              TaskRemindersSheet.showSingleTaskReminderDialog(
                                context,
                                task: _task,
                                projectName: effectiveProjectName,
                              );
                            }
                          },
                          icon: const Icon(Icons.chat_outlined, size: 18),
                          label: Text(l.whatsappBtn),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Checklist Steps
          Row(
            children: [
              Icon(
                Icons.checklist_rounded,
                size: 18,
                color: cs.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l.checklistStepsLabel,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              if (subtasks.isNotEmpty)
                Text(
                  l.stepsProgressLabel(completedSub, subtasks.length),
                  style: AppTheme.tabular(
                    Theme.of(context).textTheme.bodySmall!.copyWith(
                      color: cs.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          if (subtasks.isNotEmpty) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: completedSub / subtasks.length,
                minHeight: 6,
              ),
            ),
            const SizedBox(height: 6),
            ...subtasks.map((st) {
              if (st is! Map) return const SizedBox.shrink();
              final stId = (st['id'] ?? st['_id'] ?? '').toString();
              final stDone = st['status'] == 'completed';
              return CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: stDone,
                title: Text(
                  (st['title'] ?? '').toString(),
                  style: TextStyle(
                    decoration: stDone ? TextDecoration.lineThrough : null,
                    color: stDone ? cs.onSurfaceVariant : null,
                  ),
                ),
                onChanged: canEdit && stId.isNotEmpty
                    ? (_) => _toggleSubtask(
                        stId,
                        (st['status'] ?? 'todo').toString(),
                      )
                    : null,
              );
            }),
          ],
          if (canEdit) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _stepController,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _addSubtask(),
                    decoration: InputDecoration(
                      hintText: l.addStepHint,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 52),
                  ),
                  onPressed: _addSubtask,
                  child: Text(l.addBtn),
                ),
              ],
            ),
          ],

          const SizedBox(height: 20),

          // Progress Photos
          ProgressPhotoSpace(
            projectId: widget.projectId,
            projectName: effectiveProjectName,
            taskId: _taskId,
            taskTitle: title,
            flatNumber: location,
            initialAttachments: attachments,
            dailyMediaLimit: (_task['daily_media_limit'] as num?)?.toInt() ?? 5,
            canUpload: canEdit,
            onPhotoAdded: () {
              _reloadTask();
              widget.onUpdated?.call();
            },
          ),

          const SizedBox(height: 20),

          // Site Notes & Follow-ups
          Row(
            children: [
              Icon(Icons.notes_rounded, size: 18, color: cs.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l.siteNotesTitle,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              if (canEdit)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: _showAddNoteDialog,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(l.addNoteBtn),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (notes.isEmpty)
            Text(
              l.noSiteNotesYet,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            )
          else
            ...notes.map((rawNote) {
              if (rawNote is! Map) return const SizedBox.shrink();
              final note = Map<String, dynamic>.from(rawNote);
              final needsFollowUp = note['needs_follow_up'] == true;
              final isPending = note['follow_up_status'] == 'pending';
              final followUpNote = (note['follow_up_note'] ?? '')
                  .toString()
                  .trim();
              final author =
                  note['author']?['name']?.toString().trim() ?? l.unknownUser;
              final warnColor = AppTheme.statusWarning(context);
              final okColor = AppTheme.statusSuccess(context);

              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: AppTheme.cardDecoration(
                    context,
                    radius: 10,
                    borderColor: needsFollowUp && isPending ? warnColor : null,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              author,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          if (needsFollowUp && isPending)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: warnColor.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                l.needsFollowUpBadge,
                                style: TextStyle(
                                  color: warnColor,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text((note['content'] ?? '').toString()),
                      if (followUpNote.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          '${l.resolvedLabel}: $followUpNote',
                          style: TextStyle(
                            fontSize: 12,
                            color: okColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      if (canEdit && needsFollowUp && isPending) ...[
                        const SizedBox(height: 6),
                        Align(
                          alignment: Alignment.centerRight,
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 40),
                            ),
                            onPressed: () => _showResolveNoteDialog(note),
                            child: Text(l.resolveNoteBtn),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),

          const SizedBox(height: 20),

          // Materials Section (lazy per open detail sheet, never N+1 in lists)
          TaskMaterialsSection(
            taskId: _taskId,
            taskTitle: title,
            projectId: widget.projectId,
            flatId: _task['flat_id']?.toString(),
            areaName: location,
            isAssigneeOrManager: canEdit,
          ),

          const SizedBox(height: 20),

          // Non-staged files & shared attachments
          TaskAttachmentsWidget(
            taskId: _taskId,
            canEdit: canEdit,
            excludeStagedPhotos: true,
          ),
        ],
      ),
    );
  }
}

class _MetaBadge extends StatelessWidget {
  final IconData icon;
  final String label;

  const _MetaBadge({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.secondarySurfaceColor(context),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.outlineColor(context)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: cs.onSurfaceVariant),
          const SizedBox(width: 5),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: cs.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
