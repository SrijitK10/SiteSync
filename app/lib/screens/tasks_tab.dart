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
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import '../widgets/ai_milestone_generator_sheet.dart';
import '../widgets/app_card.dart';
import '../widgets/app_text_field.dart';
import '../widgets/assignee_selector.dart';
import '../widgets/audio_read_aloud_button.dart';
import '../widgets/sync_status_pill.dart';
import '../widgets/task_attachments_widget.dart';
import '../widgets/task_dependency_badge.dart';
import '../widgets/task_detail_sheet.dart';
import '../widgets/task_form_sheet.dart';
import '../widgets/task_reminders_sheet.dart';
import '../widgets/task_selection_bar.dart';

/// Project Tasks tab: defaults to Checklist view for field supervisors and puts
/// Board View, Manage Phases, Suggest Work Plan, and Reminders under More.
class TasksTab extends ConsumerStatefulWidget {
  final String projectId;

  const TasksTab({super.key, required this.projectId});

  @override
  ConsumerState<TasksTab> createState() => _TasksTabState();
}

class _TasksTabState extends ConsumerState<TasksTab> {
  final TextEditingController _searchController = TextEditingController();

  List<dynamic> _flats = [];
  List<dynamic> _projectTasks = [];
  List<dynamic> _milestones = [];
  List<dynamic> _users = [];

  bool _isLoading = true;
  String? _loadError;
  bool _isBoardView = false;
  bool _viewInitialized = false;
  String _selectedAreaFilter = 'all';
  String _selectedStatusFilter = 'all';
  String _searchQuery = '';
  bool _isSelectionMode = false;
  bool _isDeletingSelected = false;
  final Set<String> _selectedTaskIds = {};
  String? _selectionAnchorId;

