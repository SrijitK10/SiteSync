import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';
import '../services/platform_utils.dart';
import '../theme/app_theme.dart';
import '../services/api_client.dart';
import '../widgets/desktop_section_shell.dart';

class CalendarScreen extends StatefulWidget {
  final String projectId;
  const CalendarScreen({super.key, required this.projectId});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay;

  List<dynamic> _rawTasks = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _selectedDay = _focusedDay;
    _fetchTasks();
  }

  Future<void> _fetchTasks() async {
    try {
      final res = await apiClient.get('/tasks?projectId=${widget.projectId}');
      if (mounted) {
        setState(() {
          _rawTasks = res.data;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Failed to load tasks: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // Infinite Visual Rollover Engine natively projecting pending Tasks endlessly
  List<dynamic> _getTasksForDay(DateTime day) {
    if (_rawTasks.isEmpty) return [];

    // Normalize into explicit YYYY-MM-DD bounds dropping clock drift interference
    final dayStr = day.toIso8601String().split('T')[0];

    List<dynamic> tasks = [];
    for (var t in _rawTasks) {
      final rawCreated = t['created_at'] as String?;
      final rawCompleted = t['completed_at'] as String?;

      if (rawCreated == null) continue;

      // Strip time artifacts natively enforcing YYYY-MM-DD
      final createdStr = rawCreated.split('T')[0];
      final completedStr = rawCompleted?.split('T')[0];

      // If the Calendar Day is functionally ON or AFTER the task creation boundary
      if (dayStr.compareTo(createdStr) >= 0) {
        // If it got natively checked off eventually
        if (completedStr != null) {
          // If the Calendar day physically lands BEFORE or ON the explicit completed date!
          if (dayStr.compareTo(completedStr) <= 0) {
            tasks.add(t);
          }
        } else {
          // It was completely ignored and sits 'todo' or 'in_progress'. Rollover infinitely immediately up to present natively!
          tasks.add(t);
        }
      }
    }
    return tasks;
  }

  @override
  Widget build(BuildContext context) {
    final selectedTasks = _selectedDay != null
        ? _getTasksForDay(_selectedDay!)
        : [];
    final isWindows = isWindowsDesktop;
    final selectedLabel = _selectedDay == null
        ? 'No date selected'
        : DateFormat('dd MMM yyyy').format(_selectedDay!);

    final isDark = Theme.of(context).brightness == Brightness.dark;

    Widget buildTaskCard(dynamic t) {
      final bool isDone = t['status'] == 'completed';
      final bool completedToday =
          isDone &&
          t['completed_at'] ==
              _selectedDay!.toIso8601String().split('T')[0];

      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : AppTheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.06),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: isDone
                  ? AppTheme.success.withAlpha(40)
                  : AppTheme.accent.withAlpha(40),
              child: Icon(
                isDone ? Icons.check : Icons.assignment_outlined,
                color: isDone ? AppTheme.success : AppTheme.accent,
                size: 20,
              ),
            ),
            title: Text(
              () {
                final title = t['title'] ?? 'Untitled';
                final flatNumber = t['flat']?['flat_number']?.toString();
                return flatNumber != null && flatNumber.isNotEmpty
                    ? '$flatNumber: $title'
                    : title;
              }(),
              style: AppTheme.body.copyWith(
                fontWeight: FontWeight.w600,
                decoration: isDone ? TextDecoration.lineThrough : null,
              ),
            ),
            subtitle: Text(
              completedToday
                  ? 'Completed today'
                  : (isDone
                      ? 'Completed earlier'
                      : 'Active for this date'),
              style: AppTheme.label,
            ),
          ),
        ),
      );
    }

    Widget buildTaskList() {
      return selectedTasks.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  isWindows
                      ? 'No assignments active for $selectedLabel.'
                      : 'No tasks active for this date.',
                  style: AppTheme.body.copyWith(
                    color: AppTheme.textSecondary,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(0, 4, 0, 8),
              itemCount: selectedTasks.length,
              itemBuilder: (context, index) => buildTaskCard(selectedTasks[index]),
            );
    }

    if (isWindows) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: DesktopSectionShell(
          title: 'Project calendar',
          child: LayoutBuilder(
            builder: (context, constraints) {
              return DesktopSurfaceCard(
                padding: const EdgeInsets.all(32),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 7,
                      child: TableCalendar(
                        firstDay: DateTime.utc(2020, 1, 1),
                        lastDay: DateTime.utc(2030, 12, 31),
                        focusedDay: _focusedDay,
                        selectedDayPredicate: (day) =>
                            isSameDay(_selectedDay, day),
                        onDaySelected: (selectedDay, focusedDay) {
                          setState(() {
                            _selectedDay = selectedDay;
                            _focusedDay = focusedDay;
                          });
                        },
                        eventLoader: _getTasksForDay,
                        calendarStyle: CalendarStyle(
                          selectedDecoration: BoxDecoration(
                            color: AppTheme.primary,
                            shape: BoxShape.circle,
                          ),
                          todayDecoration: BoxDecoration(
                            color: AppTheme.accent,
                            shape: BoxShape.circle,
                          ),
                          markerDecoration: BoxDecoration(
                            color: AppTheme.textSecondary,
                            shape: BoxShape.circle,
                          ),
                        ),
                        headerStyle: const HeaderStyle(
                          formatButtonVisible: false,
                          titleCentered: true,
                        ),
                      ),
                    ),
                    Container(
                      width: 1,
                      margin: const EdgeInsets.symmetric(horizontal: 32),
                      color: Theme.of(context).dividerColor,
                    ),
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Assignments for $selectedLabel',
                            style: AppTheme.heading.copyWith(fontSize: 20),
                          ),
                          const SizedBox(height: 18),
                          Expanded(child: buildTaskList()),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
    }

    final selectedDateStr = _selectedDay == null
        ? ''
        : '${_selectedDay!.year}-${_selectedDay!.month.toString().padLeft(2, '0')}-${_selectedDay!.day.toString().padLeft(2, '0')}';

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E293B) : AppTheme.surface,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: TableCalendar(
                        firstDay: DateTime.utc(2020, 1, 1),
                        lastDay: DateTime.utc(2030, 12, 31),
                        focusedDay: _focusedDay,
                        selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
                        onDaySelected: (selectedDay, focusedDay) {
                          setState(() {
                            _selectedDay = selectedDay;
                            _focusedDay = focusedDay;
                          });
                        },
                        eventLoader: _getTasksForDay,
                        calendarStyle: CalendarStyle(
                          selectedDecoration: BoxDecoration(
                            color: AppTheme.primary,
                            shape: BoxShape.circle,
                          ),
                          todayDecoration: BoxDecoration(
                            color: AppTheme.accent,
                            shape: BoxShape.circle,
                          ),
                          markerDecoration: BoxDecoration(
                            color: AppTheme.textSecondary,
                            shape: BoxShape.circle,
                          ),
                        ),
                        headerStyle: const HeaderStyle(
                          formatButtonVisible: false,
                          titleCentered: true,
                        ),
                      ),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Assignments for $selectedDateStr',
                          style: AppTheme.heading.copyWith(fontSize: 16),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: isDark ? Colors.white12 : Colors.black.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${selectedTasks.length} tasks',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white70 : Colors.black87,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (selectedTasks.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
                      child: Center(
                        child: Text(
                          'No tasks active for this date.',
                          style: AppTheme.body.copyWith(color: AppTheme.textSecondary),
                        ),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) => buildTaskCard(selectedTasks[index]),
                        childCount: selectedTasks.length,
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
