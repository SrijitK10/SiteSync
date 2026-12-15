import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import '../services/api_client.dart';
import '../services/platform_utils.dart';
import '../theme/app_theme.dart';
import 'task_attachments_widget.dart';

/// Shared helpers for multi-task selection, range selection, and confirmed deletion.
class TaskSelectionHelper {
  static String taskIdOf(Map<String, dynamic> task) {
    return (task['id'] ?? task['_id'] ?? '').toString();
  }

  /// Toggles [taskId] in [selectedIds], or selects a contiguous range in
  /// [visibleTasks] when Shift is held on desktop/web and [anchorTaskId] exists.
  static String? toggleSelection({
    required Set<String> selectedIds,
    required String taskId,
    required List<Map<String, dynamic>> visibleTasks,
    String? anchorTaskId,
  }) {
    if (taskId.isEmpty) return anchorTaskId;

    final shiftHeld = HardwareKeyboard.instance.isShiftPressed;
    if (shiftHeld && anchorTaskId != null && anchorTaskId.isNotEmpty) {
      final anchorIdx = visibleTasks.indexWhere(
        (t) => taskIdOf(t) == anchorTaskId,
      );
      final targetIdx = visibleTasks.indexWhere((t) => taskIdOf(t) == taskId);
      if (anchorIdx != -1 && targetIdx != -1) {
        final start = anchorIdx < targetIdx ? anchorIdx : targetIdx;
        final end = anchorIdx < targetIdx ? targetIdx : anchorIdx;
        for (int i = start; i <= end; i++) {
          final id = taskIdOf(visibleTasks[i]);
          if (id.isNotEmpty) selectedIds.add(id);
        }
        return taskId;
      }
    }

    if (selectedIds.contains(taskId)) {
      selectedIds.remove(taskId);
    } else {
      selectedIds.add(taskId);
    }
    return taskId;
  }

  static bool areAllVisibleSelected(
    Set<String> selectedIds,
    List<Map<String, dynamic>> visibleTasks,
  ) {
    final visibleIds = visibleTasks
        .map(taskIdOf)
        .where((id) => id.isNotEmpty)
        .toList();
    if (visibleIds.isEmpty) return false;
    return visibleIds.every(selectedIds.contains);
  }

  static void toggleSelectAllVisible(
    Set<String> selectedIds,
    List<Map<String, dynamic>> visibleTasks,
  ) {
    final visibleIds = visibleTasks
        .map(taskIdOf)
        .where((id) => id.isNotEmpty)
        .toList();
    if (visibleIds.isEmpty) return;

    if (visibleIds.every(selectedIds.contains)) {
      selectedIds.removeAll(visibleIds);
    } else {
      selectedIds.addAll(visibleIds);
    }
  }

  /// Opens a confirmation dialog and deletes [selectedTasks] if confirmed.
  /// Invokes [onConfirmed] after the user confirms and before the network call.
  /// Returns `true` when deletion succeeded.
  static Future<bool> confirmAndDeleteTasks(
    BuildContext context, {
    required List<Map<String, dynamic>> selectedTasks,
    VoidCallback? onConfirmed,
  }) async {
    final tasksWithIds = selectedTasks
        .where((t) => taskIdOf(t).isNotEmpty)
        .toList();
    if (tasksWithIds.isEmpty) return false;

    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final count = tasksWithIds.length;
    final firstTitle = (tasksWithIds.first['title'] ?? l.untitled).toString();
    final previewTitles = tasksWithIds
        .take(5)
        .map((t) => (t['title'] ?? l.untitled).toString())
        .toList();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.delete_outline_rounded, color: cs.error, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                count == 1 ? l.deleteTask : l.deleteSelectedTasksTitle(count),
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: count == 1
              ? Text(l.deleteTaskConfirmMsg(firstTitle))
              : SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.deleteSelectedTasksConfirmMsg(count)),
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: AppTheme.cardDecoration(
                          ctx,
                          radius: 8,
                          color: AppTheme.secondarySurfaceColor(ctx),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final title in previewTitles)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 2,
                                ),
                                child: Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(ctx).textTheme.bodySmall
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                              ),
                            if (count > previewTitles.length)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  l.andMoreTasksCount(
                                    count - previewTitles.length,
                                  ),
                                  style: Theme.of(ctx).textTheme.bodySmall
                                      ?.copyWith(color: cs.onSurfaceVariant),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: cs.error,
              foregroundColor: cs.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.delete),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return false;
    onConfirmed?.call();

    final ids = tasksWithIds.map(taskIdOf).toList();
    final messenger = ScaffoldMessenger.of(context);

    try {
      if (ids.length == 1) {
        await apiClient.delete('/tasks/${ids.first}');
      } else {
        try {
          await apiClient.post(
            '/tasks/batch-delete',
            data: {'taskIds': ids},
          );
        } on DioException catch (e) {
          if (e.response?.statusCode == 404) {
            for (final id in ids) {
              await apiClient.delete('/tasks/$id');
            }
          } else {
            rethrow;
          }
        }
      }

      if (!kIsWeb) {
        for (final id in ids) {
          unawaited(TaskAttachmentsWidget.deleteLocalFiles(id));
        }
      }

      messenger.showSnackBar(
        SnackBar(
          content: Text(
            ids.length == 1
                ? l.taskDeletedSuccess
                : l.tasksDeletedSuccess(ids.length),
          ),
        ),
      );
      return true;
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(extractErrorMessage(e))));
      return false;
    }
  }
}

/// Contextual multi-select action bar for task lists across Web, Windows, and Android.
class TaskSelectionBar extends StatelessWidget {
  final int selectedCount;
  final bool allVisibleSelected;
  final bool isDeleting;
  final VoidCallback onCancel;
  final VoidCallback onToggleSelectAll;
  final VoidCallback onDeleteSelected;

  const TaskSelectionBar({
    super.key,
    required this.selectedCount,
    required this.allVisibleSelected,
    required this.isDeleting,
    required this.onCancel,
    required this.onToggleSelectAll,
    required this.onDeleteSelected,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          cs.primary.withValues(alpha: isDark ? 0.16 : 0.06),
          cs.surface,
        ),
        border: Border(
          bottom: BorderSide(color: AppTheme.outlineColor(context)),
        ),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                tooltip: l.cancel,
                icon: const Icon(Icons.close_rounded),
                onPressed: isDeleting ? null : onCancel,
              ),
              const SizedBox(width: 4),
              Text(
                l.selectedTasksCount(selectedCount),
                style: AppTheme.tabular(
                  Theme.of(context).textTheme.titleSmall!.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 44),
                ),
                onPressed: isDeleting ? null : onToggleSelectAll,
                icon: Icon(
                  allVisibleSelected
                      ? Icons.deselect_rounded
                      : Icons.select_all_rounded,
                  size: 18,
                ),
                label: Text(
                  allVisibleSelected ? l.deselectAllBtn : l.selectAllBtn,
                ),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  backgroundColor: cs.error,
                  foregroundColor: cs.onError,
                ),
                onPressed: (selectedCount == 0 || isDeleting)
                    ? null
                    : onDeleteSelected,
                icon: isDeleting
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: cs.onError,
                        ),
                      )
                    : const Icon(Icons.delete_outline_rounded, size: 18),
                label: Text(
                  selectedCount > 0
                      ? l.deleteSelectedTasksBtn(selectedCount)
                      : l.delete,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
