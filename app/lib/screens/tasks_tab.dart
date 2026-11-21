// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../services/platform_utils.dart';
import '../theme/app_theme.dart';
import '../services/api_client.dart';
import '../state/auth_provider.dart';
import '../state/unread_tracker_provider.dart';
import '../widgets/ai_milestone_generator_sheet.dart';
import '../widgets/task_material_workflow.dart';
import '../widgets/audio_read_aloud_button.dart';
import '../widgets/task_dependency_badge.dart';
import '../widgets/task_progress_slider.dart';
import '../widgets/progress_photo_space.dart';
import '../widgets/assignee_selector.dart';

class TasksTab extends ConsumerStatefulWidget {
  final String projectId;
  const TasksTab({super.key, required this.projectId});

  @override
  ConsumerState<TasksTab> createState() => _TasksTabState();
}

class _TasksTabState extends ConsumerState<TasksTab>
    with SingleTickerProviderStateMixin {
  final TextEditingController _searchController = TextEditingController();
  late TabController _tabController;

  List<dynamic> _flats = [];
  List<dynamic> _projectTasks = [];
  List<dynamic> _milestones = [];
  List<dynamic> _users = [];
  bool _isLoading = true;

  // Kanban filters
  String _kanbanMilestoneFilter = 'all'; // 'all' or milestone ID/title
  String _selectedAreaFilter = 'all'; // 'all' or flat ID
  bool _onlyAssignedToMe = false;
  String _searchQuery = '';
  String _currentView = 'tree'; // 'tree', 'kanban'
  bool _viewInitialized = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(_onTabSelectionChanged);
    _refreshData();
  }

  void _onTabSelectionChanged() {
    if (_tabController.indexIsChanging) return;
    const views = ['tree', 'kanban'];
    if (_tabController.index < views.length) {
      final selected = views[_tabController.index];
      if (_currentView != selected) {
        setState(() => _currentView = selected);
      }
    }
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabSelectionChanged);
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refreshData() async {
    try {
      final responses = await Future.wait([
        apiClient.get('/flats?projectId=${widget.projectId}'),
        apiClient.get('/tasks?projectId=${widget.projectId}'),
        apiClient.get('/milestones?projectId=${widget.projectId}'),
        apiClient.get('/users/assignable').catchError((_) => apiClient.get('/users')).catchError((_) => apiClient.get('/flats?projectId=${widget.projectId}')),
      ]);

      final flatsResponse = responses[0];
      final tasksResponse = responses[1];
      final milestonesResponse = responses[2];
      final usersResponse = responses[3];

      if (mounted) {
        setState(() {
          _flats = flatsResponse.data is List ? List<dynamic>.from(flatsResponse.data) : [];
          _projectTasks = tasksResponse.data is List ? List<dynamic>.from(tasksResponse.data) : [];
          _milestones = milestonesResponse.data is List ? List<dynamic>.from(milestonesResponse.data) : [];
          _users = usersResponse.data is List ? List<dynamic>.from(usersResponse.data) : [];
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Failed to load flats, tasks & milestones: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── Milestone Operations ──

  Future<void> _seedDefaultMilestones() async {
    try {
      setState(() => _isLoading = true);
      await apiClient.post('/milestones/seed-defaults', data: {'projectId': widget.projectId});
      await _refreshData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Standard construction phases generated successfully!')),
        );
      }
    } catch (e) {
      debugPrint('Failed to seed milestones: $e');
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to seed phases: $e')),
        );
      }
    }
  }

  void _showAddMilestoneSheet() {
    final titleController = TextEditingController();
    final descController = TextEditingController();
    DateTime? selectedTargetDate;
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isWindowsDesktop ? Colors.transparent : AppTheme.background,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setSheetState) {
          final content = Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom + 20,
              left: 20,
              right: 20,
              top: 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Add Construction Milestone', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 14),
                  TextField(
                    controller: titleController,
                    decoration: InputDecoration(
                      labelText: 'Milestone / Phase Name *',
                      hintText: 'e.g. Phase 2: RCC Superstructure & Slabs',
                      filled: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: descController,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: 'Description (Optional)',
                      hintText: 'Key deliverables, scope of civil work...',
                      filled: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.event, color: AppTheme.accent),
                    title: Text(
                      selectedTargetDate == null
                          ? 'Set Target Completion Date (Optional)'
                          : 'Target Date: ${DateFormat('yyyy-MM-dd').format(selectedTargetDate!)}',
                      style: const TextStyle(fontSize: 14),
                    ),
                    trailing: TextButton(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: selectedTargetDate ?? DateTime.now().add(const Duration(days: 30)),
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) {
                          setSheetState(() => selectedTargetDate = picked);
                        }
                      },
                      child: Text(selectedTargetDate == null ? 'Select' : 'Change'),
                    ),
                  ),
                  const SizedBox(height: 16),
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
                                await apiClient.post('/milestones', data: {
                                  'projectId': widget.projectId,
                                  'title': title,
                                  'description': descController.text.trim().isNotEmpty ? descController.text.trim() : null,
                                  'target_date': selectedTargetDate?.toIso8601String(),
                                  'status': 'pending',
                                });
                                if (ctx.mounted) Navigator.pop(ctx);
                                _refreshData();
                              } catch (e) {
                                debugPrint('Error creating milestone: $e');
                                setSheetState(() => isSubmitting = false);
                              }
                            },
                      child: const Text('Add Milestone', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ),
          );

          if (isWindowsDesktop) {
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Container(
                  decoration: AppTheme.desktopPaneDecoration(context, radius: 24),
                  child: content,
                ),
              ),
            );
          }
          return content;
        },
      ),
    );
  }

  Future<void> _updateMilestoneStatus(Map<String, dynamic> milestone, String newStatus) async {
    try {
      await apiClient.patch('/milestones/${milestone['id']}', data: {'status': newStatus});
      _refreshData();
    } catch (e) {
      debugPrint('Failed to update milestone status: $e');
    }
  }

  Future<void> _deleteMilestone(Map<String, dynamic> milestone) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${milestone['title'] ?? 'Milestone'}'),
        content: const Text('Are you sure? Tasks linked to this milestone will be unlinked but not deleted.'),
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
      await apiClient.delete('/milestones/${milestone['id']}');
      _refreshData();
    } catch (e) {
      debugPrint('Failed to delete milestone: $e');
    }
  }

  // ── Show Milestones Management Modal ──

  void _showMilestonesRoadmapSheet() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final canEdit = ref.read(authProvider).currentUser?.role.canEdit ?? false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isWindowsDesktop ? Colors.transparent : AppTheme.background,
      builder: (modalCtx) {
        final content = StatefulBuilder(
          builder: (context, setModalState) {
            final milestoneList = _milestones.map((m) => Map<String, dynamic>.from(m as Map)).toList();
            final taskList = _projectTasks.map((t) => Map<String, dynamic>.from(t as Map)).toList();

            return DraggableScrollableSheet(
              initialChildSize: 0.8,
              minChildSize: 0.5,
              maxChildSize: 0.95,
              expand: false,
              builder: (ctx, scrollController) {
                return Container(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.timeline_rounded, color: AppTheme.accent, size: 24),
                          const SizedBox(width: 10),
                          const Text(
                            'Project Construction Milestones',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                          const Spacer(),
                          if (canEdit) ...[
                            IconButton(
                              icon: Icon(Icons.add_circle_outline, color: AppTheme.primary),
                              tooltip: 'Add Milestone',
                              onPressed: () {
                                Navigator.pop(modalCtx);
                                _showAddMilestoneSheet();
                              },
                            ),
                          ],
                          IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => Navigator.pop(modalCtx),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Track high-level phases from foundation to final client handover.',
                        style: TextStyle(fontSize: 12, color: isDark ? Colors.white60 : Colors.black54),
                      ),
                      const SizedBox(height: 16),

                      if (milestoneList.isEmpty) ...[
                        Expanded(
                          child: Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.foundation, size: 48, color: isDark ? Colors.white24 : Colors.black26),
                                const SizedBox(height: 12),
                                const Text('No milestones defined yet', style: TextStyle(fontWeight: FontWeight.bold)),
                                const SizedBox(height: 16),
                                if (canEdit) ...[
                                  FilledButton.icon(
                                    onPressed: () {
                                      Navigator.pop(modalCtx);
                                      _seedDefaultMilestones();
                                    },
                                    icon: const Icon(Icons.auto_fix_high, size: 16),
                                    label: const Text('Seed Standard Construction Phases'),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ] else ...[
                        Expanded(
                          child: ListView.builder(
                            controller: scrollController,
                            itemCount: milestoneList.length,
                            itemBuilder: (ctx, i) {
                              final m = milestoneList[i];
                              final mId = m['id']?.toString() ?? '';
                              final mTitle = m['title'] ?? 'Milestone';
                              final mDesc = m['description']?.toString();
                              final mStatus = (m['status'] ?? 'pending').toString();
                              final targetDate = m['target_date'] != null ? DateTime.tryParse(m['target_date']) : null;

                              final mTasks = taskList.where((t) {
                                final tMId = t['milestone_id']?.toString();
                                final tMName = t['milestone_name']?.toString();
                                return tMId == mId || (tMName != null && tMName == mTitle);
                              }).toList();

                              final total = mTasks.length;
                              final completed = mTasks.where((t) => t['status'] == 'completed').length;
                              final progress = total > 0 ? (completed / total) : (m['progress'] is num ? (m['progress'] as num).toDouble() : 0.0);

                              return Card(
                                margin: const EdgeInsets.only(bottom: 12),
                                elevation: 1,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide(
                                    color: mStatus == 'completed'
                                        ? AppTheme.success.withValues(alpha: 0.5)
                                        : (isDark ? Colors.white12 : Colors.black12),
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          CircleAvatar(
                                            radius: 14,
                                            backgroundColor: mStatus == 'completed'
                                                ? AppTheme.success.withValues(alpha: 0.15)
                                                : AppTheme.accent.withValues(alpha: 0.15),
                                            child: Text(
                                              '${i + 1}',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                                color: mStatus == 'completed' ? AppTheme.success : AppTheme.accent,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              mTitle,
                                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                            ),
                                          ),
                                          // Status Toggle Pill
                                          InkWell(
                                            onTap: canEdit
                                                ? () async {
                                                    final next = mStatus == 'completed'
                                                        ? 'pending'
                                                        : (mStatus == 'pending' ? 'in_progress' : 'completed');
                                                    await _updateMilestoneStatus(m, next);
                                                    setModalState(() {});
                                                  }
                                                : null,
                                            borderRadius: BorderRadius.circular(6),
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                              decoration: BoxDecoration(
                                                color: mStatus == 'completed'
                                                    ? AppTheme.success.withValues(alpha: 0.15)
                                                    : (mStatus == 'in_progress'
                                                        ? Colors.orange.withValues(alpha: 0.15)
                                                        : Colors.grey.withValues(alpha: 0.15)),
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                mStatus.toUpperCase().replaceAll('_', ' '),
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                  color: mStatus == 'completed'
                                                      ? AppTheme.success
                                                      : (mStatus == 'in_progress' ? Colors.orange : Colors.grey),
                                                ),
                                              ),
                                            ),
                                          ),
                                          if (canEdit) ...[
                                            PopupMenuButton<String>(
                                              icon: const Icon(Icons.more_vert, size: 16),
                                              padding: EdgeInsets.zero,
                                              constraints: const BoxConstraints(),
                                              onSelected: (val) {
                                                if (val == 'delete') {
                                                  Navigator.pop(modalCtx);
                                                  _deleteMilestone(m);
                                                }
                                                if (val == 'filter') {
                                                  Navigator.pop(modalCtx);
                                                  setState(() => _kanbanMilestoneFilter = mId);
                                                }
                                              },
                                              itemBuilder: (pctx) => [
                                                const PopupMenuItem(value: 'filter', child: Text('Filter Kanban to this Phase')),
                                                const PopupMenuItem(value: 'delete', child: Text('Delete Phase', style: TextStyle(color: Colors.red))),
                                              ],
                                            ),
                                          ],
                                        ],
                                      ),
                                      if (mDesc != null && mDesc.isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text(mDesc, style: TextStyle(fontSize: 11, color: isDark ? Colors.white60 : Colors.black54)),
                                      ],
                                      const SizedBox(height: 8),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            '$completed of $total tasks completed (${(progress * 100).toInt()}%)',
                                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                                          ),
                                          if (targetDate != null)
                                            Text(
                                              'Due: ${DateFormat('yyyy-MM-dd').format(targetDate)}',
                                              style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.black54),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(3),
                                        child: LinearProgressIndicator(
                                          value: progress,
                                          minHeight: 5,
                                          backgroundColor: isDark ? Colors.white12 : Colors.black12,
                                          valueColor: AlwaysStoppedAnimation<Color>(
                                            progress >= 1.0 ? AppTheme.success : AppTheme.accent,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            );
          },
        );

        if (isWindowsDesktop) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620, maxHeight: 700),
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

  // ── Universal Task Creation Sheet ──

  void _showCreateTaskSheet({
    String? defaultStatus,
    String? defaultMilestoneId,
    String? defaultMilestoneName,
    String? defaultFlatId,
    DateTime? defaultDate,
  }) {
    final titleController = TextEditingController();
    final descController = TextEditingController();
    final manualSubtaskController = TextEditingController();
    final List<String> subtasks = [];
    final List<String> selectedUserIds = [];
    String selectedStatus = defaultStatus ?? 'todo';
    String? selectedMilestoneId = defaultMilestoneId;
    String? selectedMilestoneName = defaultMilestoneName;
    String? selectedFlatId = defaultFlatId;
    String priority = 'medium';
    DateTime? dueDate = defaultDate;
    bool isSubmitting = false;
    bool isGeneratingAiSubtasks = false;

    final flatList = _flats.map((f) => Map<String, dynamic>.from(f as Map)).toList();
    final milestoneList = _milestones.map((m) => Map<String, dynamic>.from(m as Map)).toList();

    if (selectedMilestoneId == null && milestoneList.isNotEmpty) {
      selectedMilestoneId = milestoneList.first['id']?.toString();
      selectedMilestoneName = milestoneList.first['title']?.toString();
    }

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
                bottom: MediaQuery.of(context).viewInsets.bottom + 20,
                left: 20,
                right: 20,
                top: 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Create New Task', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 14),
                    TextField(
                      controller: titleController,
                      decoration: InputDecoration(
                        labelText: 'Task Title *',
                        hintText: 'e.g. Shuttering inspection for 2nd floor slab',
                        filled: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: descController,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: 'Description (Optional)',
                        hintText: 'Specifications, safety guidelines...',
                        filled: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Milestone Selector
                    if (milestoneList.isNotEmpty) ...[
                      DropdownButtonFormField<String>(
                        value: selectedMilestoneId,
                        decoration: InputDecoration(
                          labelText: 'Milestone / Phase',
                          filled: true,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        items: milestoneList.map((m) {
                          return DropdownMenuItem<String>(
                            value: m['id']?.toString(),
                            child: Text(m['title']?.toString() ?? 'Phase', overflow: TextOverflow.ellipsis),
                          );
                        }).toList(),
                        onChanged: (val) {
                          final match = milestoneList.firstWhere((m) => m['id']?.toString() == val, orElse: () => {});
                          setSheetState(() {
                            selectedMilestoneId = val;
                            selectedMilestoneName = match['title']?.toString();
                          });
                        },
                      ),
                      const SizedBox(height: 12),
                    ],
                    // Flat / Area Selector
                    if (flatList.isNotEmpty) ...[
                      DropdownButtonFormField<String?>(
                        value: selectedFlatId,
                        decoration: InputDecoration(
                          labelText: 'Unit / Area (Optional)',
                          filled: true,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        items: [
                          const DropdownMenuItem<String?>(value: null, child: Text('Entire Project (Common)')),
                          ...flatList.map((f) {
                            final isCommon = f['category'] == 'common_area';
                            return DropdownMenuItem<String?>(
                              value: f['id']?.toString(),
                              child: Text(
                                '${isCommon ? "🏢" : "🚪"} ${f["flat_number"]}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }),
                        ],
                        onChanged: (val) => setSheetState(() => selectedFlatId = val),
                      ),
                      const SizedBox(height: 12),
                    ],
                    // Status & Priority row
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: selectedStatus,
                            decoration: InputDecoration(
                              labelText: 'Initial Status',
                              filled: true,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            items: const [
                              DropdownMenuItem(value: 'todo', child: Text('To Do')),
                              DropdownMenuItem(value: 'in_progress', child: Text('In Progress')),
                              DropdownMenuItem(value: 'completed', child: Text('Completed')),
                            ],
                            onChanged: (val) {
                              if (val != null) setSheetState(() => selectedStatus = val);
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: priority,
                            decoration: InputDecoration(
                              labelText: 'Priority',
                              filled: true,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            items: const [
                              DropdownMenuItem(value: 'low', child: Text('Low Priority')),
                              DropdownMenuItem(value: 'medium', child: Text('Medium')),
                              DropdownMenuItem(value: 'high', child: Text('High Priority')),
                            ],
                            onChanged: (val) {
                              if (val != null) setSheetState(() => priority = val);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Due Date
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.calendar_today, color: AppTheme.accent),
                      title: Text(
                        dueDate == null
                            ? 'Set Due Date (Optional)'
                            : 'Due: ${DateFormat('yyyy-MM-dd').format(dueDate!)}',
                        style: const TextStyle(fontSize: 14),
                      ),
                      trailing: TextButton(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: dueDate ?? DateTime.now().add(const Duration(days: 7)),
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) setSheetState(() => dueDate = picked);
                        },
                        child: Text(dueDate == null ? 'Set Date' : 'Change'),
                      ),
                    ),
                    const SizedBox(height: 12),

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
                        // AI Agent Breakdown Button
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
                                    final areaObj = flatList.firstWhere(
                                      (f) => f['id']?.toString() == selectedFlatId,
                                      orElse: () => {},
                                    );
                                    final res = await apiClient.post(
                                      '/assistant/tasks/generate-subtasks',
                                      data: {
                                        'taskTitle': title,
                                        'taskDescription': descController.text.trim(),
                                        'milestoneName': selectedMilestoneName,
                                        'areaName': areaObj['flat_number'] ?? 'Site',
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
                          'No subtasks yet. Type above to add manually or tap "AI Breakdown".',
                          style: TextStyle(fontSize: 11, color: isDark ? Colors.white38 : Colors.black38),
                        ),
                      )
                    else
                      Container(
                        constraints: const BoxConstraints(maxHeight: 200),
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
                                    'flatId': selectedFlatId,
                                    'title': title,
                                    'description': descController.text.trim().isNotEmpty ? descController.text.trim() : null,
                                    'milestoneId': selectedMilestoneId,
                                    'milestoneName': selectedMilestoneName,
                                    'status': selectedStatus,
                                    'priority': priority,
                                    'dueDate': dueDate?.toIso8601String(),
                                    'assignedUserIds': selectedUserIds,
                                    'assignedTo': selectedUserIds.isNotEmpty ? selectedUserIds.first : null,
                                    'subtasks': subtasks.map((s) => ({'title': s})).toList(),
                                  });
                                  if (sheetContext.mounted) Navigator.pop(sheetContext);
                                  _refreshData();
                                } catch (e) {
                                  debugPrint('Error creating task: $e');
                                  setSheetState(() => isSubmitting = false);
                                }
                              },
                        child: const Text('Create Task', style: TextStyle(fontWeight: FontWeight.bold)),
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
              constraints: const BoxConstraints(maxWidth: 520),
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

  // ── Universal Task Detail / Edit Modal ──

  void _showTaskDetailSheet(Map<String, dynamic> task) {
    final subtasks = (task['subtasks'] as List?) ?? [];
    final currentStatus = (task['status'] ?? 'todo').toString();
    final milestone = task['milestone_name'] ?? 'General Phase';
    final area = task['flat']?['flat_number'] ?? task['area_name'] ?? 'Project Common';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isWindowsDesktop ? Colors.transparent : AppTheme.background,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setDetailState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom + 20,
                left: 20,
                right: 20,
                top: 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            task['title'] ?? 'Task Details',
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                        ),
                        AudioReadAloudButton(
                          text: '${task['title'] ?? ''}. ${task['description'] ?? ''}',
                          iconSize: 20,
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.red),
                          onPressed: () async {
                            final conf = await showDialog<bool>(
                              context: context,
                              builder: (dctx) => AlertDialog(
                                title: const Text('Delete Task'),
                                content: const Text('Are you sure you want to delete this task?'),
                                actions: [
                                  TextButton(onPressed: () => Navigator.pop(dctx, false), child: const Text('Cancel')),
                                  TextButton(onPressed: () => Navigator.pop(dctx, true), child: const Text('Delete', style: TextStyle(color: Colors.red))),
                                ],
                              ),
                            );
                            if (conf == true) {
                              await apiClient.delete('/tasks/${task['id']}');
                              if (sheetContext.mounted) Navigator.pop(sheetContext);
                              _refreshData();
                            }
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    // Badges
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        Chip(
                          avatar: const Icon(Icons.timeline, size: 14),
                          label: Text(milestone, style: const TextStyle(fontSize: 11)),
                        ),
                        Chip(
                          avatar: const Icon(Icons.location_on_outlined, size: 14),
                          label: Text(area, style: const TextStyle(fontSize: 11)),
                        ),
                        if (task['priority'] != null)
                          Chip(
                            label: Text(
                              'Priority: ${(task['priority'] as String).toUpperCase()}',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Assignees section
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.assignment_ind_rounded, size: 16),
                            SizedBox(width: 6),
                            Text('Assigned Users:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                          ],
                        ),
                        if (_users.isNotEmpty)
                          TextButton.icon(
                            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                            onPressed: () async {
                              final List<String> currentIds = (task['assigned_user_ids'] as List?)
                                  ?.map((u) => u.toString())
                                  .toList() ?? (task['assigned_to'] != null ? [task['assigned_to'].toString()] : []);
                              final updated = await AssigneeSelector.showPicker(
                                context,
                                users: _users,
                                initialSelectedIds: currentIds,
                                title: 'Assign Users to Task',
                              );
                              if (updated != null) {
                                await apiClient.patch('/tasks/${task['id']}', data: {'assignedUserIds': updated});
                                _refreshData();
                                if (sheetContext.mounted) Navigator.pop(sheetContext);
                              }
                            },
                            icon: const Icon(Icons.edit, size: 14),
                            label: const Text('Edit Assignees', style: TextStyle(fontSize: 11)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (((task['assignees'] as List?) ?? []).isEmpty)
                      const Text('No users assigned yet.', style: TextStyle(fontSize: 12, color: Colors.grey))
                    else
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: ((task['assignees'] as List?) ?? []).map((a) {
                          final aName = (a['name'] ?? 'User').toString();
                          final aRole = (a['role'] ?? '').toString();
                          return Chip(
                            avatar: CircleAvatar(
                              radius: 10,
                              child: Text(aName.isNotEmpty ? aName[0].toUpperCase() : 'U', style: const TextStyle(fontSize: 9)),
                            ),
                            label: Text(aRole.isNotEmpty ? '$aName ($aRole)' : aName, style: const TextStyle(fontSize: 11)),
                          );
                        }).toList(),
                      ),
                    const SizedBox(height: 14),
                    // Quick Status Switcher
                    const Text('Change Status:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: ChoiceChip(
                            label: const Center(child: Text('To Do')),
                            selected: currentStatus == 'todo',
                            onSelected: (val) async {
                              if (val) {
                                await apiClient.patch('/tasks/${task['id']}', data: {'status': 'todo'});
                                if (sheetContext.mounted) Navigator.pop(sheetContext);
                                _refreshData();
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ChoiceChip(
                            label: const Center(child: Text('In Progress')),
                            selected: currentStatus == 'in_progress',
                            onSelected: (val) async {
                              if (val) {
                                await apiClient.patch('/tasks/${task['id']}', data: {'status': 'in_progress'});
                                if (sheetContext.mounted) Navigator.pop(sheetContext);
                                _refreshData();
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ChoiceChip(
                            label: const Center(child: Text('Completed')),
                            selected: currentStatus == 'completed',
                            selectedColor: AppTheme.success.withValues(alpha: 0.2),
                            onSelected: (val) async {
                              if (val) {
                                await apiClient.patch('/tasks/${task['id']}', data: {'status': 'completed'});
                                if (sheetContext.mounted) Navigator.pop(sheetContext);
                                _refreshData();
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TaskDependencyBadge(
                      task: task,
                      allTasks: _projectTasks,
                      onOverrideCompleted: () {
                        _refreshData();
                        if (sheetContext.mounted) Navigator.pop(sheetContext);
                      },
                    ),
                    const SizedBox(height: 14),
                    // Progress Slider & Quantity Stepper
                    TaskProgressSlider(
                      task: task,
                      canEdit: ref.read(authProvider).currentUser?.role.canEdit ?? false,
                      onProgressChanged: () {
                        _refreshData();
                      },
                    ),
                    const SizedBox(height: 14),
                    // Photo Proof Space
                    ProgressPhotoSpace(
                      projectId: widget.projectId,
                      taskId: task['id'].toString(),
                      taskTitle: (task['title'] ?? 'Task').toString(),
                      projectName: 'SiteSync',
                      flatNumber: area,
                      initialAttachments: (task['attachments'] as List?)?.map((a) => Map<String, dynamic>.from(a as Map)).toList() ?? [],
                      dailyMediaLimit: 5,
                      canUpload: ref.read(authProvider).currentUser?.role.canEdit ?? false,
                      onAttachmentAdded: (att) {
                        _refreshData();
                      },
                    ),
                    const SizedBox(height: 16),
                    // Subtasks
                    Text(
                      'Subtasks (${subtasks.where((s) => s['status'] == 'completed').length}/${subtasks.length}):',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    if (subtasks.isEmpty)
                      const Text('No subtasks attached to this item.', style: TextStyle(fontSize: 12, color: Colors.grey))
                    else
                      ...subtasks.map((st) {
                        final isDone = st['status'] == 'completed';
                        return CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            st['title'] ?? '',
                            style: TextStyle(
                              fontSize: 13,
                              decoration: isDone ? TextDecoration.lineThrough : null,
                            ),
                          ),
                          value: isDone,
                          onChanged: (val) async {
                            final newStatus = val == true ? 'completed' : 'todo';
                            setDetailState(() {
                              st['status'] = newStatus;
                            });
                            final subs = (task['subtasks'] as List?) ?? [];
                            final completedSubs = subs.where((s) => s['status'] == 'completed').length;
                            final newRatio = subs.isNotEmpty ? (completedSubs / subs.length) : (newStatus == 'completed' ? 1.0 : 0.0);
                            final newPct = (newRatio * 100).round();
                            final newOverallStatus = newPct == 100 ? 'completed' : (newPct > 0 ? 'in_progress' : (task['status'] ?? 'todo'));
                            setDetailState(() {
                              task['progress_pct'] = newPct;
                              task['status'] = newOverallStatus;
                            });
                            try {
                              await apiClient.patch(
                                '/tasks/${task['id']}/subtasks/${st['id']}',
                                data: {'status': newStatus},
                              );
                              await apiClient.patch(
                                '/tasks/${task['id']}',
                                data: {'progress_pct': newPct, 'status': newOverallStatus},
                              );
                            } catch (e) {
                              debugPrint('Failed to update subtask: $e');
                            }
                            _refreshData();
                          },
                        );
                      }),
                    const SizedBox(height: 12),
                    // Materials Section
                    TaskMaterialsSection(
                      taskId: task['id'].toString(),
                      taskTitle: (task['title'] ?? 'Task').toString(),
                      projectId: widget.projectId,
                      flatId: task['flat_id']?.toString() ?? task['flat']?['id']?.toString(),
                      areaName: area,
                      isAssigneeOrManager: true,
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    final currentUser = ref.watch(authProvider).currentUser;
    ref.watch(unreadTrackerProvider);
    final canEdit = currentUser?.role.canEdit ?? false;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (!_viewInitialized) {
      final isSiteManager = currentUser?.role.name.toLowerCase() == 'site_manager' ||
          currentUser?.role.toString().contains('site_manager') == true;
      if (!isWindowsDesktop && isSiteManager) {
        _currentView = 'tree';
        _tabController.index = 0;
      } else {
        _currentView = 'kanban';
        _tabController.index = 1;
      }
      _viewInitialized = true;
    }

    final flatList = _flats.map((f) => Map<String, dynamic>.from(f as Map)).toList();
    final taskList = _projectTasks.map((t) => Map<String, dynamic>.from(t as Map)).toList();
    final milestoneList = _milestones.map((m) => Map<String, dynamic>.from(m as Map)).toList();

    // Calculate Overall Project Progress Metrics
    final totalTasks = taskList.length;
    final completedTasks = taskList.where((t) => t['status'] == 'completed').length;
    final inProgressTasks = taskList.where((t) => t['status'] == 'in_progress').length;
    final todoTasks = taskList.where((t) => (t['status'] ?? 'todo') == 'todo').length;
    final overallProgress = totalTasks > 0 ? (completedTasks / totalTasks) : 0.0;
    final completedMilestones = milestoneList.where((m) => m['status'] == 'completed' || (m['progress'] ?? 0) >= 1.0).length;

    // Filter Tasks for Kanban
    final filteredTasks = taskList.where((t) {
      // 0. Only Assigned to Me filter
      if (_onlyAssignedToMe && currentUser != null) {
        final assignedTo = t['assigned_to']?.toString();
        final assignedUserIds = (t['assigned_user_ids'] as List?)?.map((u) => u.toString()).toList() ?? [];
        final myId = currentUser.id;
        if (assignedTo != myId && !assignedUserIds.contains(myId)) {
          return false;
        }
      }
      // 1. Milestone filter
      if (_kanbanMilestoneFilter != 'all') {
        final mId = t['milestone_id']?.toString() ?? t['milestone_name']?.toString();
        if (mId != _kanbanMilestoneFilter) return false;
      }
      // 2. Area/Flat filter
      if (_selectedAreaFilter != 'all') {
        final flatId = t['flat']?['id']?.toString() ?? t['flat_id']?.toString();
        if (flatId != _selectedAreaFilter) return false;
      }
      // 3. Search query
      if (_searchQuery.trim().isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final title = (t['title'] ?? '').toString().toLowerCase();
        final desc = (t['description'] ?? '').toString().toLowerCase();
        final area = (t['flat']?['flat_number'] ?? t['area_name'] ?? '').toString().toLowerCase();
        final mName = (t['milestone_name'] ?? '').toString().toLowerCase();
        if (!title.contains(q) && !desc.contains(q) && !area.contains(q) && !mName.contains(q)) {
          return false;
        }
      }
      return true;
    }).toList();

    final todoTasksList = filteredTasks.where((t) => (t['status'] ?? 'todo') == 'todo').toList();
    final inProgressTasksList = filteredTasks.where((t) => t['status'] == 'in_progress').toList();
    final completedTasksList = filteredTasks.where((t) => t['status'] == 'completed').toList();

    return NestedScrollView(
      headerSliverBuilder: (context, innerBoxIsScrolled) {
        return [
          SliverToBoxAdapter(
            child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── 1. Sleek Project Progress Banner ──
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF142238) : Colors.white,
            border: Border(bottom: BorderSide(color: isDark ? Colors.white12 : Colors.black12)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: isDark
                        ? [const Color(0xFF1A2E4C), const Color(0xFF0F1E33)]
                        : [const Color(0xFF1E3A8A), const Color(0xFF2563EB)],
                  ),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.1),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: 44,
                          height: 44,
                          child: CircularProgressIndicator(
                            value: overallProgress,
                            backgroundColor: Colors.white24,
                            valueColor: const AlwaysStoppedAnimation<Color>(Colors.greenAccent),
                            strokeWidth: 5,
                          ),
                        ),
                        Text(
                          '${(overallProgress * 100).toInt()}%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Project Work Progress',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              Text(
                                '$completedTasks/$totalTasks Completed',
                                style: const TextStyle(color: Colors.white70, fontSize: 11),
                              ),
                              Text(
                                '$inProgressTasks In Progress',
                                style: const TextStyle(color: Colors.amberAccent, fontSize: 11),
                              ),
                              Text(
                                '$todoTasks To Do',
                                style: const TextStyle(color: Colors.white60, fontSize: 11),
                              ),
                              if (milestoneList.isNotEmpty)
                                Text(
                                  '$completedMilestones/${milestoneList.length} Phases Done',
                                  style: const TextStyle(color: Colors.lightBlueAccent, fontSize: 11),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 10),

              // ── 2. Responsive Toolbar: Search, Filters & Action Buttons ──
              LayoutBuilder(
                builder: (context, toolbarConstraints) {
                  final isCompact = toolbarConstraints.maxWidth < 650;

                  final searchBox = SizedBox(
                    height: 38,
                    child: TextField(
                      controller: _searchController,
                      onChanged: (v) => setState(() => _searchQuery = v),
                      style: const TextStyle(fontSize: 12),
                      decoration: InputDecoration(
                        hintText: 'Search tasks...',
                        prefixIcon: const Icon(Icons.search, size: 16),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 14),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = '');
                                },
                              )
                            : null,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                        filled: true,
                        fillColor: isDark ? const Color(0xFF0F1A2A) : const Color(0xFFF1F5F9),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  );

                  final actionButtons = SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (flatList.isNotEmpty) ...[
                          DropdownButton<String>(
                            value: _selectedAreaFilter,
                            underline: const SizedBox(),
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark ? Colors.white : Colors.black87,
                              fontWeight: FontWeight.w600,
                            ),
                            items: [
                              const DropdownMenuItem(value: 'all', child: Text('All Areas')),
                              ...flatList.map((f) {
                                return DropdownMenuItem<String>(
                                  value: f['id'].toString(),
                                  child: Text(f["flat_number"].toString()),
                                );
                              }),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _selectedAreaFilter = v);
                            },
                          ),
                          const SizedBox(width: 8),
                        ],
                        OutlinedButton.icon(
                          onPressed: _showMilestonesRoadmapSheet,
                          icon: const Icon(Icons.timeline_rounded, size: 15),
                          label: Text(
                            milestoneList.isEmpty ? 'Phases' : 'Phases (${milestoneList.length})',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            minimumSize: const Size(0, 36),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (canEdit) ...[
                          FilledButton.icon(
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('Add Task', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                            onPressed: () => _showCreateTaskSheet(),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppTheme.primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              minimumSize: const Size(0, 36),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filledTonal(
                            icon: const Icon(Icons.auto_awesome, size: 16),
                            tooltip: 'AI Workflow Generator',
                            onPressed: () => AiMilestoneGeneratorSheet.show(
                              context,
                              projectId: widget.projectId,
                              flats: flatList,
                              onWorkflowApplied: _refreshData,
                            ),
                            style: IconButton.styleFrom(
                              backgroundColor: AppTheme.accent,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(36, 36),
                              padding: EdgeInsets.zero,
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        IconButton(
                          icon: const Icon(Icons.refresh, size: 18),
                          tooltip: 'Refresh',
                          onPressed: _refreshData,
                        ),
                      ],
                    ),
                  );

                  if (isCompact) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        searchBox,
                        const SizedBox(height: 8),
                        actionButtons,
                      ],
                    );
                  }

                  return Row(
                    children: [
                      Expanded(child: searchBox),
                      const SizedBox(width: 12),
                      actionButtons,
                    ],
                  );
                },
              ),
            ],
          ),
        ),

        // ── 3. Milestone Phase & Assignment Filter Chip Bar ──
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0F1A2A) : const Color(0xFFF8FAFC),
            border: Border(bottom: BorderSide(color: isDark ? Colors.white12 : Colors.black12)),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                FilterChip(
                  avatar: Icon(
                    Icons.person_rounded,
                    size: 14,
                    color: _onlyAssignedToMe ? Colors.white : AppTheme.primary,
                  ),
                  label: const Text('Assigned to Me', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                  selected: _onlyAssignedToMe,
                  selectedColor: AppTheme.primary,
                  checkmarkColor: Colors.white,
                  labelStyle: TextStyle(
                    color: _onlyAssignedToMe ? Colors.white : (isDark ? Colors.white : Colors.black87),
                    fontSize: 11,
                  ),
                  onSelected: (val) => setState(() => _onlyAssignedToMe = val),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text('All Phases (${taskList.length})', style: const TextStyle(fontSize: 11)),
                  selected: _kanbanMilestoneFilter == 'all',
                  onSelected: (val) {
                    if (val) setState(() => _kanbanMilestoneFilter = 'all');
                  },
                ),
                const SizedBox(width: 8),
                  ...milestoneList.map((m) {
                    final mId = m['id']?.toString() ?? m['title']?.toString();
                    final mTitle = m['title']?.toString() ?? 'Phase';
                    final isSel = _kanbanMilestoneFilter == mId;
                    final progress = (m['progress'] is num ? (m['progress'] as num).toDouble() : 0.0);

                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        avatar: progress >= 1.0
                            ? const Icon(Icons.check_circle, size: 14, color: AppTheme.success)
                            : null,
                        label: Text(
                          '$mTitle (${(progress * 100).toInt()}%)',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                          ),
                        ),
                        selected: isSel,
                        onSelected: (val) {
                          if (val) setState(() => _kanbanMilestoneFilter = mId ?? 'all');
                        },
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
    SliverPersistentHeader(
          pinned: true,
          delegate: _SliverTabBarDelegate(
            height: 52,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF142238) : Colors.white,
                border: Border(bottom: BorderSide(color: isDark ? Colors.white12 : Colors.black12)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 38,
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: TabBar(
                        controller: _tabController,
                        indicatorSize: TabBarIndicatorSize.tab,
                        indicator: BoxDecoration(
                          color: AppTheme.primary,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        labelColor: Colors.white,
                        unselectedLabelColor: isDark ? Colors.white60 : Colors.black54,
                        labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                        unselectedLabelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                        dividerColor: Colors.transparent,
                        tabs: const [
                          Tab(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.account_tree_outlined, size: 15),
                                SizedBox(width: 5),
                                Text('Checklist'),
                              ],
                            ),
                          ),
                          Tab(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.view_kanban_outlined, size: 15),
                                SizedBox(width: 5),
                                Text('Kanban'),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${filteredTasks.length}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white70 : Colors.black54,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ];
    },
    body: TabBarView(
      controller: _tabController,
      children: [
        _buildChecklistTreeView(filteredTasks, milestoneList, isDark, canEdit),
        _buildKanbanView(todoTasksList, inProgressTasksList, completedTasksList, isDark, canEdit),
      ],
    ),
  );
}

  // ── Kanban View Builder ──
  Widget _buildKanbanView(
    List<Map<String, dynamic>> todoTasksList,
    List<Map<String, dynamic>> inProgressTasksList,
    List<Map<String, dynamic>> completedTasksList,
    bool isDark,
    bool canEdit,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableHeight = constraints.maxHeight;
        final screenWidth = constraints.maxWidth;
        // On phones, width is ~82% of screen width so the next column peeks; on desktop, fixed 320.
        final columnWidth = screenWidth < 500
            ? (screenWidth * 0.82).clamp(280.0, 330.0)
            : 320.0;
        final columnHeight = availableHeight > 120 ? availableHeight - 24 : 520.0;

        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildKanbanColumn(
                title: 'To Do',
                columnTasks: todoTasksList,
                accentColor: Colors.blueGrey,
                statusKey: 'todo',
                isDark: isDark,
                canEdit: canEdit,
                width: columnWidth,
                height: columnHeight,
              ),
              const SizedBox(width: 14),
              _buildKanbanColumn(
                title: 'In Progress',
                columnTasks: inProgressTasksList,
                accentColor: Colors.orange,
                statusKey: 'in_progress',
                isDark: isDark,
                canEdit: canEdit,
                width: columnWidth,
                height: columnHeight,
              ),
              const SizedBox(width: 14),
              _buildKanbanColumn(
                title: 'Completed',
                columnTasks: completedTasksList,
                accentColor: AppTheme.success,
                statusKey: 'completed',
                isDark: isDark,
                canEdit: canEdit,
                width: columnWidth,
                height: columnHeight,
              ),
            ],
          ),
        );
      },
    );
  }

  // ── Layman Checklist Tree View Builder ──
  Widget _buildChecklistTreeView(
    List<Map<String, dynamic>> filteredTasks,
    List<Map<String, dynamic>> milestoneList,
    bool isDark,
    bool canEdit,
  ) {
    if (filteredTasks.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.checklist_rtl_rounded, size: 54, color: isDark ? Colors.white24 : Colors.black26),
            const SizedBox(height: 12),
            Text(
              'No tasks found for current filter.',
              style: TextStyle(color: isDark ? Colors.white60 : Colors.black54),
            ),
            if (canEdit) ...[
              const SizedBox(height: 12),
              ElevatedButton.icon(
                icon: const Icon(Icons.add),
                label: const Text('Add First Task'),
                onPressed: () => _showCreateTaskSheet(),
              ),
            ],
          ],
        ),
      );
    }

    // Group tasks by milestone
    final Map<String, List<Map<String, dynamic>>> grouped = {};
    for (final t in filteredTasks) {
      final mName = (t['milestone_name'] ?? 'General Construction').toString();
      grouped.putIfAbsent(mName, () => []).add(t);
    }

    final groupEntries = grouped.entries.toList();

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: groupEntries.length,
      itemBuilder: (ctx, i) {
        final entry = groupEntries[i];
        final mTitle = entry.key;
        final mTasks = entry.value;
        final mCompleted = mTasks.where((t) => t['status'] == 'completed').length;
        final mProgress = mTasks.isNotEmpty ? (mCompleted / mTasks.length) : 0.0;

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          elevation: 1,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              initiallyExpanded: true,
              leading: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 36,
                    height: 36,
                    child: CircularProgressIndicator(
                      value: mProgress,
                      strokeWidth: 4,
                      backgroundColor: isDark ? Colors.white12 : Colors.black12,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        mProgress >= 1.0 ? AppTheme.success : AppTheme.primary,
                      ),
                    ),
                  ),
                  Text(
                    '${(mProgress * 100).toInt()}%',
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              title: Text(
                mTitle,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              subtitle: Text(
                '$mCompleted/${mTasks.length} tasks completed',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),
              children: mTasks.map((t) => _buildChecklistTaskTile(t, isDark, canEdit)).toList(),
            ),
          ),
        );
      },
    );
  }

  // ── Layman Task Tile Builder ──
  Widget _buildChecklistTaskTile(
    Map<String, dynamic> t,
    bool isDark,
    bool canEdit,
  ) {
    final status = (t['status'] ?? 'todo').toString();
    final isDone = status == 'completed';
    final isInProgress = status == 'in_progress';
    final area = (t['flat']?['flat_number'] ?? t['area_name'] ?? 'Common').toString();
    final subtasks = (t['subtasks'] as List?) ?? [];
    final completedSub = subtasks.where((s) => s['status'] == 'completed').length;
    final totalSub = subtasks.length;
    final hasSubtasks = totalSub > 0;
    final double completionRatio = hasSubtasks
        ? (completedSub / totalSub).clamp(0.0, 1.0)
        : (isDone ? 1.0 : (isInProgress ? 0.5 : 0.0));
    final int completionPct = (completionRatio * 100).round();

    return InkWell(
      onTap: () => _showTaskDetailSheet(t),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: isDark ? Colors.white10 : Colors.black12)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // 1. One-tap Status Button
                IconButton(
                  iconSize: 26,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  icon: Icon(
                    isDone
                        ? Icons.check_circle_rounded
                        : isInProgress
                            ? Icons.play_circle_fill_rounded
                            : Icons.radio_button_unchecked_rounded,
                    color: isDone
                        ? AppTheme.success
                        : isInProgress
                            ? Colors.orange
                            : (isDark ? Colors.white38 : Colors.black38),
                  ),
                  onPressed: canEdit
                      ? () async {
                          final nextStatus = isDone ? 'todo' : (isInProgress ? 'completed' : 'in_progress');
                          await apiClient.patch('/tasks/${t['id']}', data: {'status': nextStatus});
                          _refreshData();
                        }
                      : null,
                ),
                const SizedBox(width: 10),

                // 2. Task Title & Area
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: Colors.blue.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              area,
                              style: TextStyle(
                                fontSize: 10,
                                color: Colors.blue.shade700,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          if (t['needs_follow_up'] == true) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(
                                color: Colors.amber.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'Follow-up',
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.amber.shade900,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        t['title'] ?? '',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          decoration: isDone ? TextDecoration.lineThrough : null,
                          color: isDone ? (isDark ? Colors.white38 : Colors.black38) : null,
                        ),
                      ),
                    ],
                  ),
                ),

                // 3. Audio Read Aloud Button
                AudioReadAloudButton(
                  text: '${t['title'] ?? ''}. ${t['description'] ?? ''}',
                  iconSize: 18,
                ),
                const SizedBox(width: 4),

                // 4. Chevron Indicator
                const Icon(Icons.chevron_right, size: 20, color: Colors.grey),
              ],
            ),

            // Dependency Badge if locked
            TaskDependencyBadge(
              task: t,
              allTasks: _projectTasks,
              onOverrideCompleted: _refreshData,
            ),

            // Progress Bar & Subtask counter
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: completionRatio,
                      backgroundColor: isDark ? Colors.white10 : Colors.black12,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        isDone ? AppTheme.success : (isInProgress ? Colors.orange : Colors.grey),
                      ),
                      minHeight: 4,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '$completionPct%',
                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                ),
                if (hasSubtasks) ...[
                  const SizedBox(width: 10),
                  Icon(
                    completedSub == totalSub ? Icons.check_circle : Icons.checklist,
                    size: 12,
                    color: completedSub == totalSub ? AppTheme.success : (isDark ? Colors.white54 : Colors.black45),
                  ),
                  const SizedBox(width: 3),
                  Text(
                    '$completedSub/$totalSub',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: completedSub == totalSub ? FontWeight.bold : FontWeight.normal,
                      color: completedSub == totalSub ? AppTheme.success : (isDark ? Colors.white54 : Colors.black45),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ── Kanban Column Builder with Drag-and-Drop ──

  Widget _buildKanbanColumn({
    required String title,
    required List<Map<String, dynamic>> columnTasks,
    required Color accentColor,
    required String statusKey,
    required bool isDark,
    required bool canEdit,
    required double width,
    required double height,
  }) {
    return DragTarget<Map<String, dynamic>>(
      onWillAcceptWithDetails: (details) => canEdit,
      onAcceptWithDetails: (details) async {
        final draggedTask = details.data;
        if (draggedTask['status'] != statusKey) {
          await apiClient.patch('/tasks/${draggedTask['id']}', data: {'status': statusKey});
          _refreshData();
        }
      },
      builder: (context, candidateData, rejectedData) {
        final isHovered = candidateData.isNotEmpty;

        return Container(
          width: width,
          height: height,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: isHovered
                ? accentColor.withValues(alpha: 0.08)
                : (isDark ? const Color(0xFF142238) : const Color(0xFFF1F5F9)),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isHovered ? accentColor : (isDark ? Colors.white12 : Colors.black12),
              width: isHovered ? 2 : 1,
            ),
          ),
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Column Header
              Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(color: accentColor, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 8),
                  Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white10 : Colors.black12,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${columnTasks.length}',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (canEdit) ...[
                    const SizedBox(width: 6),
                    IconButton(
                      icon: const Icon(Icons.add, size: 16),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      tooltip: 'Add task to $title',
                      onPressed: () => _showCreateTaskSheet(defaultStatus: statusKey),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              const Divider(height: 1),
              const SizedBox(height: 6),

              // Cards List inside Expanded - strict bounds so cards NEVER go beyond the box!
              Expanded(
                child: columnTasks.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          child: Text(
                            'No tasks in $title',
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark ? Colors.white30 : Colors.black38,
                            ),
                          ),
                        ),
                      )
                    : ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.only(top: 2, bottom: 8),
                        itemCount: columnTasks.length,
                        itemBuilder: (ctx, i) {
                          final t = columnTasks[i];
                          return _buildKanbanCard(t, statusKey, isDark, canEdit);
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ── Kanban Card Builder ──

  Widget _buildKanbanCard(
    Map<String, dynamic> t,
    String statusKey,
    bool isDark,
    bool canEdit,
  ) {
    final area = (t['flat']?['flat_number'] ?? t['area_name'] ?? 'Common').toString();
    final milestone = (t['milestone_name'] ?? 'General Phase').toString();
    final subtasks = (t['subtasks'] as List?) ?? [];
    final completedSub = subtasks.where((s) => s['status'] == 'completed').length;
    final totalSub = subtasks.length;
    final hasSubtasks = totalSub > 0;
    final isDone = statusKey == 'completed';
    final isInProgress = statusKey == 'in_progress';
    final double completionRatio = hasSubtasks
        ? (completedSub / totalSub).clamp(0.0, 1.0)
        : (isDone ? 1.0 : (isInProgress ? 0.5 : 0.0));
    final int completionPct = (completionRatio * 100).round();

    Widget cardContent = Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: t['needs_follow_up'] == true
              ? Colors.amber.shade700
              : (isDark ? Colors.white12 : Colors.black12),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _showTaskDetailSheet(t),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top tags: Location & Milestone
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.blue.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      area,
                      style: TextStyle(fontSize: 10, color: Colors.blue.shade700, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      milestone,
                      style: TextStyle(fontSize: 10, color: isDark ? Colors.white60 : Colors.black54),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (t['needs_follow_up'] == true)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        'Follow-up',
                        style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                      ),
                    ),
                ],
              ),
              TaskDependencyBadge(
                task: t,
                allTasks: _projectTasks,
                onOverrideCompleted: _refreshData,
              ),
              const SizedBox(height: 6),

              // Title with Audio Read Aloud
              Row(
                children: [
                  Expanded(
                    child: Text(
                      t['title'] ?? '',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                  ),
                  AudioReadAloudButton(
                    text: '${t['title'] ?? ''}. ${t['description'] ?? ''}',
                    iconSize: 16,
                  ),
                ],
              ),

              // Subtask-derived progress bar
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: completionRatio,
                        backgroundColor: isDark ? Colors.white12 : Colors.black12,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          isDone ? AppTheme.success : (isInProgress ? Colors.orange : Colors.grey),
                        ),
                        minHeight: 4,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '$completionPct%',
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                  ),
                  if (hasSubtasks) ...[
                    const SizedBox(width: 8),
                    Icon(
                      completedSub == totalSub ? Icons.check_circle : Icons.checklist,
                      size: 11,
                      color: completedSub == totalSub ? AppTheme.success : (isDark ? Colors.white54 : Colors.black45),
                    ),
                    const SizedBox(width: 3),
                    Text(
                      '$completedSub/$totalSub',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: completedSub == totalSub ? FontWeight.bold : FontWeight.normal,
                        color: completedSub == totalSub ? AppTheme.success : (isDark ? Colors.white54 : Colors.black45),
                      ),
                    ),
                  ],
                ],
              ),

              // Assignee avatar / chip
              Builder(
                builder: (context) {
                  final assignees = (t['assignees'] as List?) ?? [];
                  final primaryName = t['assignee']?['name']?.toString() ??
                      (assignees.isNotEmpty ? assignees.first['name']?.toString() : null);

                  if (primaryName != null && primaryName.isNotEmpty) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 8,
                            backgroundColor: AppTheme.primary.withValues(alpha: 0.15),
                            child: Text(
                              primaryName[0].toUpperCase(),
                              style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: AppTheme.primary),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              assignees.length > 1
                                  ? '$primaryName +${assignees.length - 1}'
                                  : primaryName,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: isDark ? Colors.white70 : Colors.black87,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    );
                  }
                  return const SizedBox.shrink();
                },
              ),

              // Move buttons for touch convenience
              if (canEdit) ...[
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (statusKey != 'todo')
                      InkWell(
                        onTap: () async {
                          await apiClient.patch('/tasks/${t['id']}', data: {'status': 'todo'});
                          _refreshData();
                        },
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                          child: Text('← To Do', style: TextStyle(fontSize: 10, color: Colors.blueGrey)),
                        ),
                      ),
                    if (statusKey != 'in_progress')
                      InkWell(
                        onTap: () async {
                          await apiClient.patch('/tasks/${t['id']}', data: {'status': 'in_progress'});
                          _refreshData();
                        },
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                          child: Text(' • Start →', style: TextStyle(fontSize: 10, color: Colors.orange, fontWeight: FontWeight.bold)),
                        ),
                      ),
                    if (statusKey != 'completed')
                      InkWell(
                        onTap: () async {
                          await apiClient.patch('/tasks/${t['id']}', data: {'status': 'completed'});
                          _refreshData();
                        },
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                          child: Text(' ✓ Done', style: TextStyle(fontSize: 10, color: AppTheme.success, fontWeight: FontWeight.bold)),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (!canEdit) return cardContent;

    return LongPressDraggable<Map<String, dynamic>>(
      data: t,
      feedback: Material(
        elevation: 8,
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 280),
          child: cardContent,
        ),
      ),
      childWhenDragging: Opacity(
        opacity: 0.3,
        child: cardContent,
      ),
      child: cardContent,
    );
  }
}

class _SliverTabBarDelegate extends SliverPersistentHeaderDelegate {
  final Widget child;
  final double height;

  _SliverTabBarDelegate({
    required this.child,
    this.height = 52,
  });

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return SizedBox(
      height: height,
      child: child,
    );
  }

  @override
  double get maxExtent => height;

  @override
  double get minExtent => height;

  @override
  bool shouldRebuild(_SliverTabBarDelegate oldDelegate) {
    return oldDelegate.child != child || oldDelegate.height != height;
  }
}

