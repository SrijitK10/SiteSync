import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../services/api_client.dart';
import '../services/platform_utils.dart';
import '../state/auth_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/task_material_workflow.dart';
import 'flat_tasks_screen.dart';

class MyTasksScreen extends ConsumerStatefulWidget {
  const MyTasksScreen({super.key});

  @override
  ConsumerState<MyTasksScreen> createState() => _MyTasksScreenState();
}

class _MyTasksScreenState extends ConsumerState<MyTasksScreen>
    with SingleTickerProviderStateMixin {
  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _allTasks = [];
  List<Map<String, dynamic>> _projects = [];

  String _searchQuery = '';
  String _selectedProjectId = 'all';
  String _selectedStatusFilter = 'all'; // all, todo, in_progress, completed

  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        setState(() {
          switch (_tabController.index) {
            case 0:
              _selectedStatusFilter = 'all';
              break;
            case 1:
              _selectedStatusFilter = 'todo';
              break;
            case 2:
              _selectedStatusFilter = 'in_progress';
              break;
            case 3:
              _selectedStatusFilter = 'completed';
              break;
          }
        });
      }
    });
    _fetchData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _fetchData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final results = await Future.wait([
        apiClient.get('/tasks/my-assigned'),
        apiClient.get('/projects'),
      ]);

      final tasksRes = results[0];
      final projectsRes = results[1];

      final rawTasks = tasksRes.data is List ? tasksRes.data as List : [];
      final rawProjects = projectsRes.data is List ? projectsRes.data as List : [];

      setState(() {
        _allTasks = rawTasks
            .map((t) => Map<String, dynamic>.from(t as Map))
            .toList();
        _projects = rawProjects
            .map((p) => Map<String, dynamic>.from(p as Map))
            .toList();
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Error loading assigned tasks: $e');
      setState(() {
        _errorMessage = 'Failed to load your assigned tasks. Tap to retry.';
        _isLoading = false;
      });
    }
  }

  Future<void> _updateTaskStatus(String taskId, String newStatus) async {
    // Optimistic UI update
    final index = _allTasks.findIndexById(taskId);
    String? oldStatus;
    if (index != -1) {
      oldStatus = _allTasks[index]['status']?.toString();
      setState(() {
        _allTasks[index]['status'] = newStatus;
      });
    }

    try {
      await apiClient.patch('/tasks/$taskId', data: {'status': newStatus});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            newStatus == 'completed'
                ? 'Task marked as completed! 🎉'
                : 'Task status updated to ${newStatus.replaceAll('_', ' ').toUpperCase()}',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      debugPrint('Error updating task status: $e');
      if (index != -1 && oldStatus != null) {
        setState(() {
          _allTasks[index]['status'] = oldStatus;
        });
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update task status: $e')),
        );
      }
    }
  }

  Future<void> _toggleSubtask(
      String taskId, String subtaskId, String currentStatus) async {
    final nextStatus = currentStatus == 'completed' ? 'todo' : 'completed';

    // Optimistically update
    final tIdx = _allTasks.findIndexById(taskId);
    if (tIdx != -1) {
      final task = _allTasks[tIdx];
      final subtasks = (task['subtasks'] as List?) ?? [];
      final sIdx = subtasks.indexWhere((s) => s['id']?.toString() == subtaskId);
      if (sIdx != -1) {
        setState(() {
          subtasks[sIdx]['status'] = nextStatus;
        });
      }
    }

    try {
      await apiClient.patch(
        '/tasks/$taskId/subtasks/$subtaskId',
        data: {'status': nextStatus},
      );
    } catch (e) {
      debugPrint('Error toggling subtask: $e');
      // Revert on error
      if (tIdx != -1) {
        final task = _allTasks[tIdx];
        final subtasks = (task['subtasks'] as List?) ?? [];
        final sIdx =
            subtasks.indexWhere((s) => s['id']?.toString() == subtaskId);
        if (sIdx != -1) {
          setState(() {
            subtasks[sIdx]['status'] = currentStatus;
          });
        }
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update subtask: $e')),
        );
      }
    }
  }

  List<Map<String, dynamic>> _getFilteredTasks() {
    return _allTasks.where((task) {
      // 1. Status Filter
      final status = (task['status'] ?? 'todo').toString();
      if (_selectedStatusFilter != 'all' && status != _selectedStatusFilter) {
        return false;
      }

      // 2. Project Filter
      if (_selectedProjectId != 'all') {
        final pid = task['project_id']?.toString() ??
            task['project']?['id']?.toString();
        if (pid != _selectedProjectId) {
          return false;
        }
      }

      // 3. Search Query
      if (_searchQuery.trim().isNotEmpty) {
        final query = _searchQuery.toLowerCase();
        final title = (task['title'] ?? '').toString().toLowerCase();
        final desc = (task['description'] ?? '').toString().toLowerCase();
        final flatNum =
            (task['flat']?['flat_number'] ?? task['area_name'] ?? '')
                .toString()
                .toLowerCase();
        final mName =
            (task['milestone_name'] ?? '').toString().toLowerCase();
        final pName =
            (task['project']?['name'] ?? '').toString().toLowerCase();

        if (!title.contains(query) &&
            !desc.contains(query) &&
            !flatNum.contains(query) &&
            !mName.contains(query) &&
            !pName.contains(query)) {
          return false;
        }
      }

      return true;
    }).toList();
  }

  void _navigateToFlatTasks(Map<String, dynamic> task) {
    final projectId = task['project_id']?.toString() ??
        task['project']?['id']?.toString() ??
        '';
    final flatId =
        task['flat_id']?.toString() ?? task['flat']?['id']?.toString() ?? '';
    final flatNumber = task['flat']?['flat_number']?.toString() ??
        task['area_name']?.toString() ??
        '';

    if (projectId.isNotEmpty && flatId.isNotEmpty) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => FlatTasksScreen(
            projectId: projectId,
            flatId: flatId,
            flatNumber: flatNumber,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    AppTheme.syncWithContext(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentUser = ref.watch(authProvider).currentUser;

    final filtered = _getFilteredTasks();

    final totalCount = _allTasks.length;
    final todoCount =
        _allTasks.where((t) => (t['status'] ?? 'todo') == 'todo').length;
    final inProgressCount =
        _allTasks.where((t) => t['status'] == 'in_progress').length;
    final completedCount =
        _allTasks.where((t) => t['status'] == 'completed').length;

    Widget bodyContent;
    if (_isLoading) {
      bodyContent = const Center(child: CircularProgressIndicator());
    } else if (_errorMessage != null) {
      bodyContent = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _fetchData,
                icon: const Icon(Icons.refresh),
                label: const Text('Try Again'),
              ),
            ],
          ),
        ),
      );
    } else {
      bodyContent = RefreshIndicator(
        onRefresh: _fetchData,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // ── Header Profile Banner & Stats ──
            SliverToBoxAdapter(
              child: _buildHeaderBanner(
                context,
                currentUser: currentUser,
                total: totalCount,
                todo: todoCount,
                inProgress: inProgressCount,
                completed: completedCount,
                isDark: isDark,
              ),
            ),

            // ── Filters & Search Controls ──
            SliverToBoxAdapter(
              child: _buildControls(isDark),
            ),

            // ── Status Tabs ──
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TabBar(
                  controller: _tabController,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  indicatorColor: AppTheme.primary,
                  indicatorWeight: 3,
                  labelColor: AppTheme.primary,
                  unselectedLabelColor:
                      isDark ? Colors.white60 : Colors.black54,
                  labelStyle: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 13),
                  tabs: [
                    Tab(text: 'All ($totalCount)'),
                    Tab(text: 'To Do ($todoCount)'),
                    Tab(text: 'Active ($inProgressCount)'),
                    Tab(text: 'Done ($completedCount)'),
                  ],
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 12)),

            // ── Task List ──
            if (filtered.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _buildEmptyState(isDark),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final task = filtered[index];
                      return _buildAssignedTaskCard(task, isDark);
                    },
                    childCount: filtered.length,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.assignment_ind_rounded, size: 22),
            SizedBox(width: 8),
            Text('My Assigned Tasks',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh tasks',
            onPressed: _fetchData,
          ),
        ],
      ),
      body: isWindowsDesktop
          ? Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1000),
                child: bodyContent,
              ),
            )
          : bodyContent,
    );
  }

  // ── Header Profile Banner ──

  Widget _buildHeaderBanner(
    BuildContext context, {
    required dynamic currentUser,
    required int total,
    required int todo,
    required int inProgress,
    required int completed,
    required bool isDark,
  }) {
    final userName = currentUser?.name ?? 'Site Staff';
    final userRoleStr = (currentUser?.role?.value ?? 'viewer')
        .toString()
        .replaceAll('_', ' ')
        .toUpperCase();

    final completionRate = total > 0 ? (completed / total) : 0.0;

    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [const Color(0xFF1E293B), const Color(0xFF0F172A)]
              : [const Color(0xFF1E3A8A), const Color(0xFF2563EB)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: Colors.white24,
                child: Text(
                  userName.isNotEmpty ? userName[0].toUpperCase() : 'U',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 20,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      userName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        userRoleStr,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Progress gauge
              Column(
                children: [
                  Text(
                    '${(completionRate * 100).toInt()}%',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                    ),
                  ),
                  const Text(
                    'Completed',
                    style: TextStyle(color: Colors.white70, fontSize: 11),
                  ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Mini Metric Badges
          Row(
            children: [
              Expanded(
                child: _buildMetricTile(
                  title: 'Assigned',
                  count: total,
                  color: Colors.white,
                  icon: Icons.list_alt_rounded,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildMetricTile(
                  title: 'To Do',
                  count: todo,
                  color: Colors.amberAccent,
                  icon: Icons.schedule_rounded,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildMetricTile(
                  title: 'Active',
                  count: inProgress,
                  color: Colors.lightBlueAccent,
                  icon: Icons.pending_actions_rounded,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildMetricTile(
                  title: 'Done',
                  count: completed,
                  color: Colors.greenAccent,
                  icon: Icons.check_circle_outline_rounded,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetricTile({
    required String title,
    required int count,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(height: 4),
          Text(
            '$count',
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          Text(
            title,
            style: const TextStyle(color: Colors.white70, fontSize: 10),
          ),
        ],
      ),
    );
  }

  // ── Filters & Search Controls ──

  Widget _buildControls(bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        children: [
          // Search box
          TextField(
            onChanged: (val) => setState(() => _searchQuery = val),
            decoration: InputDecoration(
              hintText: 'Search assigned tasks, flats, or milestones...',
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () => setState(() => _searchQuery = ''),
                    )
                  : null,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              filled: true,
              fillColor:
                  isDark ? const Color(0xFF1E293B) : Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: isDark ? Colors.white12 : Colors.black12,
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: isDark ? Colors.white12 : Colors.black12,
                ),
              ),
            ),
          ),

          const SizedBox(height: 10),

          // Project filter dropdown
          Row(
            children: [
              const Icon(Icons.business_rounded, size: 18, color: Colors.grey),
              const SizedBox(width: 8),
              const Text('Project:',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E293B) : Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isDark ? Colors.white12 : Colors.black12,
                    ),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _selectedProjectId,
                      isExpanded: true,
                      icon: const Icon(Icons.keyboard_arrow_down, size: 18),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                      dropdownColor:
                          isDark ? const Color(0xFF1E293B) : Colors.white,
                      items: [
                        const DropdownMenuItem(
                          value: 'all',
                          child: Text('All Projects'),
                        ),
                        ..._projects.map((p) {
                          final id = (p['id'] ?? p['_id'] ?? '').toString();
                          final name = (p['name'] ?? 'Project').toString();
                          return DropdownMenuItem(value: id, child: Text(name));
                        }),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => _selectedProjectId = val);
                        }
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Assigned Task Card ──

  Widget _buildAssignedTaskCard(Map<String, dynamic> task, bool isDark) {
    final taskId = (task['id'] ?? task['_id'] ?? '').toString();
    final title = (task['title'] ?? 'Untitled Task').toString();
    final description = (task['description'] ?? '').toString();
    final status = (task['status'] ?? 'todo').toString();
    final priority = (task['priority'] ?? 'medium').toString();
    final milestoneName = (task['milestone_name'] ?? 'General Phase').toString();
    final projectName = (task['project']?['name'] ?? '').toString();
    final flatNumber = (task['flat']?['flat_number'] ?? task['area_name'] ?? '').toString();

    // Assignees
    final assignees = (task['assignees'] as List?) ?? [];
    final otherAssignees = assignees
        .map((a) => (a['name'] ?? '').toString())
        .where((n) => n.isNotEmpty)
        .toList();

    // Due Date
    DateTime? dueDate;
    if (task['due_date'] != null) {
      try {
        dueDate = DateTime.parse(task['due_date'].toString());
      } catch (_) {}
    }
    final isOverdue = dueDate != null &&
        dueDate.isBefore(DateTime.now()) &&
        status != 'completed';

    // Subtasks
    final subtasks = (task['subtasks'] as List?) ?? [];
    final completedSubtasksCount =
        subtasks.where((s) => s['status'] == 'completed').length;
    final totalSubtasks = subtasks.length;
    final subtaskProgress =
        totalSubtasks > 0 ? (completedSubtasksCount / totalSubtasks) : 0.0;

    // Priority color
    Color priorityColor;
    switch (priority.toLowerCase()) {
      case 'high':
        priorityColor = Colors.redAccent;
        break;
      case 'low':
        priorityColor = Colors.teal;
        break;
      default:
        priorityColor = Colors.orangeAccent;
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isOverdue
              ? Colors.redAccent.withValues(alpha: 0.5)
              : (isDark ? Colors.white12 : Colors.black12),
          width: isOverdue ? 1.5 : 1,
        ),
      ),
      color: isDark ? const Color(0xFF1E293B) : Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top badges: Project & Unit / Area
            Row(
              children: [
                if (projectName.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.apartment_rounded,
                            size: 13, color: AppTheme.primary),
                        const SizedBox(width: 4),
                        Text(
                          projectName,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                if (flatNumber.isNotEmpty) ...[
                  InkWell(
                    onTap: () => _navigateToFlatTasks(task),
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.meeting_room_outlined, size: 13),
                          const SizedBox(width: 4),
                          Text(
                            flatNumber,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                const Spacer(),
                // Priority Tag
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: priorityColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.flag_rounded,
                          size: 11, color: priorityColor),
                      const SizedBox(width: 3),
                      Text(
                        priority.toUpperCase(),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: priorityColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 10),

            // Task Title & Due Date
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      decoration: status == 'completed'
                          ? TextDecoration.lineThrough
                          : null,
                      color: status == 'completed'
                          ? (isDark ? Colors.white38 : Colors.black38)
                          : (isDark ? Colors.white : Colors.black87),
                    ),
                  ),
                ),
                if (dueDate != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: isOverdue
                          ? Colors.red.withValues(alpha: 0.15)
                          : (isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05)),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isOverdue
                              ? Icons.warning_amber_rounded
                              : Icons.calendar_today_rounded,
                          size: 12,
                          color: isOverdue ? Colors.redAccent : Colors.grey,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          DateFormat('MMM d').format(dueDate),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: isOverdue ? Colors.redAccent : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),

            if (description.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),
            ],

            const SizedBox(height: 10),

            // Milestone Phase Badge & Co-assignees
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.purple.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.timeline_rounded,
                          size: 12, color: Colors.purple),
                      const SizedBox(width: 4),
                      Text(
                        milestoneName,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Colors.purple,
                        ),
                      ),
                    ],
                  ),
                ),
                if (otherAssignees.length > 1) ...[
                  const SizedBox(width: 8),
                  Icon(Icons.people_alt_rounded,
                      size: 13,
                      color: isDark ? Colors.white38 : Colors.black38),
                  const SizedBox(width: 3),
                  Text(
                    '${otherAssignees.length} assignees',
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark ? Colors.white54 : Colors.black54,
                    ),
                  ),
                ],
              ],
            ),

            // ── Subtasks Checklist Section ──
            if (subtasks.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF0F172A).withValues(alpha: 0.6)
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Subtasks ($completedSubtasksCount/$totalSubtasks)',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '${(subtaskProgress * 100).toInt()}%',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: subtaskProgress >= 1.0
                                ? AppTheme.success
                                : AppTheme.accent,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: subtaskProgress,
                        minHeight: 4,
                        backgroundColor:
                            isDark ? Colors.white12 : Colors.black12,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          subtaskProgress >= 1.0
                              ? AppTheme.success
                              : AppTheme.accent,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...subtasks.map((st) {
                      final stId = (st['id'] ?? '').toString();
                      final stTitle = (st['title'] ?? '').toString();
                      final stStatus = (st['status'] ?? 'todo').toString();
                      final isStDone = stStatus == 'completed';

                      return InkWell(
                        onTap: () => _toggleSubtask(taskId, stId, stStatus),
                        borderRadius: BorderRadius.circular(6),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            children: [
                              Icon(
                                isStDone
                                    ? Icons.check_box_rounded
                                    : Icons.check_box_outline_blank_rounded,
                                size: 18,
                                color: isStDone
                                    ? AppTheme.success
                                    : (isDark
                                        ? Colors.white38
                                        : Colors.black38),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  stTitle,
                                  style: TextStyle(
                                    fontSize: 12,
                                    decoration: isStDone
                                        ? TextDecoration.lineThrough
                                        : null,
                                    color: isStDone
                                        ? (isDark
                                            ? Colors.white38
                                            : Colors.black38)
                                        : null,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ],

            // ── Material Requests & Delivery for Task ──
            TaskMaterialsSection(
              taskId: taskId,
              taskTitle: title,
              projectId: task['project_id']?.toString() ?? task['project']?['id']?.toString() ?? '',
              flatId: task['flat_id']?.toString() ?? task['flat']?['id']?.toString(),
              areaName: flatNumber.isNotEmpty ? flatNumber : null,
              isAssigneeOrManager: true,
            ),

            const SizedBox(height: 14),

            // ── Quick Status Switcher Action Bar ──
            Row(
              children: [
                const Text(
                  'Status:',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(
                        value: 'todo',
                        label: Text('To Do', style: TextStyle(fontSize: 11)),
                      ),
                      ButtonSegment(
                        value: 'in_progress',
                        label: Text('Active', style: TextStyle(fontSize: 11)),
                      ),
                      ButtonSegment(
                        value: 'completed',
                        label: Text('Done', style: TextStyle(fontSize: 11)),
                      ),
                    ],
                    selected: {status},
                    onSelectionChanged: (newSet) {
                      final next = newSet.first;
                      if (next != status) {
                        _updateTaskStatus(taskId, next);
                      }
                    },
                    style: SegmentedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ── Empty State ──

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Icon(
                Icons.task_alt_rounded,
                size: 56,
                color: AppTheme.primary,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              _searchQuery.isNotEmpty
                  ? 'No matching assigned tasks found'
                  : (_selectedStatusFilter != 'all'
                      ? 'No ${_selectedStatusFilter.replaceAll('_', ' ')} tasks assigned'
                      : 'You have no assigned tasks right now!'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              _searchQuery.isNotEmpty
                  ? 'Try adjusting your search terms or filters.'
                  : 'Tasks assigned to you by administrators or managers will show up here.',
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.white60 : Colors.black54,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

extension _ListMapExtensions on List<Map<String, dynamic>> {
  int findIndexById(String id) {
    return indexWhere((m) => (m['id'] ?? m['_id'])?.toString() == id);
  }
}
