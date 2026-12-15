import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../l10n/app_localizations.dart';
import '../services/api_client.dart';
import '../services/platform_utils.dart';
import '../state/auth_provider.dart';
import '../theme/app_theme.dart';
import 'app_text_field.dart';
import 'assignee_selector.dart';

/// Unified modal sheet for creating or editing a site task.
class TaskFormSheet extends ConsumerStatefulWidget {
  final String projectId;
  final String? lockedFlatId;
  final bool lockedCommonArea;
  final String? initialAreaName;
  final String? defaultStatus;
  final Map<String, dynamic>? existingTask;
  final List<dynamic> flats;
  final List<dynamic> milestones;
  final List<dynamic> assignableUsers;

  const TaskFormSheet({
    super.key,
    required this.projectId,
    this.lockedFlatId,
    this.lockedCommonArea = false,
    this.initialAreaName,
    this.defaultStatus,
    this.existingTask,
    this.flats = const [],
    this.milestones = const [],
    this.assignableUsers = const [],
  });

  /// Opens the task create/edit sheet and returns `true` if a task was saved.
  static Future<bool?> show(
    BuildContext context, {
    required String projectId,
    String? lockedFlatId,
    bool lockedCommonArea = false,
    String? initialAreaName,
    String? defaultStatus,
    Map<String, dynamic>? existingTask,
    List<dynamic> flats = const [],
    List<dynamic> milestones = const [],
    List<dynamic> assignableUsers = const [],
  }) {
    return AppTheme.showAdaptiveSheet<bool>(
      context: context,
      maxWidth: 580,
      builder: (_) => TaskFormSheet(
        projectId: projectId,
        lockedFlatId: lockedFlatId,
        lockedCommonArea: lockedCommonArea,
        initialAreaName: initialAreaName,
        defaultStatus: defaultStatus,
        existingTask: existingTask,
        flats: flats,
        milestones: milestones,
        assignableUsers: assignableUsers,
      ),
    );
  }

  @override
  ConsumerState<TaskFormSheet> createState() => _TaskFormSheetState();
}

class _TaskFormSheetState extends ConsumerState<TaskFormSheet> {
  final _titleController = TextEditingController();
  final _descController = TextEditingController();
  final _subtaskInputController = TextEditingController();
  final _commonAreaNameController = TextEditingController();

  late String _status;
  String _priority = 'medium';
  String? _selectedFlatId;
  String? _selectedMilestoneId;
  String? _selectedMilestoneName;
  DateTime? _dueDate;
  List<String> _selectedUserIds = [];
  final List<String> _subtasks = [];

  bool _isCommonAreaSelected = false;
  bool _isGeneratingSubtasks = false;
  bool _isSubmitting = false;
  String? _titleError;
  String? _submitError;

  bool get _isEditing => widget.existingTask != null;
  bool get _isLocationLocked =>
      widget.lockedFlatId != null || widget.lockedCommonArea;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingTask;
    if (existing != null) {
      _titleController.text = (existing['title'] ?? '').toString();
      _descController.text = (existing['description'] ?? '').toString();
      _status = (existing['status'] ?? 'todo').toString();
      _priority = (existing['priority'] ?? 'medium').toString();
      _selectedFlatId = existing['flat_id']?.toString();
      _selectedMilestoneId = existing['milestone_id']?.toString();
      _selectedMilestoneName = existing['milestone_name']?.toString();
      _isCommonAreaSelected = existing['area_type'] == 'common_area';
      _commonAreaNameController.text =
          (existing['area_name'] ?? '').toString();

      final dueStr = existing['due_date']?.toString();
      if (dueStr != null && dueStr.isNotEmpty) {
        _dueDate = DateTime.tryParse(dueStr);
      }

      final assignees = (existing['assignees'] as List?) ?? [];
      if (assignees.isNotEmpty) {
        _selectedUserIds = assignees
            .map((a) => AssigneeSelector.getUserId(a))
            .where((id) => id.isNotEmpty)
            .toList();
      } else if (existing['assigned_user_ids'] is List) {
        _selectedUserIds = (existing['assigned_user_ids'] as List)
            .map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList();
      } else if (existing['assigned_to'] != null) {
        _selectedUserIds = [existing['assigned_to'].toString()];
      }
    } else {
      _status = widget.defaultStatus ?? 'todo';
      _selectedFlatId = widget.lockedFlatId;
      _isCommonAreaSelected = widget.lockedCommonArea;
      _commonAreaNameController.text = widget.initialAreaName ?? '';
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    _subtaskInputController.dispose();
    _commonAreaNameController.dispose();
    super.dispose();
  }

