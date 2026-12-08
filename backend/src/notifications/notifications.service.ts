import { Injectable, Logger, NotFoundException, Optional } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model } from 'mongoose';
import { randomUUID } from 'crypto';
import * as admin from 'firebase-admin';
import { UsersService } from '../users/users.service';
import {
  UserNotification,
  UserNotificationDocument,
} from './entities/user-notification.entity';
import { buildIdFilter, toCleanObject, toCleanObjects } from '../common/mongo-id.util';

export interface InstantCriticalAlertOptions {
  title: string;
  body: string;
  eventType: 'task_blocker' | 'invoice_mismatch' | 'stock_out' | 'urgent_po' | 'critical';
  projectId?: string;
  excludeUserId?: string;
  data?: Record<string, string>;
}

export interface DailyDigestAlertOptions {
  title: string;
  body: string;
  digestId?: string;
  data?: Record<string, string>;
}

export interface SendToUsersOptions {
  userIds: string[];
  title: string;
  body: string;
  type?: string;
  taskId?: string | null;
  taskIds?: string[];
  projectId?: string | null;
  flatId?: string | null;
  route?: string | null;
  senderId?: string | null;
  senderName?: string | null;
  priority?: 'high' | 'normal';
  channelId?: string;
  data?: Record<string, string>;
  metadata?: Record<string, any>;
}

export interface SendToUsersResult {
  recipientCount: number;
  pushSentCount: number;
  pushFailureCount: number;
  usersWithTokensCount: number;
  usersWithoutTokensCount: number;
  notifications: UserNotification[];
}

export interface TaskAssignmentNotificationOptions {
  task: any;
  recipientUserIds: string[];
  assignedByUserId?: string | null;
  assignedByName?: string | null;
}

interface MulticastDispatchResult {
  successCount: number;
  failureCount: number;
  invalidTokens: string[];
}

@Injectable()
export class NotificationsService {
  private readonly logger = new Logger(NotificationsService.name);

  constructor(
    private readonly usersService: UsersService,
    @Optional()
    @InjectModel(UserNotification.name)
    private readonly userNotificationRepo?: Model<UserNotificationDocument>,
  ) {}

  /**
   * General role-based notification dispatch (Backwards compatible).
   * Persists in-app inbox notifications when user records are available and routes
   * FCM pushes to the appropriate notification channel and priority.
   */
  async sendNotification(
    title: string,
    body: string,
    recipientRoles: string[],
    excludeUserId: string,
    data?: any,
    projectId?: string,
    excludeUserIds?: string[],
  ) {
    try {
      const type = String(data?.type || 'general');
      const rawPriority = String(data?.priority || '').toLowerCase();
      const priority: 'high' | 'normal' =
        rawPriority === 'normal'
          ? 'normal'
          : rawPriority === 'high' || rawPriority === 'critical'
            ? 'high'
            : type === 'daily_digest' || type === 'weekly_report_ready'
              ? 'normal'
              : 'high';

      const channelId =
        data?.channelId ||
        (type === 'task_assigned' ||
        type === 'task_reminder' ||
        type === 'task_created' ||
        type === 'task_completed'
          ? 'task_notifications'
          : type === 'task_blocker' || type === 'material_request'
            ? 'critical_alerts'
            : type === 'daily_digest' || type === 'weekly_report_ready'
              ? 'daily_digest'
              : 'high_importance_channel');

      if (typeof (this.usersService as any).findUsersByRoles === 'function') {
        const preferenceKey =
          type === 'task_blocker'
            ? 'instant_critical'
            : type === 'daily_digest' || type === 'weekly_report_ready'
              ? 'daily_digest'
              : undefined;

        const users = await this.usersService.findUsersByRoles(
          recipientRoles,
          excludeUserId,
          projectId,
          preferenceKey,
          excludeUserIds,
        );

        const userIds = Array.from(
          new Set(
            (users || [])
              .map(u => String(u.id || (u as any)._id || '').trim())
              .filter(Boolean),
          ),
        );

        if (userIds.length === 0) {
          this.logger.log(`No recipients found for roles ${recipientRoles.join(', ')}`);
          return;
        }

        const stringData: Record<string, string> = {};
        if (data && typeof data === 'object') {
          for (const [k, v] of Object.entries(data)) {
            if (v !== undefined && v !== null) {
              stringData[k] = String(v);
            }
          }
        }

        await this.sendToUsers({
          userIds,
          title,
          body,
          type,
          taskId: data?.taskId || data?.task_id || null,
          projectId: projectId || data?.projectId || data?.project_id || null,
          flatId: data?.flatId || data?.flat_id || null,
          route: data?.route || (projectId ? `/projects/${projectId}` : '/projects'),
          senderId: excludeUserId || null,
          senderName: data?.actorName || data?.senderName || null,
          priority,
          channelId,
          data: stringData,
          metadata: data && typeof data === 'object' ? data : {},
        });
        return;
      }

      const tokens = await this.usersService.findTokensByRoles(
        recipientRoles,
        excludeUserId,
        projectId,
        undefined,
        excludeUserIds,
      );

      if (!tokens || tokens.length === 0) {
        this.logger.log(`No tokens found for roles ${recipientRoles.join(', ')}`);
        return;
      }

      await this.dispatchMulticast(title, body, tokens, data, priority, channelId);
    } catch (error) {
      this.logger.error('Error sending notification:', error);
    }
  }

