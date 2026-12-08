import {
  BadRequestException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model } from 'mongoose';
import { Task, TaskDocument, TaskStatus } from '../tasks/entities/task.entity';
import { Project, ProjectDocument } from '../projects/entities/project.entity';
import { Flat, FlatDocument } from '../flats/entities/flat.entity';
import { UsersService } from '../users/users.service';
import { NotificationsService } from './notifications.service';
import {
  buildIdFilter,
  buildIdsFilter,
  toCleanObject,
} from '../common/mongo-id.util';

export interface ReminderTaskItem {
  id: string;
  title: string;
  status: string;
  priority: string;
  due_date: Date | null;
  is_overdue: boolean;
  needs_follow_up: boolean;
  project_id: string;
  project_name: string;
  flat_id: string | null;
  flat_number: string | null;
}

export interface ReminderRecipientPreview {
  userId: string;
  name: string;
  role: string;
  phone: string | null;
  email: string | null;
  hasPushToken: boolean;
  taskCount: number;
  overdueCount: number;
  highPriorityCount: number;
  tasks: ReminderTaskItem[];
}

export interface PreviewTaskRemindersQuery {
  projectId?: string;
  status?: string;
  userId?: string;
  taskId?: string;
}

export interface SendTaskRemindersDto {
  mode?: 'all' | 'user' | 'task';
  taskId?: string;
  taskIds?: string[];
  targetUserId?: string;
  projectId?: string;
  status?: string;
  customMessage?: string;
}

@Injectable()
export class TaskRemindersService {
  constructor(
    @InjectModel(Task.name)
    private readonly taskRepo: Model<TaskDocument>,
    @InjectModel(Project.name)
    private readonly projectRepo: Model<ProjectDocument>,
    @InjectModel(Flat.name)
    private readonly flatRepo: Model<FlatDocument>,
    private readonly usersService: UsersService,
    private readonly notificationsService: NotificationsService,
  ) {}

  async previewReminders(query: PreviewTaskRemindersQuery): Promise<{
    totalMatchingTasks: number;
    totalAssignedUsers: number;
    usersWithPushEnabled: number;
    recipients: ReminderRecipientPreview[];
  }> {
    const grouped = await this.collectRecipientsAndTasks({
      taskId: query.taskId,
      targetUserId: query.userId,
      projectId: query.projectId,
      status: query.status,
    });

    const uniqueTaskIds = new Set<string>();
    for (const r of grouped) {
      for (const t of r.tasks) uniqueTaskIds.add(t.id);
    }

    return {
      totalMatchingTasks: uniqueTaskIds.size,
      totalAssignedUsers: grouped.length,
      usersWithPushEnabled: grouped.filter(r => r.hasPushToken).length,
      recipients: grouped,
    };
  }

