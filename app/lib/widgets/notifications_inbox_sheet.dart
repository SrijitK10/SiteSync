import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import '../state/notifications_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/app_card.dart';

class NotificationsBellButton extends ConsumerWidget {
  final Color? iconColor;

  const NotificationsBellButton({super.key, this.iconColor});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final inbox = ref.watch(notificationsProvider);
    final unread = inbox.unreadCount;

    return IconButton(
      tooltip: l.notificationsTitle,
      onPressed: () => NotificationsInboxSheet.show(context),
      icon: Badge(
        isLabelVisible: unread > 0,
        label: Text(unread > 99 ? '99+' : '$unread'),
        backgroundColor: AppTheme.statusDanger(context),
        child: Icon(
          unread > 0
              ? Icons.notifications_active_outlined
              : Icons.notifications_outlined,
          color: iconColor,
        ),
      ),
    );
  }
}

class NotificationsInboxSheet extends ConsumerStatefulWidget {
  const NotificationsInboxSheet({super.key});

  static Future<void> show(BuildContext context) {
    return AppTheme.showAdaptiveSheet<void>(
      context: context,
      maxWidth: 560,
      builder: (_) => const NotificationsInboxSheet(),
    );
  }

  @override
  ConsumerState<NotificationsInboxSheet> createState() =>
      _NotificationsInboxSheetState();
}