  /**
   * Send push + persisted in-app notifications directly to specific user IDs.
   */
  async sendToUsers(options: SendToUsersOptions): Promise<SendToUsersResult> {
    const cleanUserIds = Array.from(
      new Set((options.userIds || []).map(id => String(id || '').trim()).filter(Boolean)),
    );
    if (!cleanUserIds.length) {
      return {
        recipientCount: 0,
        pushSentCount: 0,
        pushFailureCount: 0,
        usersWithTokensCount: 0,
        usersWithoutTokensCount: 0,
        notifications: [],
      };
    }

    const type = options.type || 'general';
    const priority = options.priority || 'high';
    const channelId =
      options.channelId ||
      (type === 'task_assigned' || type === 'task_reminder'
        ? 'task_notifications'
        : priority === 'high'
          ? 'critical_alerts'
          : 'daily_digest');

    const route = options.route || '/my-tasks';
    const allTokens = new Set<string>();
    const canonicalUserTokenMap = new Map<string, string[]>();
    let usersWithTokensCount = 0;

    if (typeof (this.usersService as any).findUsersByIds === 'function') {
      const users = await this.usersService.findUsersByIds(cleanUserIds);
      const userLookup = new Map<string, any>();
      for (const u of users) {
        const canonicalId = String(u.id || (u as any)._id || '');
        if (canonicalId) userLookup.set(canonicalId, u);
        if ((u as any)._id) userLookup.set((u as any)._id.toString(), u);
      }

      for (const uid of cleanUserIds) {
        const user = userLookup.get(uid);
        const tokens =
          typeof (this.usersService as any).extractUserTokens === 'function'
            ? this.usersService.extractUserTokens(user)
            : user?.fcm_token
              ? [user.fcm_token]
              : [];
        canonicalUserTokenMap.set(uid, tokens);
        if (tokens.length > 0) {
          usersWithTokensCount++;
          for (const t of tokens) allTokens.add(t);
        }
      }
    } else if (typeof (this.usersService as any).findTokensByUserIds === 'function') {
      const tokens = await this.usersService.findTokensByUserIds(cleanUserIds);
      for (const t of tokens) allTokens.add(t);
      usersWithTokensCount = tokens.length > 0 ? cleanUserIds.length : 0;
    }

    const tokensArray = Array.from(allTokens);
    let pushSentCount = 0;
    let pushFailureCount = 0;

    if (tokensArray.length > 0) {
      const payloadData: Record<string, string> = {
        ...(options.data || {}),
        type,
        route,
        task_id: options.taskId || '',
        taskId: options.taskId || '',
        project_id: options.projectId || '',
        projectId: options.projectId || '',
        flat_id: options.flatId || '',
        flatId: options.flatId || '',
      };

      const dispatchResult =
        (await this.dispatchMulticast(
          options.title,
          options.body,
          tokensArray,
          payloadData,
          priority,
          channelId,
        )) ?? {
          successCount: tokensArray.length,
          failureCount: 0,
          invalidTokens: [],
        };

      pushSentCount = dispatchResult.successCount;
      pushFailureCount = dispatchResult.failureCount;

      if (
        dispatchResult.invalidTokens.length > 0 &&
        typeof (this.usersService as any).removeInvalidFcmTokens === 'function'
      ) {
        await this.usersService
          .removeInvalidFcmTokens(dispatchResult.invalidTokens)
          .catch(err => this.logger.warn('Failed to clean invalid FCM tokens:', err));
      }
    }

    const usersWithoutTokensCount = Math.max(0, cleanUserIds.length - usersWithTokensCount);

    const notifications: UserNotification[] = [];
    if (this.userNotificationRepo) {
      const docsToInsert = cleanUserIds.map(uid => {
        const userTokens = canonicalUserTokenMap.get(uid) || [];
        let pushStatus: string;
        if (userTokens.length === 0 && tokensArray.length === 0) {
          pushStatus = 'no_token';
        } else if (userTokens.length === 0) {
          pushStatus = 'no_token';
        } else if (pushSentCount > 0 && pushFailureCount === 0) {
          pushStatus = 'sent';
        } else if (pushSentCount > 0) {
          pushStatus = 'partial';
        } else {
          pushStatus = 'failed';
        }

        return {
          id: randomUUID(),
          user_id: uid,
          type,
          title: options.title,
          body: options.body,
          project_id: options.projectId || null,
          flat_id: options.flatId || null,
          task_id: options.taskId || null,
          task_ids: options.taskIds || (options.taskId ? [options.taskId] : []),
          route,
          sender_id: options.senderId || null,
          sender_name: options.senderName || null,
          is_read: false,
          read_at: null,
          push_status: pushStatus,
          metadata: options.metadata || {},
        };
      });

      const inserted = await this.userNotificationRepo.insertMany(docsToInsert);
      for (const doc of inserted) {
        notifications.push(toCleanObject<UserNotification>(doc));
      }
    }

    return {
      recipientCount: cleanUserIds.length,
      pushSentCount,
      pushFailureCount,
      usersWithTokensCount,
      usersWithoutTokensCount,
      notifications,
    };
  }

