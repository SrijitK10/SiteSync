import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Clean, automatic task completion bar derived from subtask completion.
/// Replaces the manual slider with a true progress tracker.
class TaskProgressSlider extends StatelessWidget {
  final Map<String, dynamic> task;
  final bool canEdit;
  final VoidCallback? onProgressChanged;

  const TaskProgressSlider({
    super.key,
    required this.task,
    required this.canEdit,
    this.onProgressChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final subtasks = (task['subtasks'] as List?) ?? [];
    final totalSubtasks = subtasks.length;
    final completedSubtasks =
        subtasks.where((s) => s['status'] == 'completed').length;

    final double completionRatio;
    final int completionPct;
    final String status = (task['status'] ?? 'todo').toString().toLowerCase();

    if (totalSubtasks > 0) {
      completionRatio = (completedSubtasks / totalSubtasks).clamp(0.0, 1.0);
      completionPct = (completionRatio * 100).round();
    } else {
      if (status == 'completed') {
        completionRatio = 1.0;
        completionPct = 100;
      } else if (status == 'in_progress') {
        completionRatio = 0.5;
        completionPct = 50;
      } else {
        completionRatio = 0.0;
        completionPct = 0;
      }
    }

    final Color barColor = completionPct >= 100
        ? AppTheme.success
        : (completionPct > 0 ? AppTheme.primary : Colors.grey);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F1A2A) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark ? Colors.white12 : Colors.black12,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    completionPct >= 100
                        ? Icons.check_circle_rounded
                        : Icons.pie_chart_outline_rounded,
                    size: 16,
                    color: barColor,
                  ),
                  const SizedBox(width: 6),
                  const Text(
                    'Task Completion',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: barColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '$completionPct%',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: barColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: completionRatio,
              minHeight: 8,
              backgroundColor: isDark ? Colors.white12 : Colors.black12,
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                totalSubtasks > 0
                    ? '$completedSubtasks of $totalSubtasks subtasks completed'
                    : (status == 'completed'
                        ? 'Completed (No subtasks)'
                        : (status == 'in_progress'
                            ? 'In progress (No subtasks)'
                            : 'To do (No subtasks)')),
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),
              if (completionPct >= 100)
                const Row(
                  children: [
                    Icon(Icons.check, size: 13, color: AppTheme.success),
                    SizedBox(width: 2),
                    Text(
                      'Ready to close',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.success,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}
