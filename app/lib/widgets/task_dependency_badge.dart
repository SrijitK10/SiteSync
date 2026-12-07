import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';

/// Informative indicator when a task has an incomplete prerequisite task.
class TaskDependencyBadge extends StatelessWidget {
  final Map<String, dynamic> task;
  final List<dynamic> allTasks;
  final VoidCallback? onOverrideCompleted;

  const TaskDependencyBadge({
    super.key,
    required this.task,
    required this.allTasks,
    this.onOverrideCompleted,
  });

  /// Returns the title of an incomplete prerequisite task, or `null` if ready.
  static String? pendingPrerequisiteTitle(
    Map<String, dynamic> task,
    List<dynamic> allTasks,
  ) {
    final prereqId = task['prerequisite_task_id']?.toString();
    if (prereqId == null || prereqId.isEmpty) return null;

    final prereqTask = allTasks.cast<dynamic>().firstWhere(
          (t) => t is Map && (t['id'] ?? t['_id'])?.toString() == prereqId,
          orElse: () => null,
        );

    final isPrereqDone =
        prereqTask is Map && prereqTask['status'] == 'completed';
    if (isPrereqDone) return null;

    if (prereqTask is Map) {
      final title = prereqTask['title']?.toString().trim();
      if (title != null && title.isNotEmpty) return title;
    }
    return null;
  }

  /// Asks the user for confirmation when moving a task with an incomplete
  /// prerequisite out of 'todo'. Returns `true` if allowed to proceed.
  static Future<bool> confirmIfDependencyPending(
    BuildContext context, {
    required Map<String, dynamic> task,
    required List<dynamic> allTasks,
  }) async {
    final prereqTitle = pendingPrerequisiteTitle(task, allTasks);
    if (prereqTitle == null) return true;

    final l = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.dependencyNoticeTitle),
        content: Text(l.dependencyNoticeBody(prereqTitle)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.startAnywayBtn),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final prereqTitle = pendingPrerequisiteTitle(task, allTasks);
    if (prereqTitle == null) return const SizedBox.shrink();

    final warnColor = AppTheme.statusWarning(context);

    return InkWell(
      onTap: () => _showInfoDialog(context, prereqTitle),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: warnColor.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: warnColor.withValues(alpha: 0.4)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.schedule_rounded, size: 14, color: warnColor),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                l.waitingOnTask(prereqTitle),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: warnColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showInfoDialog(BuildContext context, String prereqTitle) {
    final l = AppLocalizations.of(context)!;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.dependencyNoticeTitle),
        content: Text(l.dependencyNoticeBody(prereqTitle)),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l.understoodBtn),
          ),
        ],
      ),
    );
  }
}