  async sendReminders(
    dto: SendTaskRemindersDto,
    sender: { id: string; name?: string; role?: string },
  ) {
    const mode =
      dto.mode ||
      (dto.taskId ? 'task' : dto.targetUserId ? 'user' : 'all');

    if (mode === 'user' && !dto.targetUserId) {
      throw new BadRequestException('targetUserId is required when reminding an assigned person.');
    }
    if (mode === 'task' && !dto.taskId) {
      throw new BadRequestException('taskId is required when sending a task reminder.');
    }

    const recipients = await this.collectRecipientsAndTasks({
      taskId: dto.taskId,
      taskIds: dto.taskIds,
      targetUserId: dto.targetUserId,
      projectId: dto.projectId,
      status: dto.status,
      strictSingleTask: mode === 'task',
    });

    if (recipients.length === 0) {
      return {
        success: true,
        mode,
        notifiedUsersCount: 0,
        tasksCount: 0,
        pushSentCount: 0,
        pushFailedCount: 0,
        usersWithoutPushTokenCount: 0,
        message: 'No matching assigned tasks found to remind.',
        recipients: [],
      };
    }

    let senderName = sender?.name?.trim() || '';
    if (!senderName && sender?.id) {
      try {
        const senderUser = await this.usersService.findOne(sender.id);
        senderName = senderUser?.name?.trim() || '';
      } catch {
        // fallback cleanly
      }
    }
    if (!senderName) {
      senderName = sender?.role === 'super_admin' ? 'Super Admin' : 'Admin';
    }

    const customMessage = (dto.customMessage || '').trim();
    const uniqueTaskIds = new Set<string>();
    let totalPushSent = 0;
    let totalPushFailed = 0;
    let usersWithoutPushTokenCount = 0;
    const recipientResults: Array<{
      userId: string;
      name: string;
      taskCount: number;
      pushStatus: string;
      notificationId: string | null;
    }> = [];

    for (const recipient of recipients) {
      for (const t of recipient.tasks) {
        uniqueTaskIds.add(t.id);
      }

      const payload = this.buildRecipientNotificationPayload({
        recipient,
        senderName,
        customMessage,
        projectFilter: dto.projectId,
      });

      const sendResult = await this.notificationsService.sendToUsers({
        userIds: [recipient.userId],
        title: payload.title,
        body: payload.body,
        type: 'task_reminder',
        taskId: payload.primaryTaskId,
        taskIds: recipient.tasks.map(t => t.id),
        projectId: payload.projectId,
        flatId: payload.flatId,
        route: payload.route,
        senderId: sender?.id || null,
        senderName,
        priority: 'high',
        channelId: 'task_notifications',
        metadata: {
          task_count: recipient.tasks.length,
          overdue_count: recipient.overdueCount,
          custom_message: customMessage || null,
          tasks: recipient.tasks.map(t => ({
            id: t.id,
            title: t.title,
            status: t.status,
            priority: t.priority,
            due_date: t.due_date,
            is_overdue: t.is_overdue,
            project_id: t.project_id,
            project_name: t.project_name,
            flat_number: t.flat_number,
          })),
        },
      });

      totalPushSent += sendResult.pushSentCount;
      totalPushFailed += sendResult.pushFailureCount;
      usersWithoutPushTokenCount += sendResult.usersWithoutTokensCount;

      const savedNotif = sendResult.notifications[0];
      recipientResults.push({
        userId: recipient.userId,
        name: recipient.name,
        taskCount: recipient.tasks.length,
        pushStatus: savedNotif?.push_status || (recipient.hasPushToken ? 'sent' : 'no_token'),
        notificationId: savedNotif?.id || null,
      });
    }

    return {
      success: true,
      mode,
      notifiedUsersCount: recipients.length,
      tasksCount: uniqueTaskIds.size,
      pushSentCount: totalPushSent,
      pushFailedCount: totalPushFailed,
      usersWithoutPushTokenCount,
      message: `Sent task reminder to ${recipients.length} ${recipients.length === 1 ? 'person' : 'people'} covering ${uniqueTaskIds.size} ${uniqueTaskIds.size === 1 ? 'task' : 'tasks'}.`,
      recipients: recipientResults,
    };
  }

