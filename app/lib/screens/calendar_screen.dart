import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';
import '../l10n/app_localizations.dart';
import '../services/api_client.dart';
import '../services/platform_utils.dart';
import '../state/auth_provider.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import '../widgets/app_card.dart';
import '../widgets/task_attachments_widget.dart';
import '../widgets/task_dependency_badge.dart';
import '../widgets/task_detail_sheet.dart';

/// Schedule tab filtering tasks accurately by `due_date` and opening [TaskDetailSheet].
class CalendarScreen extends ConsumerStatefulWidget {
  final String projectId;

  const CalendarScreen({super.key, required this.projectId});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  List<Map<String, dynamic>> _tasks = [];
  bool _isLoading = true;
  String? _loadError;
  DateTime _focusedDay = DateTime.now();
  DateTime _selectedDay = DateTime.now();

  @override
  void initState() {
    super.initState();
    _fetchTasks();
  }

  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  Future<void> _fetchTasks({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = _tasks.isEmpty;
        _loadError = null;
      });
    }
    try {
      final res = await apiClient.get('/tasks?projectId=${widget.projectId}');
      if (!mounted) return;
      final list = (res.data as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      setState(() {
        _tasks = list;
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

  /// Returns tasks whose actual `due_date` falls on [day].
  List<Map<String, dynamic>> _getTasksForDay(DateTime day) {
    final target = _dateOnly(day);
    return _tasks.where((task) {
      final dueStr = task['due_date']?.toString();
      if (dueStr == null || dueStr.isEmpty) return false;
      final dueDt = DateTime.tryParse(dueStr)?.toLocal();
      if (dueDt == null) return false;
      return _dateOnly(dueDt) == target;
    }).toList();
  }

  /// Incomplete tasks whose `due_date` is strictly before today.
  List<Map<String, dynamic>> _getOverdueTasks() {
    final today = _dateOnly(DateTime.now());
    return _tasks.where((task) {
      if (task['status'] == 'completed') return false;
      final dueStr = task['due_date']?.toString();
      if (dueStr == null || dueStr.isEmpty) return false;
      final dueDt = DateTime.tryParse(dueStr)?.toLocal();
      if (dueDt == null) return false;
      return _dateOnly(dueDt).isBefore(today);
    }).toList();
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
      unawaited(_fetchTasks(silent: true));
    } catch (e) {
      if (mounted) {
        setState(() => _tasks = prevTasks);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(extractErrorMessage(e))),
        );
      }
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
      onUpdated: _fetchTasks,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final canEdit = ref.watch(authProvider).currentUser?.role.canEdit ?? false;
    final isWide = MediaQuery.sizeOf(context).width >= 760;

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_loadError != null && _tasks.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l.connectionError, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(_loadError!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: _fetchTasks, child: Text(l.retry)),
            ],
          ),
        ),
      );
    }

    if (isWide) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 390,
                  child: AppCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                l.scheduleTitle,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            IconButton(
                              tooltip: l.refresh,
                              icon: const Icon(Icons.refresh_rounded),
                              onPressed: _fetchTasks,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        _buildCalendar(cs),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: AppCard(
                    padding: EdgeInsets.zero,
                    child: SmoothTabSwitcher(
                      child: KeyedSubtree(
                        key: ValueKey(_dateOnly(_selectedDay)),
                        child: _buildDaySchedule(canEdit),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _fetchTasks,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: AppTheme.cardDecoration(context),
            child: _buildCalendar(cs),
          ),
          const SizedBox(height: 16),
          _buildDaySchedule(canEdit, shrinkWrap: true),
        ],
      ),
    );
  }

  Widget _buildCalendar(ColorScheme cs) {
    return TableCalendar<Map<String, dynamic>>(
      firstDay: DateTime.utc(2020, 1, 1),
      lastDay: DateTime.utc(2032, 12, 31),
      focusedDay: _focusedDay,
      selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
      eventLoader: _getTasksForDay,
      calendarFormat: CalendarFormat.month,
      availableCalendarFormats: const {CalendarFormat.month: 'Month'},
      onDaySelected: (selected, focused) {
        setState(() {
          _selectedDay = selected;
          _focusedDay = focused;
        });
      },
      headerStyle: const HeaderStyle(
        formatButtonVisible: false,
        titleCentered: true,
      ),
      calendarStyle: CalendarStyle(
        todayDecoration: BoxDecoration(
          color: cs.primary.withValues(alpha: 0.2),
          shape: BoxShape.circle,
        ),
        todayTextStyle: TextStyle(
          color: cs.primary,
          fontWeight: FontWeight.w700,
        ),
        selectedDecoration: BoxDecoration(
          color: cs.primary,
          shape: BoxShape.circle,
        ),
        markerDecoration: BoxDecoration(
          color: cs.secondary,
          shape: BoxShape.circle,
        ),
      ),
    );
  }

  Widget _buildDaySchedule(bool canEdit, {bool shrinkWrap = false}) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final dateStr = DateFormat('dd MMM yyyy').format(_selectedDay);
    final dayTasks = _getTasksForDay(_selectedDay);
    final isToday = isSameDay(_selectedDay, DateTime.now());
    final overdue = isToday ? _getOverdueTasks() : <Map<String, dynamic>>[];

    final content = ListView(
      shrinkWrap: shrinkWrap,
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      padding: EdgeInsets.all(shrinkWrap ? 0 : 16),
      children: [
        if (overdue.isNotEmpty) ...[
          Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                size: 18,
                color: AppTheme.statusDanger(context),
              ),
              const SizedBox(width: 6),
              Text(
                '${l.overdueTasksHeader} (${overdue.length})',
                style: AppTheme.tabular(
                  Theme.of(context).textTheme.titleSmall!.copyWith(
                    color: AppTheme.statusDanger(context),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...overdue.map(
            (t) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _buildTaskTile(t, canEdit, isOverdue: true),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Text(
          l.tasksForSelectedDay(dateStr),
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        if (dayTasks.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
            child: Column(
              children: [
                Icon(
                  Icons.event_available_rounded,
                  size: 36,
                  color: cs.onSurfaceVariant,
                ),
                const SizedBox(height: 8),
                Text(
                  l.noTasksScheduledDay,
                  style: TextStyle(color: cs.onSurfaceVariant),
                ),
              ],
            ),
          )
        else
          ...dayTasks.map(
            (t) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _buildTaskTile(t, canEdit),
            ),
          ),
      ],
    );

    return content;
  }

  Widget _buildTaskTile(
    Map<String, dynamic> task,
    bool canEdit, {
    bool isOverdue = false,
  }) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final status = (task['status'] ?? 'todo').toString();
    final isDone = status == 'completed';
    final title = (task['title'] ?? l.untitled).toString();
    final location = TaskViewHelpers.locationLabel(context, task);

    return Material(
      color: cs.surface,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: () => _openTaskDetail(task),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.fromLTRB(6, 10, 12, 10),
          decoration: AppTheme.cardDecoration(
            context,
            radius: 10,
            borderColor: isOverdue ? AppTheme.statusDanger(context) : null,
          ),
          child: Row(
            children: [
              IconButton(
                constraints:
                    const BoxConstraints(minWidth: 48, minHeight: 48),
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
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        decoration: isDone ? TextDecoration.lineThrough : null,
                        color: isDone ? cs.onSurfaceVariant : cs.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$location · ${TaskViewHelpers.statusLabel(context, status)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