  @override
  void initState() {
    super.initState();
    _refreshData();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_viewInitialized) {
      _viewInitialized = true;
      final role = ref.read(authProvider).currentUser?.role;
      // Non-technical field supervisors start in Checklist mode; admins can still switch via More.
      _isBoardView = false;
      if (role != null && role.isAdmin) {
        _isBoardView = false;
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refreshData({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = _projectTasks.isEmpty;
        _loadError = null;
      });
    }
    try {
      final responses = await Future.wait([
        apiClient.get('/flats?projectId=${widget.projectId}'),
        apiClient.get('/tasks?projectId=${widget.projectId}'),
        apiClient.get('/milestones?projectId=${widget.projectId}'),
        apiClient
            .get('/users/assignable')
            .catchError((_) => apiClient.get('/users'))
            .catchError(
              (_) => apiClient.get('/flats?projectId=${widget.projectId}'),
            ),
      ]);

      if (!mounted) return;
      setState(() {
        _flats = responses[0].data is List
            ? List<dynamic>.from(responses[0].data as List)
            : [];
        _projectTasks = responses[1].data is List
            ? List<dynamic>.from(responses[1].data as List)
            : [];
        _milestones = responses[2].data is List
            ? List<dynamic>.from(responses[2].data as List)
            : [];
        final usersData = responses[3].data;
        if (usersData is List &&
            usersData.isNotEmpty &&
            usersData.first is Map &&
            (usersData.first as Map).containsKey('flat_number')) {
          _users = [];
        } else {
          _users = usersData is List ? List<dynamic>.from(usersData) : [];
        }
        final validIds = _projectTasks
            .whereType<Map>()
            .map((t) => TaskSelectionHelper.taskIdOf(Map<String, dynamic>.from(t)))
            .where((id) => id.isNotEmpty)
            .toSet();
        _selectedTaskIds.removeWhere((id) => !validIds.contains(id));
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadError = extractErrorMessage(e);
        });
      }
    }
  }

  Future<void> _updateTaskStatus(
    Map<String, dynamic> task,
    String targetStatus,
  ) async {
    final current = (task['status'] ?? 'todo').toString();
    if (current == targetStatus) return;

    if (current == 'todo' && targetStatus != 'todo') {
      final ok = await TaskDependencyBadge.confirmIfDependencyPending(
        context,
        task: task,
        allTasks: _projectTasks,
      );
      if (!ok || !mounted) return;
    }

    final taskId = (task['id'] ?? task['_id'] ?? '').toString();
    if (taskId.isEmpty) return;

    final prevTasks = List<dynamic>.from(_projectTasks);
    setState(() {
      _projectTasks = _projectTasks.map((t) {
        if (t is Map && (t['id'] ?? t['_id'])?.toString() == taskId) {
          return {...t, 'status': targetStatus};
        }
        return t;
      }).toList();
    });

    try {
      await apiClient.patch('/tasks/$taskId', data: {'status': targetStatus});
      if (targetStatus == 'completed' && !kIsWeb) {
        await TaskAttachmentsWidget.deleteLocalFiles(taskId);
      }
      unawaited(_refreshData(silent: true));
    } catch (e) {
      if (mounted) {
        setState(() => _projectTasks = prevTasks);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(extractErrorMessage(e))));
      }
    }
  }

  Future<void> _openCreateTask({String? defaultStatus}) async {
    final saved = await TaskFormSheet.show(
      context,
      projectId: widget.projectId,
      defaultStatus: defaultStatus,
      flats: _flats,
      milestones: _milestones,
      assignableUsers: _users,
    );
    if (saved == true && mounted) {
      await _refreshData();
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
      allTasks: _projectTasks,
      flats: _flats,
      milestones: _milestones,
      assignableUsers: _users,
      onUpdated: _refreshData,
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
    final selectedTasks = _projectTasks
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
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
        _projectTasks = _projectTasks
            .where(
              (t) => !(t is Map &&
                  deletedSet.contains(
                    TaskSelectionHelper.taskIdOf(Map<String, dynamic>.from(t)),
                  )),
            )
            .toList();
      });
      unawaited(_refreshData(silent: true));
    } else {
      setState(() => _isDeletingSelected = false);
    }
  }

  Future<void> _seedDefaultPhases() async {
    try {
      await apiClient.post(
        '/milestones/seed-defaults',
        data: {'projectId': widget.projectId},
      );
      await _refreshData();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(extractErrorMessage(e))));
      }
    }
  }

  Future<void> _showAddPhaseDialog() async {
    final l = AppLocalizations.of(context)!;
    final nameController = TextEditingController();
    final descController = TextEditingController();
    bool submitting = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => ModalDisposeScope(
        disposables: [nameController, descController],
        child: StatefulBuilder(
          builder: (dCtx, setDialogState) => AlertDialog(
            title: Text(l.addPhaseBtn),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppTextField(
                  label: l.phaseNameLabel,
                  hint: l.phaseNameHint,
                  controller: nameController,
                ),
                const SizedBox(height: 12),
                AppTextField(
                  label: l.notesLabel,
                  hint: l.notesHint,
                  controller: descController,
                  maxLines: 2,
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
                        final title = nameController.text.trim();
                        if (title.isEmpty) return;
                        setDialogState(() => submitting = true);
                        try {
                          final res = await apiClient.post(
                            '/milestones',
                            data: {
                              'projectId': widget.projectId,
                              'title': title,
                              'description':
                                  descController.text.trim().isNotEmpty
                                  ? descController.text.trim()
                                  : null,
                              'status': 'pending',
                            },
                          );
                          if (res.data is Map && mounted) {
                            setState(() {
                              _milestones = [
                                ..._milestones,
                                Map<String, dynamic>.from(res.data as Map),
                              ];
                            });
                          }
                          if (ctx.mounted) Navigator.pop(ctx);
                          unawaited(_refreshData(silent: true));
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

  Future<void> _showManagePhasesSheet() async {
    final l = AppLocalizations.of(context)!;
    final userRole = ref.read(authProvider).currentUser?.role;
    final canEdit = userRole?.canEdit ?? false;
    final canDelete = userRole?.canDelete ?? false;

    await AppTheme.showAdaptiveSheet<void>(
      context: context,
      maxWidth: 560,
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
                          l.phasesTitle,
                          style: Theme.of(sCtx).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (canEdit)
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 42),
                          ),
                          onPressed: () async {
                            await _showAddPhaseDialog();
                            setSheetState(() {});
                          },
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: Text(l.addPhaseBtn),
                        ),
                      const SizedBox(width: 4),
                      IconButton(
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Flexible(
                    child: _milestones.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  l.noPhasesYet,
                                  style: TextStyle(color: cs.onSurfaceVariant),
                                ),
                                if (canEdit) ...[
                                  const SizedBox(height: 12),
                                  OutlinedButton.icon(
                                    onPressed: () async {
                                      await _seedDefaultPhases();
                                      setSheetState(() {});
                                    },
                                    icon: const Icon(
                                      Icons.auto_fix_high_rounded,
                                    ),
                                    label: Text(l.loadDefaultPhases),
                                  ),
                                ],
                              ],
                            ),
                          )
                        : ListView.separated(
                            shrinkWrap: true,
                            itemCount: _milestones.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, idx) {
                              final m = Map<String, dynamic>.from(
                                _milestones[idx] as Map,
                              );
                              final mId = m['id']?.toString() ?? '';
                              final mTitle = (m['title'] ?? '').toString();
                              final mStatus = (m['status'] ?? 'pending')
                                  .toString();
                              final linked = _projectTasks
                                  .where(
                                    (t) => t['milestone_id']?.toString() == mId,
                                  )
                                  .toList();
                              final done = linked
                                  .where((t) => t['status'] == 'completed')
                                  .length;

                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: AppTheme.cardDecoration(
                                  sCtx,
                                  radius: 10,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            mTitle,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          Text(
                                            l.flatProgressSummary(
                                              done,
                                              linked.length,
                                            ),
                                            style: AppTheme.tabular(
                                              TextStyle(
                                                fontSize: 12,
                                                color: cs.onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (canEdit) ...[
                                      TextButton(
                                        onPressed: () async {
                                          final next = mStatus == 'completed'
                                              ? 'pending'
                                              : (mStatus == 'pending'
                                                    ? 'in_progress'
                                                    : 'completed');
                                          final prevMilestones =
                                              List<dynamic>.from(_milestones);
                                          setState(() {
                                            _milestones = _milestones.map((item) {
                                              if (item is Map &&
                                                  (item['id'] ?? item['_id'])
                                                          ?.toString() ==
                                                      mId) {
                                                return {...item, 'status': next};
                                              }
                                              return item;
                                            }).toList();
                                          });
                                          setSheetState(() {});
                                          try {
                                            await apiClient.patch(
                                              '/milestones/$mId',
                                              data: {'status': next},
                                            );
                                            unawaited(_refreshData(silent: true));
                                          } catch (e) {
                                            if (mounted) {
                                              setState(
                                                () =>
                                                    _milestones = prevMilestones,
                                              );
                                              setSheetState(() {});
                                              ScaffoldMessenger.of(
                                                context,
                                              ).showSnackBar(
                                                SnackBar(
                                                  content: Text(
                                                    extractErrorMessage(e),
                                                  ),
                                                ),
                                              );
                                            }
                                          }
                                        },
                                        child: Text(
                                          TaskViewHelpers.statusLabel(
                                            sCtx,
                                            mStatus == 'pending'
                                                ? 'todo'
                                                : mStatus,
                                          ),
                                        ),
                                      ),
                                      if (canDelete)
                                        IconButton(
                                          icon: Icon(
                                            Icons.delete_outline_rounded,
                                            color: cs.error,
                                          ),
                                        onPressed: () async {
                                          final ok = await showDialog<bool>(
                                            context: sCtx,
                                            builder: (dCtx) => AlertDialog(
                                              title: Text(l.delete),
                                              content: Text(
                                                l.deletePhaseConfirm(mTitle),
                                              ),
                                              actions: [
                                                TextButton(
                                                  onPressed: () =>
                                                      Navigator.pop(
                                                        dCtx,
                                                        false,
                                                      ),
                                                  child: Text(l.cancel),
                                                ),
                                                FilledButton(
                                                  style: FilledButton.styleFrom(
                                                    backgroundColor: cs.error,
                                                  ),
                                                  onPressed: () =>
                                                      Navigator.pop(dCtx, true),
                                                  child: Text(l.delete),
                                                ),
                                              ],
                                            ),
                                          );
                                          if (ok == true) {
                                            final prevMilestones =
                                                List<dynamic>.from(_milestones);
                                            setState(() {
                                              _milestones = _milestones
                                                  .where(
                                                    (item) =>
                                                        !(item is Map &&
                                                            (item['id'] ??
                                                                        item['_id'])
                                                                    ?.toString() ==
                                                                mId),
                                                  )
                                                  .toList();
                                            });
                                            setSheetState(() {});
                                            try {
                                              await apiClient.delete(
                                                '/milestones/$mId',
                                              );
                                              unawaited(
                                                _refreshData(silent: true),
                                              );
                                            } catch (e) {
                                              if (mounted) {
                                                setState(
                                                  () => _milestones =
                                                      prevMilestones,
                                                );
                                                setSheetState(() {});
                                                ScaffoldMessenger.of(
                                                  context,
                                                ).showSnackBar(
                                                  SnackBar(
                                                    content: Text(
                                                      extractErrorMessage(e),
                                                    ),
                                                  ),
                                                );
                                              }
                                            }
                                          }
                                        },
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  List<Map<String, dynamic>> get _filteredTasks {
    final query = _searchQuery.trim().toLowerCase();
    return _projectTasks
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .where((t) {
          if (_selectedAreaFilter != 'all') {
            final flatId = (t['flat']?['id'] ?? t['flat_id'] ?? '').toString();
            if (flatId != _selectedAreaFilter) return false;
          }
          if (!_isBoardView) {
            final status = (t['status'] ?? 'todo').toString();
            if (_selectedStatusFilter == 'open' && status == 'completed') {
              return false;
            }
            if (_selectedStatusFilter == 'completed' && status != 'completed') {
              return false;
            }
          }
          if (query.isNotEmpty) {
            final title = (t['title'] ?? '').toString().toLowerCase();
            final phase = (t['milestone_name'] ?? '').toString().toLowerCase();
            final loc = TaskViewHelpers.locationLabel(context, t).toLowerCase();
            final assignee = (t['assignee']?['name'] ?? '')
                .toString()
                .toLowerCase();
            if (!title.contains(query) &&
                !phase.contains(query) &&
                !loc.contains(query) &&
                !assignee.contains(query)) {
              return false;
            }
          }
          return true;
        })
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final user = ref.watch(authProvider).currentUser;
    final canEdit = user?.role.canEdit ?? false;
    final canDelete = user?.role.canDelete ?? false;
    final isAdmin = user?.role.isAdmin ?? false;
    final isWide = MediaQuery.sizeOf(context).width >= 640;

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_loadError != null && _projectTasks.isEmpty) {
      return Center(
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
              FilledButton(onPressed: _refreshData, child: Text(l.retry)),
            ],
          ),
        ),
      );
    }

    final totalCount = _projectTasks.length;
    final doneCount = _projectTasks
        .where((t) => t['status'] == 'completed')
        .length;
    final filtered = _filteredTasks;
    final flatList = _flats
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    return CallbackShortcuts(
      bindings: _isSelectionMode
          ? {
              const SingleActivator(LogicalKeyboardKey.escape):
                  _exitSelectionMode,
            }
          : {},
      child: Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Column(
        children: [
          if (_isSelectionMode)
            TaskSelectionBar(
              selectedCount: _selectedTaskIds.length,
              allVisibleSelected: TaskSelectionHelper.areAllVisibleSelected(
                _selectedTaskIds,
                filtered,
              ),
              isDeleting: _isDeletingSelected,
              onCancel: _exitSelectionMode,
              onToggleSelectAll: () => setState(() {
                TaskSelectionHelper.toggleSelectAllVisible(
                  _selectedTaskIds,
                  filtered,
                );
              }),
              onDeleteSelected: _deleteSelectedTasks,
            ),
          // Header Bar 1: Progress summary + Sync + More + Primary Add Task
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 10),
            decoration: BoxDecoration(
              color: cs.surface,
              border: Border(
                bottom: BorderSide(color: AppTheme.outlineColor(context)),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!_isSelectionMode) ...[
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l.flatProgressSummary(doneCount, totalCount),
                            style: AppTheme.tabular(
                              Theme.of(context).textTheme.titleSmall!.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: totalCount > 0
                                  ? doneCount / totalCount
                                  : 0,
                              minHeight: 6,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    const SyncStatusPill(),
                    if (canDelete && filtered.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      if (isWide)
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                          ),
                          onPressed: () => _enterSelectionMode(),
                          icon: const Icon(
                            Icons.check_box_outlined,
                            size: 18,
                          ),
                          label: Text(l.selectTasksBtn),
                        )
                      else
                        IconButton(
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          tooltip: l.selectTasksBtn,
                          icon: const Icon(Icons.check_box_outlined),
                          onPressed: () => _enterSelectionMode(),
                        ),
                    ],
                    if (canEdit && isWide) ...[
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: () => _openCreateTask(),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text(l.addTaskBtn),
                      ),
                    ],
                    PopupMenuButton<String>(
                      tooltip: l.moreActionsLabel,
                      icon: const Icon(Icons.more_vert_rounded),
                      onSelected: (value) {
                        if (value == 'select') {
                          _enterSelectionMode();
                        } else if (value == 'toggle_view') {
                          setState(() => _isBoardView = !_isBoardView);
                        } else if (value == 'phases') {
                          _showManagePhasesSheet();
                        } else if (value == 'plan') {
                          AiMilestoneGeneratorSheet.show(
                            context,
                            projectId: widget.projectId,
                            flats: flatList,
                            onWorkflowApplied: _refreshData,
                          );
                        } else if (value == 'reminders') {
                          TaskRemindersSheet.show(
                            context,
                            initialProjectId: widget.projectId,
                          );
                        } else if (value == 'refresh') {
                          _refreshData();
                        }
                      },
                      itemBuilder: (_) => [
                        if (canDelete && filtered.isNotEmpty)
                          PopupMenuItem(
                            value: 'select',
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.check_box_outlined,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Text(l.selectTasksBtn),
                              ],
                            ),
                          ),
                        PopupMenuItem(
                          value: 'toggle_view',
                          child: Row(
                            children: [
                              Icon(
                                _isBoardView
                                    ? Icons.checklist_rounded
                                    : Icons.view_kanban_outlined,
                                size: 18,
                              ),
                              const SizedBox(width: 10),
                              Text(
                                _isBoardView
                                    ? l.switchToChecklistMenu
                                    : l.switchToBoardMenu,
                              ),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'phases',
                          child: Row(
                            children: [
                              const Icon(Icons.layers_outlined, size: 18),
                              const SizedBox(width: 10),
                              Text(l.managePhasesMenu),
                            ],
                          ),
                        ),
                        if (canEdit)
                          PopupMenuItem(
                            value: 'plan',
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.playlist_add_check_rounded,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Text(l.suggestWorkPlanMenu),
                              ],
                            ),
                          ),
                        if (isAdmin)
                          PopupMenuItem(
                            value: 'reminders',
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.notifications_active_outlined,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Text(l.sendRemindersMenu),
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
                const SizedBox(height: 10),
                ],
                // Header Bar 2: Search + Flat dropdown + Checklist Status filter
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: isWide ? 280 : double.infinity,
                      child: TextField(
                        controller: _searchController,
                        onChanged: (v) => setState(() => _searchQuery = v),
                        decoration: InputDecoration(
                          hintText: l.searchTasksHint,
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear_rounded),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                )
                              : null,
                          isDense: true,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                    if (flatList.isNotEmpty)
                      SizedBox(
                        width: isWide ? 200 : null,
                        child: DropdownButtonFormField<String>(
                          initialValue: _selectedAreaFilter,
                          isDense: true,
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                          items: [
                            DropdownMenuItem(
                              value: 'all',
                              child: Text(l.filterAll),
                            ),
                            ...flatList.map(
                              (f) => DropdownMenuItem(
                                value: f['id']?.toString() ?? '',
                                child: Text(
                                  f['area_type'] == 'common_area'
                                      ? (f['flat_number'] ?? l.commonAreaLabel)
                                            .toString()
                                      : '${l.flat} ${f['flat_number'] ?? ''}',
                                ),
                              ),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setState(() => _selectedAreaFilter = v);
                            }
                          },
                        ),
                      ),
                    if (!_isBoardView)
                      Wrap(
                        spacing: 6,
                        children:
                            [
                              ('all', l.filterAll),
                              ('open', l.filterPending),
                              ('completed', l.statusCompleted),
                            ].map((pair) {
                              return ChoiceChip(
                                label: Text(pair.$2),
                                selected: _selectedStatusFilter == pair.$1,
                                onSelected: (sel) {
                                  if (sel) {
                                    setState(
                                      () => _selectedStatusFilter = pair.$1,
                                    );
                                  }
                                },
                              );
                            }).toList(),
                      ),
                  ],
                ),
              ],
            ),
          ),

          Expanded(
            child: SmoothTabSwitcher(
              child: filtered.isEmpty
                  ? RefreshIndicator(
                      key: ValueKey('empty_${_isBoardView}_$_selectedStatusFilter'),
                      onRefresh: _refreshData,
                      child: ListView(
                        children: [
                          const SizedBox(height: 80),
                          Center(
                            child: Column(
                              children: [
                                Icon(
                                  Icons.assignment_outlined,
                                  size: 48,
                                  color: cs.onSurfaceVariant,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  _projectTasks.isEmpty
                                      ? l.noTasksYet
                                      : l.noMatchingTasks,
                                  style: Theme.of(context).textTheme.bodyLarge,
                                ),
                                if (canEdit && _projectTasks.isEmpty) ...[
                                  const SizedBox(height: 16),
                                  FilledButton.icon(
                                    onPressed: () => _openCreateTask(),
                                    icon: const Icon(Icons.add_rounded),
                                    label: Text(l.addTaskBtn),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    )
                  : _isBoardView
                  ? KeyedSubtree(
                      key: const ValueKey('board_view'),
                      child: _buildBoardView(filtered, canEdit, canDelete, isWide),
                    )
                  : KeyedSubtree(
                      key: const ValueKey('checklist_view'),
                      child: _buildChecklistView(
                        filtered,
                        canEdit,
                        canDelete,
                        isAdmin,
                      ),
                    ),
            ),
          ),
        ],
      ),
      floatingActionButton: (canEdit && !isWide && !_isSelectionMode)
          ? FloatingActionButton.extended(
              onPressed: () => _openCreateTask(),
              icon: const Icon(Icons.add_rounded),
              label: Text(l.addTaskBtn),
            )
          : null,
    ),
    );
  }

  Widget _buildChecklistView(
    List<Map<String, dynamic>> tasks,
    bool canEdit,
    bool canDelete,
    bool isAdmin,
  ) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;

    // Group by milestone title (fallback to generalTasksTitle)
    final Map<String, List<Map<String, dynamic>>> grouped = {};
    for (final m in _milestones) {
      if (m is Map) {
        final title = (m['title'] ?? '').toString().trim();
        if (title.isNotEmpty) grouped.putIfAbsent(title, () => []);
      }
    }
    for (final task in tasks) {
      final mName = (task['milestone_name'] ?? '').toString().trim();
      final key = mName.isNotEmpty ? mName : l.generalTasksTitle;
      grouped.putIfAbsent(key, () => []).add(task);
    }

    final nonEmptyKeys = grouped.keys
        .where((k) => grouped[k]!.isNotEmpty)
        .toList();

    return RefreshIndicator(
      onRefresh: _refreshData,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            itemCount: nonEmptyKeys.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final groupTitle = nonEmptyKeys[index];
              final groupTasks = grouped[groupTitle]!;
              final doneInGroup = groupTasks
                  .where((t) => t['status'] == 'completed')
                  .length;

              return AppCard(
                padding: EdgeInsets.zero,
                child: Theme(
                  data: Theme.of(
                    context,
                  ).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    initiallyExpanded: true,
                    title: Row(
                      children: [
                        Expanded(
                          child: Text(
                            groupTitle,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        Text(
                          '$doneInGroup/${groupTasks.length}',
                          style: AppTheme.tabular(
                            TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                    children: groupTasks
                        .map(
                          (task) => _buildChecklistTile(
                            task,
                            tasks,
                            canEdit,
                            canDelete,
                            isAdmin,
                          ),
                        )
                        .toList(),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildChecklistTile(
    Map<String, dynamic> task,
    List<Map<String, dynamic>> visibleTasks,
    bool canEdit,
    bool canDelete,
    bool isAdmin,
  ) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final taskId = TaskSelectionHelper.taskIdOf(task);
    final isSelected = _selectedTaskIds.contains(taskId);
    final status = (task['status'] ?? 'todo').toString();
    final isDone = status == 'completed';
    final isInProgress = status == 'in_progress';
    final title = (task['title'] ?? l.untitled).toString();
    final location = TaskViewHelpers.locationLabel(context, task);
    final subtasks = (task['subtasks'] as List?) ?? [];
    final doneSub = subtasks
        .where((s) => s is Map && s['status'] == 'completed')
        .length;
    final dueDt = DateTime.tryParse((task['due_date'] ?? '').toString());
    final assignees = (task['assignees'] as List?) ?? [];
    final assigneeText = assignees.isNotEmpty
        ? AssigneeSelector.getUserName(assignees.first, l)
        : (task['assignee'] != null
              ? AssigneeSelector.getUserName(task['assignee'], l)
              : '');

    return InkWell(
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
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 10, 12, 10),
        decoration: BoxDecoration(
          color: (_isSelectionMode && isSelected)
              ? Color.alphaBlend(
                  cs.primary.withValues(alpha: isDark ? 0.16 : 0.07),
                  cs.surface,
                )
              : null,
          border: Border(
            top: BorderSide(color: AppTheme.outlineColor(context)),
          ),
        ),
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
                      : (isInProgress
                            ? Icons.timelapse_rounded
                            : Icons.radio_button_unchecked_rounded),
                  color: TaskViewHelpers.statusColor(context, status),
                ),
                onPressed: canEdit
                    ? () {
                        final next = isDone
                            ? 'todo'
                            : (isInProgress ? 'completed' : 'in_progress');
                        _updateTaskStatus(task, next);
                      }
                    : null,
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
                      if (isAdmin &&
                          (assignees.isNotEmpty || task['assignee'] != null))
                        IconButton(
                          constraints: const BoxConstraints(
                            minWidth: 44,
                            minHeight: 44,
                          ),
                          tooltip: l.notifyAndMessageTitle,
                          icon: const Icon(
                            Icons.notifications_active_outlined,
                            size: 19,
                          ),
                          onPressed: () =>
                              TaskRemindersSheet.showSingleTaskReminderDialog(
                                context,
                                task: task,
                                projectName: TaskViewHelpers.resolveProjectName(
                                  ref,
                                  widget.projectId,
                                ),
                              ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        location,
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (assigneeText.isNotEmpty)
                        Text(
                          '· $assigneeText',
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
                    ],
                  ),
                  const SizedBox(height: 4),
                  TaskDependencyBadge(task: task, allTasks: _projectTasks),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBoardView(
    List<Map<String, dynamic>> tasks,
    bool canEdit,
    bool canDelete,
    bool isWide,
  ) {
    final l = AppLocalizations.of(context)!;
    final columns = [
      ('todo', l.statusPending),
      ('in_progress', l.statusInProgress),
      ('completed', l.statusCompleted),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final colWidth = isWide
            ? ((constraints.maxWidth - 64) / 3).clamp(260.0, 420.0)
            : (constraints.maxWidth * 0.84).clamp(260.0, 360.0);

        return ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.all(16),
          itemCount: columns.length,
          separatorBuilder: (_, _) => const SizedBox(width: 12),
          itemBuilder: (context, index) {
            final statusKey = columns[index].$1;
            final label = columns[index].$2;
            final colTasks = tasks
                .where((t) => (t['status'] ?? 'todo').toString() == statusKey)
                .toList();
            return _buildBoardColumn(
              statusKey: statusKey,
              label: label,
              tasks: colTasks,
              visibleTasks: tasks,
              width: colWidth,
              canEdit: canEdit,
              canDelete: canDelete,
            );
          },
        );
      },
    );
  }

  Widget _buildBoardColumn({
    required String statusKey,
    required String label,
    required List<Map<String, dynamic>> tasks,
    required List<Map<String, dynamic>> visibleTasks,
    required double width,
    required bool canEdit,
    required bool canDelete,
  }) {
    final l = AppLocalizations.of(context)!;
    final accent = TaskViewHelpers.statusColor(context, statusKey);

    return DragTarget<Map<String, dynamic>>(
      onWillAcceptWithDetails: (details) =>
          canEdit && (details.data['status'] ?? 'todo') != statusKey,
      onAcceptWithDetails: (details) =>
          _updateTaskStatus(details.data, statusKey),
      builder: (context, candidates, _) {
        final isHovered = candidates.isNotEmpty;
        return AnimatedContainer(
          duration: AppMotion.resolve(context, AppMotion.fast),
          curve: AppMotion.decelerate,
          width: width,
          decoration: AppTheme.cardDecoration(
            context,
            color: AppTheme.secondarySurfaceColor(context),
            borderColor: isHovered ? accent : null,
            borderWidth: isHovered ? 2 : 1,
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '$label (${tasks.length})',
                        style: AppTheme.tabular(
                          Theme.of(context).textTheme.titleSmall!.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    if (canEdit)
                      IconButton(
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        tooltip: l.addTaskBtn,
                        icon: const Icon(Icons.add_rounded),
                        onPressed: () =>
                            _openCreateTask(defaultStatus: statusKey),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.all(10),
                  itemCount: tasks.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, idx) {
                    final task = tasks[idx];
                    final card = _buildBoardCard(
                      task,
                      visibleTasks,
                      statusKey,
                      canEdit,
                      canDelete,
                    );
                    if (!canEdit || _isSelectionMode) return card;
                    final feedback = Material(
                      elevation: 6,
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(width: width - 20, child: card),
                    );
                    if (isDesktopPlatform) {
                      return Draggable<Map<String, dynamic>>(
                        data: task,
                        feedback: feedback,
                        childWhenDragging: Opacity(opacity: 0.4, child: card),
                        child: card,
                      );
                    }
                    return LongPressDraggable<Map<String, dynamic>>(
                      data: task,
                      feedback: feedback,
                      childWhenDragging: Opacity(opacity: 0.4, child: card),
                      child: card,
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBoardCard(
    Map<String, dynamic> task,
    List<Map<String, dynamic>> visibleTasks,
    String statusKey,
    bool canEdit,
    bool canDelete,
  ) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final title = (task['title'] ?? l.untitled).toString();
    final location = TaskViewHelpers.locationLabel(context, task);
    final taskId = TaskSelectionHelper.taskIdOf(task);
    final isSelected = _selectedTaskIds.contains(taskId);

    return AppCard(
      padding: const EdgeInsets.all(12),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_isSelectionMode) ...[
                SizedBox(
                  width: 32,
                  height: 32,
                  child: Checkbox(
                    value: isSelected,
                    onChanged: (_) => _toggleTaskSelection(task, visibleTasks),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ),
              AudioReadAloudButton(
                text: title,
                translations: task['translations'] is Map
                    ? Map<String, dynamic>.from(task['translations'] as Map)
                    : null,
                iconSize: 18,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            location,
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 4),
          TaskDependencyBadge(task: task, allTasks: _projectTasks),
          if (canEdit && !_isSelectionMode) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: [
                if (statusKey != 'todo')
                  ActionChip(
                    label: Text(l.statusPending),
                    onPressed: () => _updateTaskStatus(task, 'todo'),
                  ),
                if (statusKey != 'in_progress')
                  ActionChip(
                    label: Text(l.statusInProgress),
                    onPressed: () => _updateTaskStatus(task, 'in_progress'),
                  ),
                if (statusKey != 'completed')
                  ActionChip(
                    label: Text(l.statusCompleted),
                    onPressed: () => _updateTaskStatus(task, 'completed'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