  private async collectRecipientsAndTasks(params: {
    taskId?: string;
    taskIds?: string[];
    targetUserId?: string;
    projectId?: string;
    status?: string;
    strictSingleTask?: boolean;
  }): Promise<ReminderRecipientPreview[]> {
    const now = new Date();
    let rawTasks: any[] = [];

    // Resolve candidate IDs if filtering to a single user
    let targetCandidateIds: string[] | null = null;
    if (params.targetUserId) {
      const targetUserIdTrimmed = params.targetUserId.trim();
      const matchedUsers = await this.usersService.findUsersByIds([targetUserIdTrimmed]);
      const idSet = new Set<string>([targetUserIdTrimmed]);
      for (const u of matchedUsers) {
        if (u.id) idSet.add(u.id);
        if ((u as any)._id) idSet.add((u as any)._id.toString());
      }
      targetCandidateIds = Array.from(idSet);
    }

    if (params.taskId) {
      const task = await this.taskRepo.findOne(buildIdFilter(params.taskId)).lean().exec();
      if (!task) {
        throw new NotFoundException('Task not found');
      }
      const assignees = this.extractTaskAssigneeIds(task);
      if (assignees.length === 0) {
        if (params.strictSingleTask) {
          throw new BadRequestException('This task has no assigned users to notify.');
        }
        return [];
      }
      if (
        targetCandidateIds &&
        !assignees.some(aid => targetCandidateIds!.includes(aid))
      ) {
        if (params.strictSingleTask) {
          throw new BadRequestException('The selected user is not assigned to this task.');
        }
        return [];
      }
      rawTasks = [task];
    } else {
      const filter: Record<string, any> = {};
      const andClauses: any[] = [];

      const statusFilter = (params.status || 'pending').toLowerCase();
      if (statusFilter === 'todo') {
        filter.status = TaskStatus.TODO;
      } else if (statusFilter === 'in_progress') {
        filter.status = TaskStatus.IN_PROGRESS;
      } else if (statusFilter === 'overdue') {
        filter.status = { $ne: TaskStatus.COMPLETED };
        filter.due_date = { $lt: now, $ne: null };
      } else if (statusFilter === 'follow_up') {
        filter.status = { $ne: TaskStatus.COMPLETED };
        filter.needs_follow_up = true;
      } else if (statusFilter === 'all_assigned') {
        // include any status as long as assigned
      } else {
        // 'pending' default: all incomplete tasks
        filter.status = { $ne: TaskStatus.COMPLETED };
      }

      if (params.projectId && params.projectId !== 'all') {
        filter.project_id = params.projectId;
      } else if (!params.taskIds?.length) {
        const activeProjects = await this.projectRepo
          .find({ status: { $ne: 'archived' } })
          .select('id _id')
          .lean()
          .exec();
        const activeIds = activeProjects
          .flatMap((p: any) => [p.id, p._id?.toString()])
          .filter(Boolean);
        if (!activeIds.length) {
          return [];
        }
        filter.project_id = { $in: activeIds };
      }

      if (params.taskIds && params.taskIds.length > 0) {
        andClauses.push(buildIdsFilter(params.taskIds));
      }

      if (targetCandidateIds) {
        andClauses.push({
          $or: [
            { assigned_to: { $in: targetCandidateIds } },
            { assigned_user_ids: { $in: targetCandidateIds } },
          ],
        });
      } else {
        andClauses.push({
          $or: [
            { assigned_to: { $nin: [null, ''] } },
            { 'assigned_user_ids.0': { $exists: true } },
          ],
        });
      }

      if (andClauses.length > 0) {
        filter.$and = andClauses;
      }

      rawTasks = await this.taskRepo
        .find(filter)
        .sort({ due_date: 1, created_at: -1 })
        .lean()
        .exec();
    }

    if (!rawTasks.length) {
      return [];
    }

    // Collect project, flat, and assignee IDs for hydration
    const projectIds = new Set<string>();
    const flatIds = new Set<string>();
    const assigneeIds = new Set<string>();

    for (const rawTask of rawTasks) {
      const t = toCleanObject<any>(rawTask);
      if (t.project_id) projectIds.add(t.project_id);
      if (t.flat_id) flatIds.add(t.flat_id);
      for (const uid of this.extractTaskAssigneeIds(t)) {
        if (!targetCandidateIds || targetCandidateIds.includes(uid)) {
          assigneeIds.add(uid);
        }
      }
    }

    if (!assigneeIds.size) {
      return [];
    }

    const [projects, flats, users] = await Promise.all([
      projectIds.size > 0
        ? this.projectRepo
            .find(buildIdsFilter(Array.from(projectIds)))
            .select('id name')
            .lean()
            .exec()
        : [],
      flatIds.size > 0
        ? this.flatRepo
            .find(buildIdsFilter(Array.from(flatIds)))
            .select('id flat_number')
            .lean()
            .exec()
        : [],
      this.usersService.findUsersByIds(Array.from(assigneeIds)),
    ]);

    const projectMap = new Map<string, string>();
    for (const p of projects) {
      const cleanP = toCleanObject<any>(p);
      if (cleanP.id) projectMap.set(cleanP.id, cleanP.name || 'Project');
      if (p._id) projectMap.set(p._id.toString(), cleanP.name || 'Project');
    }

    const flatMap = new Map<string, string>();
    for (const f of flats) {
      const cleanF = toCleanObject<any>(f);
      if (cleanF.id) flatMap.set(cleanF.id, cleanF.flat_number || '');
      if (f._id) flatMap.set(f._id.toString(), cleanF.flat_number || '');
    }

    const userMap = new Map<string, any>();
    for (const u of users) {
      const canonicalId = String(u.id || (u as any)._id || '');
      if (canonicalId) userMap.set(canonicalId, u);
      if ((u as any)._id) userMap.set((u as any)._id.toString(), u);
    }

    const groupedByUser = new Map<
      string,
      {
        user: any;
        seenTaskIds: Set<string>;
        tasks: ReminderTaskItem[];
      }
    >();

    for (const rawTask of rawTasks) {
      const t = toCleanObject<any>(rawTask);
      const taskAssignees = this.extractTaskAssigneeIds(t);
      const dueDate = t.due_date ? new Date(t.due_date) : null;
      const validDueDate = dueDate && !Number.isNaN(dueDate.getTime()) ? dueDate : null;
      const isOverdue =
        !!validDueDate &&
        validDueDate.getTime() < now.getTime() &&
        t.status !== TaskStatus.COMPLETED;

      const taskItem: ReminderTaskItem = {
        id: String(t.id),
        title: String(t.title || 'Untitled Task'),
        status: String(t.status || TaskStatus.TODO),
        priority: String(t.priority || 'medium'),
        due_date: validDueDate,
        is_overdue: isOverdue,
        needs_follow_up: !!t.needs_follow_up,
        project_id: String(t.project_id || ''),
        project_name: projectMap.get(t.project_id) || 'Project',
        flat_id: t.flat_id ? String(t.flat_id) : null,
        flat_number:
          (t.flat_id ? flatMap.get(t.flat_id) : null) ||
          t.area_name ||
          null,
      };

      for (const rawUid of taskAssignees) {
        if (targetCandidateIds && !targetCandidateIds.includes(rawUid)) {
          continue;
        }
        const user = userMap.get(rawUid);
        if (!user) continue;

        const canonicalUserId = String(user.id || (user as any)._id);
        let bucket = groupedByUser.get(canonicalUserId);
        if (!bucket) {
          bucket = {
            user,
            seenTaskIds: new Set<string>(),
            tasks: [],
          };
          groupedByUser.set(canonicalUserId, bucket);
        }

        if (!bucket.seenTaskIds.has(taskItem.id)) {
          bucket.seenTaskIds.add(taskItem.id);
          bucket.tasks.push(taskItem);
        }
      }
    }

    const priorityRank: Record<string, number> = { high: 0, medium: 1, low: 2 };

    const previews: ReminderRecipientPreview[] = [];
    for (const [canonicalUserId, bucket] of groupedByUser.entries()) {
      bucket.tasks.sort((a, b) => {
        if (a.is_overdue !== b.is_overdue) return a.is_overdue ? -1 : 1;
        const pDiff =
          (priorityRank[a.priority] ?? 1) - (priorityRank[b.priority] ?? 1);
        if (pDiff !== 0) return pDiff;
        if (a.due_date && b.due_date) {
          return a.due_date.getTime() - b.due_date.getTime();
        }
        if (a.due_date) return -1;
        if (b.due_date) return 1;
        return a.title.localeCompare(b.title);
      });

      const tokens = this.usersService.extractUserTokens(bucket.user);

      previews.push({
        userId: canonicalUserId,
        name: bucket.user.name || bucket.user.phone || bucket.user.email || 'Team Member',
        role: bucket.user.role || 'viewer',
        phone: bucket.user.phone || null,
        email: bucket.user.email || null,
        hasPushToken: tokens.length > 0,
        taskCount: bucket.tasks.length,
        overdueCount: bucket.tasks.filter(t => t.is_overdue).length,
        highPriorityCount: bucket.tasks.filter(t => t.priority === 'high').length,
        tasks: bucket.tasks,
      });
    }

    previews.sort((a, b) => {
      if (a.overdueCount !== b.overdueCount) return b.overdueCount - a.overdueCount;
      if (a.taskCount !== b.taskCount) return b.taskCount - a.taskCount;
      return a.name.localeCompare(b.name);
    });

    return previews;
  }

