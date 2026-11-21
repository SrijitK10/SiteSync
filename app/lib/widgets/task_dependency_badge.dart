import 'package:flutter/material.dart';
import '../services/api_client.dart';
import '../theme/app_theme.dart';

class TaskDependencyBadge extends StatelessWidget {
  final Map<String, dynamic> task;
  final List<dynamic> allTasks;
  final VoidCallback onOverrideCompleted;

  const TaskDependencyBadge({
    super.key,
    required this.task,
    required this.allTasks,
    required this.onOverrideCompleted,
  });

  @override
  Widget build(BuildContext context) {
    final prereqId = task['prerequisite_task_id']?.toString();
    if (prereqId == null || prereqId.isEmpty) {
      return const SizedBox.shrink();
    }

    final prereqTask = allTasks.cast<dynamic>().firstWhere(
          (t) => (t['id'] ?? t['_id'])?.toString() == prereqId,
          orElse: () => null,
        );

    final isPrereqCompleted = prereqTask != null && prereqTask['status'] == 'completed';
    if (isPrereqCompleted) {
      return const SizedBox.shrink();
    }

    final prereqTitle = prereqTask != null ? (prereqTask['title'] ?? 'Predecessor Task') : 'Predecessor Task';

    return InkWell(
      onTap: () => _showOverrideDialog(context, prereqTitle),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.amber.shade100,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.amber.shade700, width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_outline_rounded, size: 13, color: Colors.amber.shade900),
            const SizedBox(width: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Text(
                'Blocked by: $prereqTitle',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: Colors.amber.shade900,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showOverrideDialog(BuildContext context, String prereqTitle) {
    final reasonController = TextEditingController();
    bool isSubmitting = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: AppTheme.surface,
          title: Row(
            children: [
              Icon(Icons.lock_person_rounded, color: Colors.amber.shade800, size: 22),
              const SizedBox(width: 8),
              const Text('Task Dependency Lock', style: TextStyle(fontSize: 16)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'This task is locked because prerequisite task "$prereqTitle" has not been completed yet.',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              const Text(
                'Provide supervisor override reason to proceed with this task concurrently:',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: reasonController,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: 'e.g. Safety clearance granted, parallel dry work approved...',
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
              style: FilledButton.styleFrom(backgroundColor: AppTheme.primary),
              onPressed: isSubmitting
                  ? null
                  : () async {
                      final reason = reasonController.text.trim();
                      if (reason.isEmpty) return;
                      setDialogState(() => isSubmitting = true);
                      try {
                        await apiClient.post(
                          '/tasks/${task['id']}/notes',
                          data: {
                            'content': '[SUPERVISOR OVERRIDE] Unlocked work despite prerequisite "$prereqTitle" incomplete. Reason: $reason',
                            'needs_follow_up': false,
                          },
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        onOverrideCompleted();
                      } catch (e) {
                        setDialogState(() => isSubmitting = false);
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(content: Text('Failed to submit override: $e')),
                          );
                        }
                      }
                    },
              child: isSubmitting
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Authorize Override'),
            ),
          ],
        ),
      ),
    );
  }
}