  void _addStep() {
    final text = _subtaskInputController.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _subtasks.add(text);
      _subtaskInputController.clear();
    });
  }

  Future<void> _suggestSteps() async {
    final l = AppLocalizations.of(context)!;
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() => _titleError = l.taskTitleRequired);
      return;
    }

    setState(() {
      _titleError = null;
      _isGeneratingSubtasks = true;
      _submitError = null;
    });

    try {
      String areaLabel = widget.initialAreaName ?? '';
      if (!_isCommonAreaSelected && _selectedFlatId != null) {
        final match = widget.flats.cast<dynamic>().firstWhere(
          (f) => f is Map && f['id']?.toString() == _selectedFlatId,
          orElse: () => null,
        );
        if (match is Map) {
          areaLabel = (match['flat_number'] ?? '').toString();
        }
      } else if (_isCommonAreaSelected) {
        areaLabel = _commonAreaNameController.text.trim();
      }

      final res = await apiClient.post(
        '/assistant/tasks/generate-subtasks',
        data: {
          'taskTitle': title,
          'taskDescription': _descController.text.trim(),
          'milestoneName': _selectedMilestoneName ?? '',
          'areaName': areaLabel,
        },
      );
      final rawList = res.data['subtasks'] as List? ?? [];
      final additions = rawList
          .map((e) => e.toString().trim())
          .where((s) => s.isNotEmpty && !_subtasks.contains(s))
          .toList();
      if (mounted) {
        setState(() {
          _subtasks.addAll(additions);
          _isGeneratingSubtasks = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isGeneratingSubtasks = false;
          _submitError = extractErrorMessage(e);
        });
      }
    }
  }

  Future<void> _submit() async {
    final l = AppLocalizations.of(context)!;
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() => _titleError = l.taskTitleRequired);
      return;
    }

    setState(() {
      _titleError = null;
      _submitError = null;
      _isSubmitting = true;
    });

    final isAdmin = ref.read(authProvider).currentUser?.role.isAdmin ?? false;
    final areaType = _isCommonAreaSelected
        ? 'common_area'
        : (_selectedFlatId != null ? 'flat' : 'project');

    final payload = <String, dynamic>{
      'title': title,
      'description': _descController.text.trim().isNotEmpty
          ? _descController.text.trim()
          : null,
      'flatId': _isCommonAreaSelected ? null : _selectedFlatId,
      'areaType': areaType,
      'areaName': _isCommonAreaSelected
          ? (_commonAreaNameController.text.trim().isNotEmpty
                ? _commonAreaNameController.text.trim()
                : widget.initialAreaName)
          : widget.initialAreaName,
      'milestoneId': _selectedMilestoneId,
      'milestoneName': _selectedMilestoneName,
      'status': _status,
      'priority': _priority,
      'dueDate': _dueDate?.toIso8601String(),
      if (isAdmin) 'assignedUserIds': _selectedUserIds,
      if (isAdmin)
        'assignedTo':
            _selectedUserIds.isNotEmpty ? _selectedUserIds.first : null,
    };

    try {
      if (_isEditing) {
        final taskId =
            (widget.existingTask!['id'] ?? widget.existingTask!['_id'])
                .toString();
        await apiClient.patch('/tasks/$taskId', data: payload);
      } else {
        payload['projectId'] = widget.projectId;
        payload['subtasks'] = _subtasks.map((s) => {'title': s}).toList();
        await apiClient.post('/tasks', data: payload);
      }

      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context, true);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _isEditing ? l.taskUpdatedSuccess : l.taskCreatedSuccess,
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _submitError = extractErrorMessage(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final isAdmin = ref.watch(authProvider).currentUser?.role.isAdmin ?? false;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _isEditing ? l.editTaskTitle : l.newTaskTitle,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                icon: const Icon(Icons.close_rounded),
                tooltip: l.closeBtn,
                onPressed: _isSubmitting ? null : () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (_submitError != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: cs.errorContainer.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: cs.error.withValues(alpha: 0.4)),
              ),
              child: Text(
                _submitError!,
                style: TextStyle(color: cs.error, fontSize: 13),
              ),
            ),
            const SizedBox(height: 12),
          ],

          AppTextField(
            label: l.titleLabel,
            hint: l.titleHint,
            controller: _titleController,
            errorText: _titleError,
            onChanged: (_) {
              if (_titleError != null) setState(() => _titleError = null);
            },
          ),
          const SizedBox(height: 12),

          AppTextField(
            label: l.notesLabel,
            hint: l.notesHint,
            controller: _descController,
            maxLines: 2,
          ),
          const SizedBox(height: 16),

          if (!_isLocationLocked) ...[
            Text(
              l.workLocationLabel,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: Text(l.projectWideLabel),
                  selected: !_isCommonAreaSelected && _selectedFlatId == null,
                  onSelected: (val) {
                    if (val) {
                      setState(() {
                        _isCommonAreaSelected = false;
                        _selectedFlatId = null;
                      });
                    }
                  },
                ),
                ChoiceChip(
                  label: Text(l.flatOrAreaLabel),
                  selected: !_isCommonAreaSelected && _selectedFlatId != null,
                  onSelected: widget.flats.isEmpty
                      ? null
                      : (val) {
                          if (val) {
                            setState(() {
                              _isCommonAreaSelected = false;
                              _selectedFlatId ??=
                                  widget.flats.first['id']?.toString();
                            });
                          }
                        },
                ),
                ChoiceChip(
                  label: Text(l.commonAreaLabel),
                  selected: _isCommonAreaSelected,
                  onSelected: (val) {
                    if (val) {
                      setState(() {
                        _isCommonAreaSelected = true;
                        _selectedFlatId = null;
                      });
                    }
                  },
                ),
              ],
            ),
            if (!_isCommonAreaSelected &&
                widget.flats.isNotEmpty &&
                _selectedFlatId != null) ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<String?>(
                initialValue: _selectedFlatId,
                decoration: InputDecoration(
                  labelText: l.flatOrAreaLabel,
                  border: const OutlineInputBorder(),
                ),
                items: widget.flats
                    .map(
                      (f) => DropdownMenuItem<String?>(
                        value: f['id']?.toString(),
                        child: Text(
                          f['area_type'] == 'common_area'
                              ? (f['flat_number'] ?? l.commonAreaLabel)
                                    .toString()
                              : '${l.flat} ${f['flat_number'] ?? ''}',
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (val) => setState(() => _selectedFlatId = val),
              ),
            ],
            if (_isCommonAreaSelected) ...[
              const SizedBox(height: 10),
              AppTextField(
                label: l.commonAreaNameLabel,
                hint: l.commonAreaNameHint,
                controller: _commonAreaNameController,
              ),
            ],
            const SizedBox(height: 14),
          ],

          if (widget.milestones.isNotEmpty) ...[
            DropdownButtonFormField<String?>(
              initialValue: _selectedMilestoneId,
              decoration: InputDecoration(
                labelText: l.phaseLabel,
                border: const OutlineInputBorder(),
              ),
              items: [
                DropdownMenuItem<String?>(
                  value: null,
                  child: Text(l.noPhase),
                ),
                ...widget.milestones.map(
                  (m) => DropdownMenuItem<String?>(
                    value: m['id']?.toString(),
                    child: Text((m['title'] ?? '').toString()),
                  ),
                ),
              ],
              onChanged: (val) {
                setState(() {
                  _selectedMilestoneId = val;
                  if (val == null) {
                    _selectedMilestoneName = null;
                  } else {
                    final found = widget.milestones.cast<dynamic>().firstWhere(
                      (m) => m is Map && m['id']?.toString() == val,
                      orElse: () => null,
                    );
                    _selectedMilestoneName = found?['title']?.toString();
                  }
                });
              },
            ),
            const SizedBox(height: 14),
          ],

          Text(
            l.priorityLabel,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: cs.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ('low', l.priorityLow),
              ('medium', l.priorityMedium),
              ('high', l.priorityHigh),
            ].map((pair) {
              return ChoiceChip(
                label: Text(pair.$2),
                selected: _priority == pair.$1,
                onSelected: (val) {
                  if (val) setState(() => _priority = pair.$1);
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 14),

          InkWell(
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _dueDate ?? DateTime.now(),
                firstDate: DateTime.now().subtract(const Duration(days: 365)),
                lastDate: DateTime.now().add(const Duration(days: 730)),
              );
              if (picked != null) setState(() => _dueDate = picked);
            },
            borderRadius: BorderRadius.circular(12),
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: AppTheme.cardDecoration(context),
              child: Row(
                children: [
                  Icon(
                    Icons.calendar_today_outlined,
                    size: 18,
                    color: cs.onSurfaceVariant,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _dueDate != null
                          ? '${l.dueDateLabel}: ${DateFormat('dd MMM yyyy').format(_dueDate!)}'
                          : '${l.dueDateLabel}: ${l.noDueDate}',
                      style: AppTheme.tabular(
                        const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                  if (_dueDate != null)
                    IconButton(
                      constraints:
                          const BoxConstraints(minWidth: 40, minHeight: 40),
                      icon: const Icon(Icons.clear_rounded, size: 18),
                      onPressed: () => setState(() => _dueDate = null),
                    ),
                ],
              ),
            ),
          ),

          if (isAdmin && widget.assignableUsers.isNotEmpty) ...[
            const SizedBox(height: 14),
            AssigneeSelector(
              users: widget.assignableUsers,
              selectedUserIds: _selectedUserIds,
              onChanged: (ids) => setState(() => _selectedUserIds = ids),
            ),
          ],

          if (!_isEditing) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${l.checklistStepsLabel} (${_subtasks.length})',
                    style: AppTheme.tabular(
                      Theme.of(context).textTheme.titleSmall!.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: _isGeneratingSubtasks ? null : _suggestSteps,
                  icon: _isGeneratingSubtasks
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.playlist_add_check_rounded, size: 18),
                  label: Text(l.suggestStepsBtn),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _subtaskInputController,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _addStep(),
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
                  onPressed: _addStep,
                  child: Text(l.addBtn),
                ),
              ],
            ),
            if (_subtasks.isNotEmpty) ...[
              const SizedBox(height: 8),
              ..._subtasks.asMap().entries.map((entry) {
                return ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.only(left: 4),
                  leading: const Icon(
                    Icons.check_box_outline_blank_rounded,
                    size: 18,
                  ),
                  title: Text(entry.value),
                  trailing: IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () =>
                        setState(() => _subtasks.removeAt(entry.key)),
                  ),
                );
              }),
            ],
          ],

          const SizedBox(height: 20),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: _isSubmitting ? null : _submit,
            child: _isSubmitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(_isEditing ? l.updateTaskBtn : l.createTaskBtn),
          ),
        ],
      ),
    );
  }
}