  /**
   * Formats and sends a task assignment notification to one or more newly assigned users.
   */
  async sendTaskAssignmentNotification(
    options: TaskAssignmentNotificationOptions,
  ): Promise<SendToUsersResult> {
    const { task, recipientUserIds, assignedByUserId, assignedByName } = options;
    const cleanRecipients = Array.from(
      new Set((recipientUserIds || []).map(id => String(id || '').trim()).filter(Boolean)),
    );
    if (!cleanRecipients.length || !task) {
      return {
        recipientCount: 0,
        pushSentCount: 0,
        pushFailureCount: 0,
        usersWithTokensCount: 0,
        usersWithoutTokensCount: 0,
        notifications: [],
      };
    }

    const taskTitle = String(task.title || 'Untitled Task').trim();
    const projectName = String(task.project?.name || '').trim();
    const rawFlat = String(task.flat?.flat_number || task.area_name || '').trim();
    const flatLabel = this.formatLocationLabel(rawFlat, task.flat?.area_type || task.area_type);
    const milestoneName = String(task.milestone_name || '').trim();
    const priority = String(task.priority || 'medium').toLowerCase();
    const priorityLabel = this.formatPriorityLabel(priority);
    const dueStr = this.formatShortDate(task.due_date);

    const contextParts: string[] = [];
    if (flatLabel) contextParts.push(flatLabel);
    if (projectName) contextParts.push(projectName);

    const title =
      priority === 'high' ? '🔴 High-Priority Task Assigned' : '📋 New Task Assigned';

    const details: string[] = [];
    if (contextParts.length > 0) details.push(contextParts.join(' • '));
    if (milestoneName) details.push(milestoneName);
    details.push(`${priorityLabel} Priority`);
    if (dueStr) details.push(`Due ${dueStr}`);
    if (assignedByName) details.push(`Assigned by ${assignedByName}`);

    const body = `You have been assigned "${taskTitle}" (${details.join(' | ')}).`;

    const route = `/my-tasks?taskId=${encodeURIComponent(String(task.id || ''))}`;

    return this.sendToUsers({
      userIds: cleanRecipients,
      title,
      body,
      type: 'task_assigned',
      taskId: task.id || null,
      taskIds: task.id ? [task.id] : [],
      projectId: task.project_id || task.project?.id || null,
      flatId: task.flat_id || task.flat?.id || null,
      route,
      senderId: assignedByUserId || null,
      senderName: assignedByName || null,
      priority: 'high',
      channelId: 'task_notifications',
      metadata: {
        task_title: taskTitle,
        project_name: projectName || null,
        flat_number: flatLabel || null,
        milestone_name: milestoneName || null,
        priority,
        due_date: task.due_date || null,
        status: task.status || 'todo',
      },
    });
  }

