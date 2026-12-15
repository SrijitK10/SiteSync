import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_localizations.dart';
import '../state/windows_update_provider.dart';
import '../theme/app_theme.dart';

/// Non-intrusive top update bar shown on Windows Desktop when a newer release
/// is published on GitHub Releases.
class WindowsUpdateBanner extends ConsumerWidget {
  const WindowsUpdateBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final updateState = ref.watch(windowsUpdateProvider);
    if (!updateState.shouldShowBanner) {
      return const SizedBox.shrink();
    }

    final release = updateState.availableRelease!;
    final l = AppLocalizations.of(context);
    if (l == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final notifier = ref.read(windowsUpdateProvider.notifier);

    final String statusText;
    switch (updateState.phase) {
      case WindowsUpdatePhase.downloading:
        final percent = (updateState.downloadProgress * 100).round();
        statusText = l.downloadingUpdateLabel(percent);
      case WindowsUpdatePhase.verifying:
        statusText = l.verifyingUpdateLabel;
      case WindowsUpdatePhase.installing:
        statusText = l.installingUpdateLabel;
      default:
        statusText = l.updateAvailableTitle(release.fullVersion);
    }

    return Material(
      color: colorScheme.primaryContainer.withValues(alpha: 0.92),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: AppTheme.outlineColor(context)),
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(
                  Icons.system_update_alt_rounded,
                  size: 18,
                  color: colorScheme.onPrimaryContainer,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    statusText,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onPrimaryContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                if (updateState.phase == WindowsUpdatePhase.available) ...[
                  FilledButton.icon(
                    onPressed: notifier.downloadAndInstall,
                    icon: const Icon(Icons.download_rounded, size: 16),
                    label: Text(l.updateNowBtn),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    onPressed: notifier.dismissBanner,
                    icon: const Icon(Icons.close, size: 18),
                    color: colorScheme.onPrimaryContainer,
                    tooltip: l.closeBtn,
                    visualDensity: VisualDensity.compact,
                  ),
                ] else
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      value: updateState.phase == WindowsUpdatePhase.downloading &&
                              updateState.downloadProgress > 0
                          ? updateState.downloadProgress
                          : null,
                    ),
                  ),
              ],
            ),
            if (updateState.phase == WindowsUpdatePhase.downloading ||
                updateState.phase == WindowsUpdatePhase.verifying) ...[
              const SizedBox(height: 6),
              LinearProgressIndicator(
                value: updateState.phase == WindowsUpdatePhase.downloading &&
                        updateState.downloadProgress > 0
                    ? updateState.downloadProgress
                    : null,
                minHeight: 3,
                borderRadius: BorderRadius.circular(2),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
