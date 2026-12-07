import {
  Body,
  Controller,
  Get,
  Param,
  Patch,
  Post,
  Query,
  Request,
  UseGuards,
} from '@nestjs/common';
import { AuthGuard } from '@nestjs/passport';
import { RolesGuard } from '../auth/roles.guard';
import { Roles } from '../auth/roles.decorator';
import { DailyDigestService } from './daily-digest.service';
import { NotificationsService } from './notifications.service';
import {
  type SendTaskRemindersDto,
  TaskRemindersService,
} from './task-reminders.service';

@Controller('notifications')
@UseGuards(AuthGuard('jwt'), RolesGuard)
export class NotificationsController {
  constructor(
    private readonly dailyDigestService: DailyDigestService,
    private readonly notificationsService: NotificationsService,
    private readonly taskRemindersService: TaskRemindersService,
  ) {}

  // ── User Notification Inbox (All Authenticated Roles) ──

  @Get('my')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  getMyNotifications(
    @Request() req: any,
    @Query('unreadOnly') unreadOnly?: string,
    @Query('limit') limit?: string,
  ) {
    const userId = req.user?.userId || req.user?.id;
    return this.notificationsService.getUserNotifications(userId, {
      unreadOnly: unreadOnly === 'true',
      limit: limit ? Number(limit) : undefined,
    });
  }

  @Get('unread-count')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  getUnreadCount(@Request() req: any) {
    const userId = req.user?.userId || req.user?.id;
    return this.notificationsService.getUnreadCount(userId);
  }

  @Patch('read-all')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  markAllAsRead(@Request() req: any) {
    const userId = req.user?.userId || req.user?.id;
    return this.notificationsService.markAllAsRead(userId);
  }

  @Patch(':id/read')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  markAsRead(@Request() req: any, @Param('id') id: string) {
    const userId = req.user?.userId || req.user?.id;
    return this.notificationsService.markAsRead(id, userId);
  }

  // ── Task Reminders (Super Admin & Admin Only) ──

  @Get('task-reminders/preview')
  @Roles('admin', 'super_admin')
  previewTaskReminders(
    @Query('projectId') projectId?: string,
    @Query('status') status?: string,
    @Query('userId') userId?: string,
    @Query('taskId') taskId?: string,
  ) {
    return this.taskRemindersService.previewReminders({
      projectId,
      status,
      userId,
      taskId,
    });
  }

  @Post('task-reminders/send')
  @Roles('admin', 'super_admin')
  sendTaskReminders(
    @Request() req: any,
    @Body() body: SendTaskRemindersDto,
  ) {
    return this.taskRemindersService.sendReminders(body, {
      id: req.user?.userId || req.user?.id,
      name: req.user?.name,
      role: req.user?.role,
    });
  }

  // ── Daily Digest ──

  @Get('daily-digest/latest')
  @Roles('admin', 'super_admin', 'site_manager')
  async getLatestDailyDigest() {
    return this.dailyDigestService.getLatestDigest();
  }

  @Post('daily-digest/trigger')
  @Roles('admin', 'super_admin')
  async triggerDailyDigest(@Query('date') date?: string) {
    return this.dailyDigestService.generateAndDispatchDigest(date);
  }
}