  /**
   * Lists persisted notifications for the authenticated user.
   */
  async getUserNotifications(
    userId: string,
    options?: { unreadOnly?: boolean; limit?: number },
  ): Promise<{ notifications: UserNotification[]; unreadCount: number }> {
    if (!this.userNotificationRepo || !userId) {
      return { notifications: [], unreadCount: 0 };
    }

    const filter: Record<string, any> = { user_id: userId };
    if (options?.unreadOnly) {
      filter.is_read = false;
    }

    const limit = Math.min(Math.max(Number(options?.limit) || 50, 1), 100);

    const [items, unreadCount] = await Promise.all([
      this.userNotificationRepo
        .find(filter)
        .sort({ created_at: -1 })
        .limit(limit)
        .lean()
        .exec(),
      this.userNotificationRepo.countDocuments({ user_id: userId, is_read: false }),
    ]);

    return {
      notifications: toCleanObjects<UserNotification>(items),
      unreadCount,
    };
  }

  async getUnreadCount(userId: string): Promise<{ unreadCount: number }> {
    if (!this.userNotificationRepo || !userId) {
      return { unreadCount: 0 };
    }
    const unreadCount = await this.userNotificationRepo.countDocuments({
      user_id: userId,
      is_read: false,
    });
    return { unreadCount };
  }

  async markAsRead(notificationId: string, userId: string): Promise<UserNotification> {
    if (!this.userNotificationRepo) {
      throw new NotFoundException('Notification not found');
    }

    const updated = await this.userNotificationRepo
      .findOneAndUpdate(
        { ...buildIdFilter(notificationId), user_id: userId },
        { $set: { is_read: true, read_at: new Date() } },
        { returnDocument: 'after' },
      )
      .lean()
      .exec();

    if (!updated) {
      throw new NotFoundException('Notification not found');
    }
    return toCleanObject<UserNotification>(updated);
  }

  async markAllAsRead(userId: string): Promise<{ updatedCount: number }> {
    if (!this.userNotificationRepo || !userId) {
      return { updatedCount: 0 };
    }
    const res = await this.userNotificationRepo
      .updateMany(
        { user_id: userId, is_read: false },
        { $set: { is_read: true, read_at: new Date() } },
      )
      .exec();

    return { updatedCount: (res as any).modifiedCount ?? 0 };
  }

  /**
   * Tiered Route 1: Instant Critical FCM alerts (task blockers, invoice mismatches, stock-outs, urgent POs)
   * Respects user notification_preferences.instant_critical
   */
  async sendInstantCriticalAlert(options: InstantCriticalAlertOptions) {
    try {
      const recipientRoles = ['super_admin', 'admin', 'site_manager'];
      const tokens = await this.usersService.findTokensByRoles(
        recipientRoles,
        options.excludeUserId,
        options.projectId,
        'instant_critical',
      );

      if (!tokens || tokens.length === 0) {
        this.logger.log(`[Tiered Instant Critical] No tokens found for event: ${options.eventType}`);
        return;
      }

      const payloadData = {
        ...(options.data || {}),
        priority: 'critical',
        event_type: options.eventType,
        project_id: options.projectId || '',
      };

      await this.dispatchMulticast(
        options.title,
        options.body,
        tokens,
        payloadData,
        'high',
      );
      this.logger.log(`[Tiered Instant Critical] Alert sent for ${options.eventType} to ${tokens.length} devices.`);
    } catch (error) {
      this.logger.error('[Tiered Instant Critical] Error dispatching alert:', error);
    }
  }