  private extractTaskAssigneeIds(task: any): string[] {
    const ids = new Set<string>();
    if (task?.assigned_to) {
      ids.add(String(task.assigned_to).trim());
    }
    if (Array.isArray(task?.assigned_user_ids)) {
      for (const uid of task.assigned_user_ids) {
        if (uid) ids.add(String(uid).trim());
      }
    }
    return Array.from(ids).filter(Boolean);
  }

  private formatFlatLabel(rawLabel?: string | null): string {
    const clean = String(rawLabel || '').trim();
    if (!clean) return '';
    if (/^(flat|unit|shop|floor|block|room|lobby|terrace|roof|garage|parking|common)/i.test(clean)) {
      return clean;
    }
    return `Flat ${clean}`;
  }

  private formatTaskStatusLabel(status?: string | null): string {
    switch (String(status || 'todo').toLowerCase()) {
      case 'in_progress':
        return 'In Progress';
      case 'completed':
        return 'Completed';
      default:
        return 'Not Started';
    }
  }

  private formatTaskContext(task: ReminderTaskItem): string {
    const parts: string[] = [];
    const flatLabel = this.formatFlatLabel(task.flat_number);
    if (flatLabel) parts.push(flatLabel);
    if (task.project_name) parts.push(task.project_name);
    return parts.join(' • ');
  }

