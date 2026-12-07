import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../l10n/app_localizations.dart';
import '../state/sync_queue_provider.dart';
import '../theme/app_theme.dart';

/// Compact status pill for queued offline updates and retry triggers.
class SyncStatusPill extends ConsumerWidget {
  const SyncStatusPill({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final status = ref.watch(syncQueueStatusProvider);

    if (status.hasErrors) {
      final errColor = AppTheme.statusDanger(context);
      return InkWell(
        onTap: () {
          ref.read(syncQueueServiceProvider).retryAll();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l.syncRetryingMsg)),
          );
        },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: errColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: errColor.withValues(alpha: 0.45)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.sync_problem_rounded, color: errColor, size: 15),
              const SizedBox(width: 5),
              Text(
                l.syncRetryCount(status.failed),
                style: AppTheme.tabular(
                  TextStyle(
                    color: errColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (status.pending > 0) {
      final warnColor = AppTheme.statusWarning(context);
      return InkWell(
        onTap: () => ref.read(syncQueueServiceProvider).processQueue(),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: warnColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: warnColor.withValues(alpha: 0.45)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: warnColor,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                l.syncQueuedCount(status.pending),
                style: AppTheme.tabular(
                  TextStyle(
                    color: warnColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final okColor = AppTheme.statusSuccess(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: okColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: okColor.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_circle_rounded, color: okColor, size: 14),
          const SizedBox(width: 5),
          Text(
            l.syncDoneLabel,
            style: TextStyle(
              color: okColor,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
