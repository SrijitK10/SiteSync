// ignore_for_file: deprecated_member_use
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../services/platform_utils.dart';
import '../theme/app_theme.dart';
import '../widgets/task_attachments_widget.dart';
import '../widgets/task_material_workflow.dart';
import '../widgets/assignee_selector.dart';
import '../services/api_client.dart';
import '../state/auth_provider.dart';
import '../state/unread_tracker_provider.dart';
import '../widgets/ai_milestone_generator_sheet.dart';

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
  List<dynamic> _tasks = [];
  List<Map<String, dynamic>> _flats = [];
  List<dynamic> _users = [];
  bool _isLoading = true;
  String _activeFilter = 'all'; // 'all', 'pending', 'follow_up', 'completed'

  @override
  void initState() {
    super.initState();
    _fetchTasks();
    _fetchFlats();
    _fetchUsers();
  }

  Future<void> _fetchUsers() async {
    try {
      final res = await apiClient.get('/users/assignable').catchError((_) => apiClient.get('/users'));
      if (mounted) {
        setState(() {
          _users = res.data is List ? List<dynamic>.from(res.data) : [];
        });
      }
    } catch (_) {}
  }

  Future<void> _fetchFlats() async {
    try {
      final res = await apiClient.get('/flats?projectId=${widget.projectId}');
      if (mounted) {
        setState(() {
          _flats = (res.data as List).map((f) => Map<String, dynamic>.from(f as Map)).toList();
        });
      }
    } catch (e) {
      debugPrint('Failed to load flats: $e');
    }
  }

  Future<void> _fetchTasks() async {
    try {
      final res = await apiClient.get(
        '/tasks?projectId=${widget.projectId}&flatId=${widget.flatId}',
      );
      final tasks = List<dynamic>.from(res.data as List<dynamic>);
      final userId = ref.read(authProvider).currentUser?.id;
      if (mounted) {
        setState(() {
          _tasks = tasks;
          _isLoading = false;
        });
      }
      if (userId != null) {
        await ref
            .read(unreadTrackerProvider.notifier)
            .markFlatVisited(
              userId: userId,
              projectId: widget.projectId,
              flatId: widget.flatId,
              tasks: tasks,
            );
      }
    } catch (e) {
      debugPrint('Failed to load tasks: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _toggleTaskStatus(String id, String currentStatus) async {
    String newStatus = currentStatus == 'completed' ? 'todo' : 'completed';
    try {
      await apiClient.patch('/tasks/$id', data: {'status': newStatus});
      if (newStatus == 'completed' && !kIsWeb) {
        await TaskAttachmentsWidget.deleteLocalFiles(id);
      }
      _fetchTasks();
    } catch (e) {
      debugPrint('Error toggling status: $e');
    }
  }

  // ── Subtask Actions ──

  Future<void> _toggleSubtask(String taskId, String subtaskId, String currentStatus) async {
    final newStatus = currentStatus == 'completed' ? 'todo' : 'completed';
    try {
      await apiClient.patch('/tasks/$taskId/subtasks/$subtaskId', data: {'status': newStatus});
      _fetchTasks();
    } catch (e) {
      debugPrint('Error updating subtask: $e');
    }
  }

  Future<void> _addSubtask(String taskId, String title) async {
    if (title.trim().isEmpty) return;
    try {
      await apiClient.post('/tasks/$taskId/subtasks', data: {'title': title.trim()});
      _fetchTasks();
    } catch (e) {
      debugPrint('Error adding subtask: $e');
    }
  }

  // ── Note Actions ──

  void _showAddNoteDialog(Map<String, dynamic> task) {
    final contentController = TextEditingController();
    bool needsFollowUp = false;
    bool isSubmitting = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: Row(
              children: [
                Icon(Icons.note_add_outlined, color: AppTheme.accent),
                const SizedBox(width: 8),
                const Text('Add Site Note / Log', style: TextStyle(fontSize: 16)),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Record activity, site observations, or material status for "${task['title']}"',
                  style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: contentController,
                  maxLines: 4,
                  decoration: InputDecoration(
                    hintText: 'e.g. 5 boxes of Italian marble arrived with minor edge chipping. Vendor called for replacement...',
                    filled: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Requires Follow-up?', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  subtitle: const Text('Flags this note with an action alert until resolved', style: TextStyle(fontSize: 11)),
                  value: needsFollowUp,
                  activeColor: Colors.amber.shade800,
                  onChanged: (v) => setDialogState(() => needsFollowUp = v),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: isSubmitting
                    ? null
                    : () async {
                        final text = contentController.text.trim();
                        if (text.isEmpty) return;
                        setDialogState(() => isSubmitting = true);
                        try {
                          await apiClient.post('/tasks/${task['id']}/notes', data: {
                            'content': text,
                            'needs_follow_up': needsFollowUp,
                          });
                          if (ctx.mounted) Navigator.pop(ctx);
                          _fetchTasks();
                        } catch (e) {
                          debugPrint('Error adding note: $e');
                          setDialogState(() => isSubmitting = false);
                        }
                      },
                child: const Text('Add Note'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showResolveNoteDialog(String taskId, Map<String, dynamic> note) {
    final noteController = TextEditingController(text: 'Inspected and verified on site.');
    bool isSubmitting = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.check_circle_outline, color: AppTheme.success),
                SizedBox(width: 8),
                Text('Mark Follow-up as Resolved', style: TextStyle(fontSize: 16)),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Original Note by ${note['author_name'] ?? 'Staff'}:',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    note['content'] ?? '',
                    style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
                  ),
                ),
                const SizedBox(height: 14),
                const Text('Action Taken / Resolution Note:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                TextField(
                  controller: noteController,
                  maxLines: 2,
                  decoration: InputDecoration(
                    hintText: 'e.g. Replacement slabs received and fitted properly...',
                    filled: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: isSubmitting
                    ? null
                    : () async {
                        setDialogState(() => isSubmitting = true);
                        try {
                          await apiClient.patch(
                            '/tasks/$taskId/notes/${note['id']}/resolve',
                            data: {'follow_up_note': noteController.text.trim()},
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                          _fetchTasks();
                        } catch (e) {
                          debugPrint('Error resolving note: $e');
                          setDialogState(() => isSubmitting = false);
                        }
                      },
                style: FilledButton.styleFrom(backgroundColor: AppTheme.success),
                child: const Text('Confirm Resolved'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showAddTaskSheet() {
    final titleController = TextEditingController();
    final milestoneController = TextEditingController(text: 'General Civil');
    final manualSubtaskController = TextEditingController();
    final List<String> subtasks = [];
    final List<String> selectedUserIds = [];
    bool isSubmitting = false;
    bool isGeneratingAiSubtasks = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isWindowsDesktop ? Colors.transparent : AppTheme.background,
      builder: (sheetContext) {
        final content = StatefulBuilder(
          builder: (context, setSheetState) {
            final isDark = Theme.of(context).brightness == Brightness.dark;

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(context).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'New Task for ${widget.isCommonArea ? 'Common Area' : 'Flat'} ${widget.flatNumber}',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: titleController,
                      decoration: InputDecoration(
                        labelText: 'Task Title *',
                        hintText: 'e.g. Living Room Italian Marble Flooring',
                        filled: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: milestoneController,
                      decoration: InputDecoration(
                        labelText: 'Milestone / Construction Phase',
                        hintText: 'e.g. Flooring & Marble, Masonry, Plumbing',
                        filled: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // ── Assign To User(s) ──
                    if (_users.isNotEmpty) ...[
                      AssigneeSelector(
                        users: _users,
                        selectedUserIds: selectedUserIds,
                        onChanged: (newIds) {
                          setSheetState(() {
                            selectedUserIds
                              ..clear()
                              ..addAll(newIds);
                          });
                        },
                      ),
                      const SizedBox(height: 16),
                    ],

                    // ── Subtasks Section (Manual + AI Agent) ──
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.checklist_rounded, size: 18, color: AppTheme.accent),
                            const SizedBox(width: 6),
                            Text(
                              'Subtasks (${subtasks.length})',
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                        OutlinedButton.icon(
                          onPressed: isGeneratingAiSubtasks
                              ? null
                              : () async {
                                  final title = titleController.text.trim();
                                  if (title.isEmpty) {
                                    ScaffoldMessenger.of(sheetContext).showSnackBar(
                                      const SnackBar(content: Text('Please enter a Task Title first to generate subtasks!')),
                                    );
                                    return;
                                  }
                                  setSheetState(() => isGeneratingAiSubtasks = true);
                                  try {
                                    final res = await apiClient.post(
                                      '/assistant/tasks/generate-subtasks',
                                      data: {
                                        'taskTitle': title,
                                        'milestoneName': milestoneController.text.trim(),
                                        'areaName': widget.flatNumber,
                                      },
                                    );
                                    final rawList = res.data['subtasks'] as List? ?? [];
                                    final newSubtasks = rawList.map((s) => s.toString().trim()).where((s) => s.isNotEmpty).toList();
                                    setSheetState(() {
                                      for (final st in newSubtasks) {
                                        if (!subtasks.contains(st)) {
                                          subtasks.add(st);
                                        }
                                      }
                                      isGeneratingAiSubtasks = false;
                                    });
                                    if (sheetContext.mounted) {
                                      ScaffoldMessenger.of(sheetContext).showSnackBar(
                                        SnackBar(content: Text('AI Agent generated ${newSubtasks.length} subtasks!')),
                                      );
                                    }
                                  } catch (e) {
                                    debugPrint('Error generating subtasks: $e');
                                    setSheetState(() => isGeneratingAiSubtasks = false);
                                    if (sheetContext.mounted) {
                                      ScaffoldMessenger.of(sheetContext).showSnackBar(
                                        SnackBar(content: Text('Failed to generate subtasks: $e')),
                                      );
                                    }
                                  }
                                },
                          icon: isGeneratingAiSubtasks
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Icon(Icons.auto_awesome, size: 14, color: AppTheme.accent),
                          label: Text(
                            isGeneratingAiSubtasks ? 'Generating...' : 'AI Breakdown',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            minimumSize: const Size(0, 32),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Manual Subtask Input
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: manualSubtaskController,
                            style: const TextStyle(fontSize: 13),
                            decoration: InputDecoration(
                              hintText: 'Add a subtask manually...',
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              isDense: true,
                              filled: true,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            onSubmitted: (val) {
                              final text = val.trim();
                              if (text.isNotEmpty) {
                                setSheetState(() {
                                  subtasks.add(text);
                                  manualSubtaskController.clear();
                                });
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filledTonal(
                          icon: const Icon(Icons.add, size: 18),
                          tooltip: 'Add Subtask',
                          onPressed: () {
                            final text = manualSubtaskController.text.trim();
                            if (text.isNotEmpty) {
                              setSheetState(() {
                                subtasks.add(text);
                                manualSubtaskController.clear();
                              });
                            }
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Subtasks List
                    if (subtasks.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF0F1A2A) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: isDark ? Colors.white10 : Colors.black12),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'No subtasks yet. Add manually above or tap "AI Breakdown".',
                          style: TextStyle(fontSize: 11, color: isDark ? Colors.white38 : Colors.black38),
                        ),
                      )
                    else
                      Container(
                        constraints: const BoxConstraints(maxHeight: 180),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF0F1A2A) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
                        ),
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: subtasks.length,
                          separatorBuilder: (_, index) => const Divider(height: 1),
                          itemBuilder: (ctx, idx) {
                            return ListTile(
                              dense: true,
                              visualDensity: VisualDensity.compact,
                              leading: CircleAvatar(
                                radius: 10,
                                backgroundColor: AppTheme.accent.withValues(alpha: 0.15),
                                child: Text(
                                  '${idx + 1}',
                                  style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppTheme.accent),
                                ),
                              ),
                              title: Text(subtasks[idx], style: const TextStyle(fontSize: 12)),
                              trailing: IconButton(
                                icon: const Icon(Icons.close, size: 14, color: Colors.grey),
                                onPressed: () {
                                  setSheetState(() => subtasks.removeAt(idx));
                                },
                              ),
                            );
                          },
                        ),
                      ),

                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: FilledButton(
                        onPressed: isSubmitting
                            ? null
                            : () async {
                                final title = titleController.text.trim();
                                if (title.isEmpty) return;
                                setSheetState(() => isSubmitting = true);

                                try {
                                  await apiClient.post('/tasks', data: {
                                    'projectId': widget.projectId,
                                    'flatId': widget.flatId,
                                    'title': title,
                                    'milestoneName': milestoneController.text.trim(),
                                    'areaType': widget.isCommonArea ? 'common_area' : 'flat',
                                    'areaName': widget.flatNumber,
                                    'assignedUserIds': selectedUserIds,
                                    'assignedTo': selectedUserIds.isNotEmpty ? selectedUserIds.first : null,
                                    'subtasks': subtasks.map((s) => ({'title': s})).toList(),
                                  });
                                  if (sheetContext.mounted) Navigator.pop(sheetContext);
                                  _fetchTasks();
                                } catch (e) {
                                  debugPrint('Error adding task: $e');
                                  setSheetState(() => isSubmitting = false);
                                }
                              },
                        child: const Text('Create Task with Subtasks', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );

        if (isWindowsDesktop) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: Container(
                decoration: AppTheme.desktopPaneDecoration(context, radius: 24),
                child: content,
              ),
            ),
          );
        }
        return content;
      },
    );
  }

  void _showReplicateTasksSheet() {
    final targetCandidates = _flats
        .where((f) => (f['id'] ?? f['_id'] ?? '').toString() != widget.flatId)
        .toList();

    if (targetCandidates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No other flats found in this project to copy checklist to.'),
        ),
      );
      return;
    }

    if (_tasks.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This flat has no tasks to copy. Add tasks first.'),
        ),
      );
      return;
    }

    final selectedFlatIds = <String>{};
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isWindowsDesktop ? Colors.transparent : AppTheme.background,
      builder: (sheetContext) {
        final content = StatefulBuilder(
          builder: (context, setSheetState) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            final allSelected = selectedFlatIds.length == targetCandidates.length;

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(context).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Copy Checklist to Other Flats',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Replicates ${_tasks.length} tasks from Flat ${widget.flatNumber} as fresh items with reset status.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(sheetContext),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Target Flats (${selectedFlatIds.length}/${targetCandidates.length})',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            setSheetState(() {
                              if (allSelected) {
                                selectedFlatIds.clear();
                              } else {
                                selectedFlatIds.addAll(
                                  targetCandidates.map(
                                    (f) => (f['id'] ?? f['_id'] ?? '').toString(),
                                  ),
                                );
                              }
                            });
                          },
                          child: Text(allSelected ? 'Deselect All' : 'Select All'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Container(
                      constraints: const BoxConstraints(maxHeight: 260),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0F1A2A) : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isDark ? Colors.white12 : Colors.black12,
                        ),
                      ),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: targetCandidates.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (ctx, idx) {
                          final flat = targetCandidates[idx];
                          final flatId = (flat['id'] ?? flat['_id'] ?? '').toString();
                          final fNum = flat['flat_number'] ?? 'Unit';
                          final isCommon = flat['is_common_area'] == true;
                          final isChecked = selectedFlatIds.contains(flatId);

                          return CheckboxListTile(
                            dense: true,
                            value: isChecked,
                            title: Text(
                              isCommon ? 'Common Facility: $fNum' : 'Flat $fNum',
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                            ),
                            subtitle: flat['type'] != null
                                ? Text(flat['type'].toString(), style: const TextStyle(fontSize: 11))
                                : null,
                            onChanged: (val) {
                              setSheetState(() {
                                if (val == true) {
                                  selectedFlatIds.add(flatId);
                                } else {
                                  selectedFlatIds.remove(flatId);
                                }
                              });
                            },
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: FilledButton(
                        onPressed: selectedFlatIds.isEmpty || isSubmitting
                            ? null
                            : () async {
                                final messenger = ScaffoldMessenger.of(context);
                                setSheetState(() => isSubmitting = true);
                                try {
                                  final res = await apiClient.post(
                                    '/flats/${widget.flatId}/replicate-tasks',
                                    data: {
                                      'targetFlatIds': selectedFlatIds.toList(),
                                    },
                                  );
                                  if (sheetContext.mounted) {
                                    Navigator.pop(sheetContext);
                                  }
                                  if (mounted) {
                                    final count = res.data?['replicatedTasksCount'] ?? selectedFlatIds.length * _tasks.length;
                                    messenger.showSnackBar(
                                      SnackBar(
                                        content: Text('Successfully copied $count tasks across ${selectedFlatIds.length} flats!'),
                                        backgroundColor: AppTheme.success,
                                      ),
                                    );
                                  }
                                } catch (e) {
                                  debugPrint('Failed to replicate tasks: $e');
                                  setSheetState(() => isSubmitting = false);
                                  if (mounted) {
                                    messenger.showSnackBar(
                                      SnackBar(
                                        content: Text('Failed to copy checklist: $e'),
                                        backgroundColor: AppTheme.danger,
                                      ),
                                    );
                                  }
                                }
                              },
                        child: isSubmitting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : Text('Copy to ${selectedFlatIds.length} Flats'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );

        if (isWindowsDesktop) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: Container(
                decoration: AppTheme.desktopPaneDecoration(context, radius: 24),
                child: content,
              ),
            ),
          );
        }
        return content;
      },
    );
  }

  Future<void> _deleteTask(String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Task'),
        content: const Text('Are you sure you want to permanently delete this task?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await apiClient.delete('/tasks/$id');
      _fetchTasks();
    } catch (e) {
      debugPrint('Error deleting task: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentUser = ref.watch(authProvider).currentUser;
    final canEdit = currentUser?.role.canEdit ?? false;

    final totalTasks = _tasks.length;
    final completedTasks = _tasks.where((t) => t['status'] == 'completed').length;
    final pendingTasks = totalTasks - completedTasks;
    final followUpTasks = _tasks.where((t) => t['needs_follow_up'] == true).length;
    final progress = totalTasks > 0 ? (completedTasks / totalTasks) : 0.0;

    // Filter tasks for cards view
    final visibleTasks = _tasks.where((t) {
      if (_activeFilter == 'completed') return t['status'] == 'completed';
      if (_activeFilter == 'pending') return t['status'] != 'completed';
      if (_activeFilter == 'follow_up') return t['needs_follow_up'] == true;
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: isWindowsDesktop ? Colors.transparent : AppTheme.background,
      appBar: AppBar(
        backgroundColor: isWindowsDesktop ? Colors.transparent : AppTheme.surface,
        title: Row(
          children: [
            Icon(
              widget.isCommonArea ? Icons.apartment : Icons.door_front_door_outlined,
              size: 20,
              color: AppTheme.accent,
            ),
            const SizedBox(width: 8),
            Text(
              '${widget.isCommonArea ? 'Common Facility: ' : 'Flat '}${widget.flatNumber}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        actions: [
          // AI Milestone Generator
          if (canEdit)
            IconButton.filledTonal(
              icon: Icon(Icons.auto_awesome, color: AppTheme.accent, size: 20),
              tooltip: 'AI Generate Milestones & Subtasks',
              onPressed: () => AiMilestoneGeneratorSheet.show(
                context,
                projectId: widget.projectId,
                flats: _flats,
                initialFlatId: widget.flatId,
                onWorkflowApplied: _fetchTasks,
              ),
            ),
          if (canEdit) const SizedBox(width: 6),
          if (canEdit)
            IconButton.filledTonal(
              icon: const Icon(Icons.copy_all, size: 20),
              tooltip: 'Copy Checklist to Other Flats',
              onPressed: _showReplicateTasksSheet,
            ),
          const SizedBox(width: 6),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: _fetchTasks,
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              backgroundColor: AppTheme.primary,
              onPressed: _showAddTaskSheet,
              icon: const Icon(Icons.add, color: Colors.white),
              label: const Text('Add Task', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            )
          : null,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // ── Progress & Metrics Header Banner ──
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF142238) : Colors.white,
                    border: Border(bottom: BorderSide(color: isDark ? Colors.white12 : Colors.black12)),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      'Overall Progress: ${(progress * 100).toInt()}%',
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        '$completedTasks of $totalTasks completed',
                                        style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                                        overflow: TextOverflow.ellipsis,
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
                                    backgroundColor: isDark ? Colors.white12 : Colors.black12,
                                    valueColor: AlwaysStoppedAnimation<Color>(AppTheme.success),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (followUpTasks > 0) ...[
                            const SizedBox(width: 16),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.amber.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.amber.shade700),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.warning_amber_rounded, size: 16, color: Colors.amber.shade800),
                                  const SizedBox(width: 6),
                                  Text(
                                    '$followUpTasks Follow-ups',
                                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 12),
                      // Filter Pills (horizontal scrollable to prevent overflow)
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _buildFilterChip('all', 'All ($totalTasks)'),
                            const SizedBox(width: 8),
                            _buildFilterChip('pending', 'Pending ($pendingTasks)'),
                            const SizedBox(width: 8),
                            _buildFilterChip('completed', 'Completed ($completedTasks)'),
                            if (followUpTasks > 0) ...[
                              const SizedBox(width: 8),
                              _buildFilterChip('follow_up', 'Follow-up Needed ($followUpTasks)'),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // ── Main Body (Cards & Subtasks View) ──
                Expanded(
                  child: visibleTasks.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.assignment_turned_in_outlined, size: 54, color: isDark ? Colors.white24 : Colors.black26),
                                  const SizedBox(height: 12),
                                  const Text('No tasks in this view', style: TextStyle(fontSize: 14)),
                                  if (canEdit) ...[
                                    const SizedBox(height: 16),
                                    FilledButton.icon(
                                      onPressed: () => AiMilestoneGeneratorSheet.show(
                                        context,
                                        projectId: widget.projectId,
                                        flats: _flats,
                                        initialFlatId: widget.flatId,
                                        onWorkflowApplied: _fetchTasks,
                                      ),
                                      icon: const Icon(Icons.auto_awesome),
                                      label: const Text('AI Auto-Generate Milestones & Tasks'),
                                    ),
                                  ],
                                ],
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.all(16),
                              itemCount: visibleTasks.length,
                              itemBuilder: (ctx, i) {
                                final t = Map<String, dynamic>.from(visibleTasks[i] as Map);
                                return _buildTaskCard(t, isDark, canEdit);
                              },
                            ),
                ),
              ],
            ),
    );
  }

  Widget _buildFilterChip(String value, String label) {
    final isSelected = _activeFilter == value;
    return ChoiceChip(
      selected: isSelected,
      label: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      onSelected: (val) {
        if (val) setState(() => _activeFilter = value);
      },
    );
  }

  Widget _buildTaskCard(Map<String, dynamic> task, bool isDark, bool canEdit) {
    final taskId = task['id'].toString();
    final isDone = task['status'] == 'completed';
    final milestone = task['milestone_name'] ?? 'General Civil';
    final subtasks = (task['subtasks'] as List?) ?? [];
    final completedSubtasks = subtasks.where((s) => s['status'] == 'completed').length;
    final notes = (task['notes'] as List?) ?? [];
    final needsFollowUp = task['needs_follow_up'] == true;

    final newSubtaskController = TextEditingController();

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: needsFollowUp
              ? Colors.amber.shade700.withValues(alpha: 0.6)
              : (isDark ? Colors.white12 : Colors.black12),
          width: needsFollowUp ? 1.5 : 1,
        ),
      ),
      child: ExpansionTile(
        initiallyExpanded: false,
        leading: Checkbox(
          value: isDone,
          activeColor: AppTheme.success,
          onChanged: canEdit ? (_) => _toggleTaskStatus(taskId, task['status'] ?? 'todo') : null,
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                task['title'] ?? 'Untitled Task',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  decoration: isDone ? TextDecoration.lineThrough : null,
                  color: isDone ? (isDark ? Colors.white38 : Colors.black38) : null,
                ),
              ),
            ),
            if (needsFollowUp) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.warning_amber_rounded, size: 12, color: Colors.amber.shade900),
                    const SizedBox(width: 4),
                    Text(
                      'Follow-up',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white10 : Colors.black12,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  milestone,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
                ),
              ),
              if (subtasks.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  '•  $completedSubtasks/${subtasks.length} subtasks',
                  style: TextStyle(fontSize: 11, color: isDark ? Colors.white60 : Colors.black54),
                ),
              ],
              if (notes.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  '•  ${notes.length} notes',
                  style: TextStyle(fontSize: 11, color: isDark ? Colors.white60 : Colors.black54),
                ),
              ],
              Builder(
                builder: (context) {
                  final assignees = (task['assignees'] as List?) ?? [];
                  final primaryName = task['assignee']?['name']?.toString() ??
                      (assignees.isNotEmpty ? assignees.first['name']?.toString() : null);

                  if (primaryName != null && primaryName.isNotEmpty) {
                    return Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.person_rounded, size: 12, color: AppTheme.primary),
                          const SizedBox(width: 2),
                          Text(
                            assignees.length > 1 ? '$primaryName +${assignees.length - 1}' : primaryName,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.primary,
                            ),
                          ),
                        ],
                      ),
                    );
                  }
                  return const SizedBox.shrink();
                },
              ),
            ],
          ),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Divider(),

                // ── 1. SUBTASKS SECTION ──
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Subtasks Pipeline', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                    if (subtasks.isNotEmpty)
                      Text(
                        '$completedSubtasks of ${subtasks.length} done',
                        style: TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                if (subtasks.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text('No subtasks added yet.', style: TextStyle(fontSize: 12, color: isDark ? Colors.white38 : Colors.black38)),
                  )
                else
                  Column(
                    children: subtasks.map<Widget>((st) {
                      final stId = st['id'].toString();
                      final stDone = st['status'] == 'completed';
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 24,
                              height: 24,
                              child: Checkbox(
                                value: stDone,
                                activeColor: AppTheme.success,
                                onChanged: canEdit ? (_) => _toggleSubtask(taskId, stId, st['status'] ?? 'todo') : null,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                st['title'] ?? '',
                                style: TextStyle(
                                  fontSize: 13,
                                  decoration: stDone ? TextDecoration.lineThrough : null,
                                  color: stDone ? (isDark ? Colors.white38 : Colors.black38) : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),

                // Inline add subtask input
                if (canEdit) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 34,
                          child: TextField(
                            controller: newSubtaskController,
                            style: const TextStyle(fontSize: 12),
                            decoration: InputDecoration(
                              hintText: '+ Add subtask (e.g. Material delivery, Cutting, Polishing)...',
                              hintStyle: const TextStyle(fontSize: 12),
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              filled: true,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide.none),
                            ),
                            onSubmitted: (val) {
                              _addSubtask(taskId, val);
                              newSubtaskController.clear();
                            },
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton.filledTonal(
                        icon: const Icon(Icons.add, size: 16),
                        onPressed: () {
                          _addSubtask(taskId, newSubtaskController.text);
                          newSubtaskController.clear();
                        },
                        style: IconButton.styleFrom(minimumSize: const Size(32, 32), padding: EdgeInsets.zero),
                      ),
                    ],
                  ),
                ],

                const SizedBox(height: 14),
                const Divider(),

                // ── 2. STRUCTURED NOTES & FOLLOW-UP LOG ──
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Activity & Site Notes', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                    if (canEdit)
                      TextButton.icon(
                        onPressed: () => _showAddNoteDialog(task),
                        icon: const Icon(Icons.note_add_outlined, size: 15),
                        label: const Text('Add Site Note', style: TextStyle(fontSize: 12)),
                        style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4)),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                if (notes.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text('No site notes logged yet.', style: TextStyle(fontSize: 12, color: isDark ? Colors.white38 : Colors.black38)),
                  )
                else
                  Column(
                    children: notes.map<Widget>((note) {
                      final n = Map<String, dynamic>.from(note as Map);
                      final author = n['author_name'] ?? 'Site Staff';
                      final role = n['author_role'] ?? 'Staff';
                      final created = n['created_at'] != null
                          ? DateFormat('dd MMM, hh:mm a').format(DateTime.parse(n['created_at']))
                          : '';
                      final isPending = n['follow_up_status'] == 'pending';
                      final isResolved = n['follow_up_status'] == 'resolved';

                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: isPending
                              ? Colors.amber.withValues(alpha: 0.1)
                              : (isDark ? const Color(0xFF16253C) : const Color(0xFFF7F9FC)),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isPending
                                ? Colors.amber.shade700.withValues(alpha: 0.5)
                                : (isDark ? Colors.white10 : Colors.black12),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 10,
                                  backgroundColor: AppTheme.primary.withValues(alpha: 0.2),
                                  child: Text(
                                    author.isNotEmpty ? author[0].toUpperCase() : 'U',
                                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppTheme.primary),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(author, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                const SizedBox(width: 4),
                                Text('($role)', style: TextStyle(fontSize: 10, color: AppTheme.textSecondary)),
                                const Spacer(),
                                Text(created, style: TextStyle(fontSize: 10, color: AppTheme.textSecondary)),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(n['content'] ?? '', style: const TextStyle(fontSize: 12)),

                            // Follow-up state row
                            if (isPending) ...[
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Icon(Icons.warning_amber_rounded, size: 14, color: Colors.amber.shade900),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Follow-up Required',
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                                  ),
                                  const Spacer(),
                                  if (canEdit)
                                    FilledButton.tonal(
                                      onPressed: () => _showResolveNoteDialog(taskId, n),
                                      style: FilledButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        minimumSize: const Size(0, 28),
                                      ),
                                      child: const Text('Resolve Follow-up', style: TextStyle(fontSize: 11)),
                                    ),
                                ],
                              ),
                            ] else if (isResolved && n['follow_up_note'] != null) ...[
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: AppTheme.success.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.check_circle, size: 12, color: AppTheme.success),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        'Resolved by ${n['followed_up_name'] ?? 'Staff'}: ${n['follow_up_note']}',
                                        style: const TextStyle(fontSize: 11, color: AppTheme.success, fontWeight: FontWeight.w500),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    }).toList(),
                  ),

                const SizedBox(height: 10),
                const Divider(),

                // ── 3. MATERIAL REQUESTS & DELIVERIES ──
                TaskMaterialsSection(
                  taskId: taskId,
                  taskTitle: task['title']?.toString() ?? 'Task',
                  projectId: widget.projectId,
                  flatId: widget.flatId,
                  isAssigneeOrManager: canEdit,
                ),

                const SizedBox(height: 10),
                const Divider(),

                // ── 4. ATTACHMENTS & PHOTOS ──
                TaskAttachmentsWidget(
                  taskId: taskId,
                  canEdit: canEdit,
                ),

                // Delete Task
                if (canEdit) ...[
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => _deleteTask(taskId),
                      icon: const Icon(Icons.delete_outline, size: 16, color: Colors.red),
                      label: const Text('Delete Task', style: TextStyle(color: Colors.red, fontSize: 12)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