class _NotificationsInboxSheetState
    extends ConsumerState<NotificationsInboxSheet> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(notificationsProvider.notifier).refresh());
  }

  void _openRoute(BuildContext context, String route) {
    final trimmed = route.trim();
    if (trimmed.isEmpty) return;
    final parsed = Uri.tryParse(trimmed);
    final path = parsed?.path ?? trimmed;
    const shellPaths = {'/projects', '/my-tasks', '/dashboard', '/assistant'};

    Navigator.of(context).pop();
    if (shellPaths.contains(path)) {
      context.go(trimmed);
    } else {
      context.push(trimmed);
    }
  }

  String _formatTimestamp(dynamic raw, AppLocalizations l) {
    if (raw == null) return '';
    final dt = DateTime.tryParse(raw.toString())?.toLocal();
    if (dt == null) return '';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return l.justNow;
    if (diff.inMinutes < 60) return l.minutesAgo(diff.inMinutes);
    if (diff.inHours < 24) return l.hoursAgo(diff.inHours);
    return DateFormat('dd MMM, hh:mm a').format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final state = ref.watch(notificationsProvider);
    final maxHeight = MediaQuery.of(context).size.height * 0.84;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 10, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                l.notificationsTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleLarge,
                              ),
                            ),
                            if (state.unreadCount > 0) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.statusDanger(
                                    context,
                                  ).withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  l.unreadCountPill(state.unreadCount),
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: AppTheme.statusDanger(context),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (state.unreadCount > 0)
                    TextButton(
                      onPressed: () => ref
                          .read(notificationsProvider.notifier)
                          .markAllAsRead(),
                      child: Text(l.markAllRead),
                    ),
                  IconButton(
                    icon: const Icon(Icons.refresh),
                    tooltip: l.refresh,
                    onPressed: () =>
                        ref.read(notificationsProvider.notifier).refresh(),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: l.cancel,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: state.isLoading && state.notifications.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(36),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : state.notifications.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(36),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.notifications_none_rounded,
                            size: 48,
                            color: theme.textTheme.bodySmall?.color,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            l.noNotificationsTitle,
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            l.noNotificationsSubtitle,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.all(14),
                      itemCount: state.notifications.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (ctx, idx) {
                        return _buildNotificationCard(
                          ctx,
                          state.notifications[idx],
                          l,
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotificationCard(
    BuildContext context,
    Map<String, dynamic> notif,
    AppLocalizations l,
  ) {
    final theme = Theme.of(context);
    final id = (notif['id'] ?? notif['_id'] ?? '').toString();
    final type = (notif['type'] ?? 'general').toString();
    final title = (notif['title'] ?? l.notificationsTitle).toString();
    final body = (notif['body'] ?? '').toString();
    final isRead = notif['is_read'] == true;
    final senderName = notif['sender_name']?.toString() ?? '';
    final route = notif['route']?.toString() ?? '/my-tasks';
    final timeStr = _formatTimestamp(notif['created_at'], l);
    final metadata = notif['metadata'] is Map
        ? Map<String, dynamic>.from(notif['metadata'] as Map)
        : const <String, dynamic>{};
    final embeddedTasks = metadata['tasks'] is List
        ? (metadata['tasks'] as List)
              .whereType<Map>()
              .map((t) => Map<String, dynamic>.from(t))
              .toList()
        : const <Map<String, dynamic>>[];

    IconData iconData = Icons.notifications_outlined;
    Color badgeColor = theme.colorScheme.primary;
    String badgeLabel = l.notifTypeUpdate;

    if (type == 'task_assigned') {
      iconData = Icons.assignment_ind_outlined;
      badgeColor = theme.colorScheme.primary;
      badgeLabel = l.notifTypeAssigned;
    } else if (type == 'task_reminder') {
      iconData = Icons.alarm_outlined;
      badgeColor = AppTheme.statusWarning(context);
      badgeLabel = l.notifTypeReminder;
    } else if (type == 'task_blocker') {
      iconData = Icons.warning_amber_rounded;
      badgeColor = AppTheme.statusDanger(context);
      badgeLabel = l.notifTypeBlocker;
    } else if (type == 'task_completed') {
      iconData = Icons.check_circle_outline;
      badgeColor = AppTheme.success;
      badgeLabel = l.notifTypeCompleted;
    } else if (type == 'task_created') {
      iconData = Icons.add_task_outlined;
      badgeColor = theme.colorScheme.primary;
      badgeLabel = l.notifTypeNewTask;
    } else if (type == 'material_request') {
      iconData = Icons.inventory_2_outlined;
      badgeColor = AppTheme.statusWarning(context);
      badgeLabel = l.notifTypeMaterial;
    } else if (type == 'material_approved' ||
        type == 'material_ordered' ||
        type == 'material_delivered' ||
        type == 'material_rejected' ||
        type == 'material_update') {
      iconData = type == 'material_rejected'
          ? Icons.cancel_outlined
          : Icons.local_shipping_outlined;
      badgeColor = type == 'material_rejected'
          ? AppTheme.statusDanger(context)
          : type == 'material_delivered' || type == 'material_approved'
              ? AppTheme.success
              : theme.colorScheme.primary;
      badgeLabel = l.notifTypeMaterial;
    } else if (type == 'project_created') {
      iconData = Icons.apartment_outlined;
      badgeColor = theme.colorScheme.primary;
      badgeLabel = l.notifTypeProject;
    } else if (type == 'progress_image') {
      iconData = Icons.photo_camera_outlined;
      badgeColor = theme.colorScheme.secondary;
      badgeLabel = l.notifTypePhoto;
    } else if (type == 'daily_digest' || type == 'weekly_report_ready') {
      iconData = Icons.summarize_outlined;
      badgeColor = theme.colorScheme.primary;
      badgeLabel = l.notifTypeReport;
    }

    final contextChips = <String>[
      if ((metadata['project_name'] ?? metadata['projectName'] ?? '')
          .toString()
          .trim()
          .isNotEmpty)
        (metadata['project_name'] ?? metadata['projectName']).toString().trim(),
      if ((metadata['flat_number'] ?? '').toString().trim().isNotEmpty)
        (metadata['flat_number']).toString().trim(),
      if ((metadata['po_number'] ?? '').toString().trim().isNotEmpty)
        'PO: ${(metadata['po_number']).toString().trim()}',
    ];

    return AppCard(
      color: isRead
          ? theme.colorScheme.surface
          : badgeColor.withValues(alpha: 0.05),
      borderColor: isRead
          ? AppTheme.outlineColor(context)
          : badgeColor.withValues(alpha: 0.45),
      padding: const EdgeInsets.all(14),
      onTap: () {
        if (!isRead && id.isNotEmpty) {
          ref.read(notificationsProvider.notifier).markAsRead(id);
        }
        _openRoute(context, route);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(iconData, size: 16, color: badgeColor),
              const SizedBox(width: 6),
              Text(
                badgeLabel,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: badgeColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (senderName.isNotEmpty) ...[
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    '· ${l.fromSender(senderName)}',
                    style: theme.textTheme.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
              const Spacer(),
              if (timeStr.isNotEmpty)
                Text(timeStr, style: theme.textTheme.bodySmall),
              if (!isRead) ...[
                const SizedBox(width: 6),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: badgeColor,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: isRead ? FontWeight.w500 : FontWeight.w700,
            ),
          ),
          if (body.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(body, style: theme.textTheme.bodyMedium),
          ],
          if (embeddedTasks.isEmpty && contextChips.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: contextChips
                  .map(
                    (chip) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.secondarySurfaceColor(context),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        chip,
                        style: theme.textTheme.labelMedium,
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
          if (embeddedTasks.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: embeddedTasks.take(3).map((t) {
                final tTitle = (t['title'] ?? '').toString();
                final flatNum = (t['flat_number'] ?? '').toString();
                final isOverdue = t['is_overdue'] == true;
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isOverdue
                        ? AppTheme.statusDanger(context).withValues(alpha: 0.1)
                        : AppTheme.secondarySurfaceColor(context),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    flatNum.isNotEmpty ? '$flatNum: $tTitle' : tTitle,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: isOverdue ? AppTheme.statusDanger(context) : null,
                    ),
                  ),
                );
              }).toList(),
            ),
            if (embeddedTasks.length > 3)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  l.moreAssignedTasks(embeddedTasks.length - 3),
                  style: theme.textTheme.bodySmall,
                ),
              ),
          ],
        ],
      ),
    );
  }
}