  private buildRecipientNotificationPayload(params: {
    recipient: ReminderRecipientPreview;
    senderName: string;
    customMessage: string;
    projectFilter?: string;
  }): {
    title: string;
    body: string;
    route: string;
    primaryTaskId: string | null;
    projectId: string | null;
    flatId: string | null;
  } {
    const { recipient, senderName, customMessage, projectFilter } = params;
    const tasks = recipient.tasks;

    if (tasks.length === 1) {
      const t = tasks[0];
      const title = t.is_overdue
        ? `⏰ Overdue Task: ${t.title}`
        : `⏰ Task Reminder: ${t.title}`;

      const contextText = this.formatTaskContext(t);
      const contextStr = contextText ? ` (${contextText})` : '';
      const statusLabel = this.formatTaskStatusLabel(t.status);
      const priorityLabel =
        String(t.priority || '').toLowerCase() === 'high' ? 'High Priority' : '';

      const metaParts: string[] = [`Status: ${statusLabel}`];
      if (priorityLabel) metaParts.push(priorityLabel);
      if (t.due_date) {
        const formattedDue = t.due_date.toLocaleDateString('en-IN', {
          day: 'numeric',
          month: 'short',
        });
        metaParts.push(
          t.is_overdue ? `Overdue since ${formattedDue}` : `Due ${formattedDue}`,
        );
      }
      const metaStr = ` [${metaParts.join(' • ')}]`;

      const body = customMessage
        ? `${senderName}: "${customMessage}" — Task: "${t.title}"${contextStr}${metaStr}.`
        : `Reminder from ${senderName}: Please update "${t.title}"${contextStr}${metaStr}.`;

      return {
        title,
        body,
        route: `/my-tasks?taskId=${encodeURIComponent(t.id)}`,
        primaryTaskId: t.id,
        projectId: t.project_id || null,
        flatId: t.flat_id || null,
      };
    }

    const overdueCount = recipient.overdueCount;
    const highPriorityCount = recipient.highPriorityCount;
    const title =
      overdueCount > 0
        ? `⏰ Reminder: ${tasks.length} Assigned Tasks (${overdueCount} Overdue)`
        : `⏰ Reminder: ${tasks.length} Assigned Tasks`;

    const previewNames = tasks
      .slice(0, 3)
      .map(t => {
        const ctx = this.formatTaskContext(t);
        const tag = t.is_overdue ? ', Overdue' : '';
        return ctx ? `"${t.title}" (${ctx}${tag})` : `"${t.title}"${tag ? ` (${tag.slice(2)})` : ''}`;
      })
      .join(', ');
    const remainingCount = tasks.length - 3;
    const tasksSummary =
      remainingCount > 0 ? `${previewNames} +${remainingCount} more` : previewNames;

    const breakdownParts: string[] = [];
    if (overdueCount > 0) breakdownParts.push(`${overdueCount} overdue`);
    if (highPriorityCount > 0) breakdownParts.push(`${highPriorityCount} high priority`);
    const breakdownStr =
      breakdownParts.length > 0 ? ` (${breakdownParts.join(', ')})` : '';

    const body = customMessage
      ? `${senderName}: "${customMessage}" — ${tasks.length} tasks${breakdownStr}: ${tasksSummary}.`
      : `Reminder from ${senderName}: You have ${tasks.length} pending tasks${breakdownStr} — ${tasksSummary}.`;

    const distinctProjects = Array.from(
      new Set(tasks.map(t => t.project_id).filter(Boolean)),
    );
    const singleProjectId =
      projectFilter && projectFilter !== 'all'
        ? projectFilter
        : distinctProjects.length === 1
          ? distinctProjects[0]
          : null;

    const route = singleProjectId
      ? `/my-tasks?projectId=${encodeURIComponent(singleProjectId)}`
      : '/my-tasks';

    return {
      title,
      body,
      route,
      primaryTaskId: null,
      projectId: singleProjectId,
      flatId: null,
    };
  }
}