  /**
   * Tiered Route 2: Daily 8:00 PM IST AI Digest alert
   * Dispatched to Admin / Super Admin who have notification_preferences.daily_digest !== false
   */
  async sendDailyDigestAlert(options: DailyDigestAlertOptions) {
    try {
      const recipientRoles = ['super_admin', 'admin'];
      const tokens = await this.usersService.findTokensByRoles(
        recipientRoles,
        undefined,
        undefined,
        'daily_digest',
      );

      if (!tokens || tokens.length === 0) {
        this.logger.log('[Tiered Daily Digest] No tokens found for daily digest subscribers.');
        return;
      }

      const payloadData = {
        ...(options.data || {}),
        type: 'daily_digest',
        digest_id: options.digestId || '',
      };

      await this.dispatchMulticast(
        options.title,
        options.body,
        tokens,
        payloadData,
        'normal',
      );
      this.logger.log(`[Tiered Daily Digest] 8:00 PM briefing alert dispatched to ${tokens.length} devices.`);
    } catch (error) {
      this.logger.error('[Tiered Daily Digest] Error dispatching daily digest:', error);
    }
  }

  private formatLocationLabel(rawLabel?: string | null, areaType?: string | null): string {
    const clean = String(rawLabel || '').trim();
    if (!clean) return '';
    if (areaType === 'common_area') return clean;
    if (/^(flat|unit|shop|floor|block|room|lobby|terrace|roof|garage|parking|common)/i.test(clean)) {
      return clean;
    }
    return `Flat ${clean}`;
  }

  private formatPriorityLabel(priority?: string | null): string {
    switch (String(priority || 'medium').toLowerCase()) {
      case 'high':
        return 'High';
      case 'low':
        return 'Low';
      default:
        return 'Normal';
    }
  }

  private formatShortDate(rawDate: any): string | null {
    if (!rawDate) return null;
    const d = new Date(rawDate);
    if (Number.isNaN(d.getTime())) return null;
    return d.toLocaleDateString('en-IN', { day: 'numeric', month: 'short' });
  }

  private async dispatchMulticast(
    title: string,
    body: string,
    tokens: string[],
    data?: Record<string, string>,
    priority: 'high' | 'normal' = 'normal',
    channelId?: string,
  ): Promise<MulticastDispatchResult> {
    const cleanTokens = Array.from(
      new Set((tokens || []).map(t => String(t || '').trim()).filter(Boolean)),
    );
    if (!cleanTokens.length) {
      return { successCount: 0, failureCount: 0, invalidTokens: [] };
    }

    if (!admin.apps?.length) {
      this.logger.warn('Firebase Admin SDK is not initialized; skipping FCM dispatch.');
      return { successCount: 0, failureCount: cleanTokens.length, invalidTokens: [] };
    }

    const stringData: Record<string, string> = {
      click_action: 'FLUTTER_NOTIFICATION_CLICK',
    };
    if (data) {
      for (const [k, v] of Object.entries(data)) {
        stringData[k] = v !== null && v !== undefined ? String(v) : '';
      }
    }

    const effectiveChannelId =
      channelId || (priority === 'high' ? 'critical_alerts' : 'daily_digest');

    const message: admin.messaging.MulticastMessage = {
      notification: {
        title,
        body,
      },
      data: stringData,
      android: {
        priority: priority === 'high' ? 'high' : 'normal',
        notification: {
          sound: 'default',
          channelId: effectiveChannelId,
        },
      },
      apns: {
        payload: {
          aps: {
            sound: 'default',
            alert: {
              title,
              body,
            },
          },
        },
      },
      webpush: {
        notification: {
          title,
          body,
          icon: '/favicon.png',
        },
        fcmOptions: {
          link: stringData.route ? `/#${stringData.route}` : '/#/projects',
        },
      },
      tokens: cleanTokens,
    };

    try {
      const response = await admin.messaging().sendEachForMulticast(message);
      this.logger.log(
        `Successfully sent ${response.successCount} messages. Failed: ${response.failureCount}`,
      );

      const invalidTokens: string[] = [];
      if (response.failureCount > 0) {
        response.responses.forEach((resp, idx) => {
          if (!resp.success) {
            const errCode = (resp.error as any)?.code || '';
            if (
              errCode === 'messaging/registration-token-not-registered' ||
              errCode === 'messaging/invalid-registration-token'
            ) {
              invalidTokens.push(cleanTokens[idx]);
            }
            this.logger.error(`Failed to send to token ${cleanTokens[idx]}: ${resp.error}`);
          }
        });
      }

      return {
        successCount: response.successCount,
        failureCount: response.failureCount,
        invalidTokens,
      };
    } catch (error) {
      this.logger.error('FCM multicast dispatch threw an error:', error);
      return {
        successCount: 0,
        failureCount: cleanTokens.length,
        invalidTokens: [],
      };
    }
  }
}
