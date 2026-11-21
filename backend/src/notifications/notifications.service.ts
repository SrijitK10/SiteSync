import { Injectable, Logger } from '@nestjs/common';
import * as admin from 'firebase-admin';
import { UsersService } from '../users/users.service';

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

@Injectable()
export class NotificationsService {
  private readonly logger = new Logger(NotificationsService.name);

  constructor(private readonly usersService: UsersService) {}

  /**
   * General role-based notification dispatch (Backwards compatible)
   */
  async sendNotification(
    title: string,
    body: string,
    recipientRoles: string[],
    excludeUserId: string,
    data?: any,
    projectId?: string,
  ) {
    try {
      const tokens = await this.usersService.findTokensByRoles(
        recipientRoles,
        excludeUserId,
        projectId,
      );

      if (!tokens || tokens.length === 0) {
        this.logger.log(`No tokens found for roles ${recipientRoles.join(', ')}`);
        return;
      }

      await this.dispatchMulticast(title, body, tokens, data);
    } catch (error) {
      this.logger.error('Error sending notification:', error);
    }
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

  private async dispatchMulticast(
    title: string,
    body: string,
    tokens: string[],
    data?: Record<string, string>,
    priority: 'high' | 'normal' = 'normal',
  ) {
    const stringData: Record<string, string> = {
      click_action: 'FLUTTER_NOTIFICATION_CLICK',
    };
    if (data) {
      for (const [k, v] of Object.entries(data)) {
        stringData[k] = v !== null && v !== undefined ? String(v) : '';
      }
    }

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
          channelId: priority === 'high' ? 'critical_alerts' : 'daily_digest',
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
      tokens,
    };

    const response = await admin.messaging().sendEachForMulticast(message);
    this.logger.log(
      `Successfully sent ${response.successCount} messages. Failed: ${response.failureCount}`,
    );

    if (response.failureCount > 0) {
      response.responses.forEach((resp, idx) => {
        if (!resp.success) {
          this.logger.error(`Failed to send to token ${tokens[idx]}: ${resp.error}`);
        }
      });
    }
  }
}
