import { Injectable, Logger, NotFoundException, ForbiddenException } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model } from 'mongoose';
import { randomUUID } from 'crypto';

import { TaskDocument, Task, TaskStatus } from './entities/task.entity';
import { TaskAttachmentDocument, TaskAttachment } from './entities/task-attachment.entity';
import { ProjectDocument, Project } from '../projects/entities/project.entity';
import { FlatDocument, Flat } from '../flats/entities/flat.entity';
import { UserDocument, User } from '../users/entities/user.entity';
import { NotificationsService } from '../notifications/notifications.service';
import { TranslationService } from '../translation/translation.service';
import { buildIdFilter, buildIdsFilter, toCleanObject, toCleanObjects } from '../common/mongo-id.util';

@Injectable()
export class TasksService {
  private readonly logger = new Logger(TasksService.name);

  constructor(
    @InjectModel(Task.name)
    private tasksRepository: Model<TaskDocument>,
    @InjectModel(TaskAttachment.name)
    private attachmentsRepository: Model<TaskAttachmentDocument>,
    @InjectModel(Project.name)
    private projectsRepository: Model<ProjectDocument>,
    @InjectModel(Flat.name)
    private flatsRepository: Model<FlatDocument>,
    @InjectModel(User.name)
    private usersRepository: Model<UserDocument>,
    private readonly notificationsService: NotificationsService,
    private readonly translationService: TranslationService,
  ) {}

  private classifyAttachmentType(fileName: string, mimeType?: string | null): string {
    const lower = fileName.toLowerCase();
    if (lower.endsWith('.pdf')) return 'pdf';
    if (
      lower.endsWith('.jpg') ||
      lower.endsWith('.jpeg') ||
      lower.endsWith('.png') ||
      lower.endsWith('.gif') ||
      lower.endsWith('.webp') ||
      lower.endsWith('.heic') ||
      (mimeType?.startsWith('image/') ?? false)
    ) {
      return 'image';
    }

    return 'document';
  }

  private async translateTaskAndSave(taskId: string, title?: string, description?: string) {
    const targetLangs = ['en', 'hi', 'bn'];
    try {
      const updates: any = {};
      if (title) {
        updates.title_translations = await this.translationService.translateText(title, targetLangs);
      }
      if (description) {
        updates.description_translations = await this.translationService.translateText(description, targetLangs);
      }
      if (Object.keys(updates).length > 0) {
        await this.tasksRepository.findOneAndUpdate(
          buildIdFilter(taskId),
          { $set: updates },
        ).exec();
      }
    } catch (e) {
      console.error('Background translation failed', e);
    }
  }

  private async populateTasks(tasks: any[]): Promise<any[]> {
    if (!tasks || !tasks.length) return [];

    const projectIds = new Set<string>();
    const flatIds = new Set<string>();
    const userIds = new Set<string>();

    for (const t of tasks) {
      if (t.project_id) projectIds.add(t.project_id);
      if (t.flat_id) flatIds.add(t.flat_id);
      if (t.assigned_to) userIds.add(t.assigned_to);
      if (Array.isArray(t.assigned_user_ids)) {
        t.assigned_user_ids.forEach((uid: string) => uid && userIds.add(uid));
      }
      if (t.created_by) userIds.add(t.created_by);
      if (t.completed_by) userIds.add(t.completed_by);
    }

    const [projects, flats, users] = await Promise.all([
      projectIds.size > 0
        ? this.projectsRepository.find(buildIdsFilter(Array.from(projectIds))).select('id name location').lean().exec()
        : [],
      flatIds.size > 0
        ? this.flatsRepository.find(buildIdsFilter(Array.from(flatIds))).select('id flat_number area_type is_completed').lean().exec()
        : [],
      userIds.size > 0
        ? this.usersRepository.find(buildIdsFilter(Array.from(userIds))).select('id name phone email role').lean().exec()
        : [],
    ]);

    const projectMap = new Map<string, any>();
    for (const p of projects) {
      const cleanP = toCleanObject(p);
      projectMap.set(cleanP.id, cleanP);
      if (p._id) projectMap.set(p._id.toString(), cleanP);
    }

    const flatMap = new Map<string, any>();
    for (const f of flats) {
      const cleanF = toCleanObject(f);
      flatMap.set(cleanF.id, cleanF);
      if (f._id) flatMap.set(f._id.toString(), cleanF);
    }

    const userMap = new Map<string, any>();
    for (const u of users) {
      const cleanU = toCleanObject(u);
      userMap.set(cleanU.id, cleanU);
      if (u._id) userMap.set(u._id.toString(), cleanU);
    }

    return tasks.map(t => {
      const cleanT = toCleanObject<any>(t);
      cleanT.project = projectMap.get(t.project_id) || (t.project_id ? { id: t.project_id, name: '' } : null);
      cleanT.flat = flatMap.get(t.flat_id) || (t.flat_id ? { id: t.flat_id, flat_number: '' } : null);

      const assignees: any[] = [];
      if (Array.isArray(t.assigned_user_ids) && t.assigned_user_ids.length > 0) {
        for (const uid of t.assigned_user_ids) {
          const u = userMap.get(uid);
          if (u) assignees.push(u);
        }
      }
      const primaryAssignee = userMap.get(t.assigned_to) || (assignees.length > 0 ? assignees[0] : null);
      cleanT.assignee = primaryAssignee;
      cleanT.assignees = assignees.length > 0 ? assignees : (primaryAssignee ? [primaryAssignee] : []);

      cleanT.createdBy = userMap.get(t.created_by) || null;
      cleanT.completedBy = userMap.get(t.completed_by) || null;
      return cleanT;
    });
  }

  private extractUserIdsFromArray(raw: any): string[] {
    if (!Array.isArray(raw)) return [];
    return raw
      .map((u: any) => (typeof u === 'string' ? u : u?.id || u?._id))
      .filter(Boolean)
      .map((id: any) => String(id).trim())
      .filter(Boolean);
  }

  private resolveAssigneesFromDto(dto: any): {
    hasAssigneeUpdate: boolean;
    assignedTo: string | null;
    assignedUserIds: string[];
  } {
    const hasArrayField =
      dto.assignedUserIds !== undefined ||
      dto.assigned_user_ids !== undefined ||
      dto.assignedUsers !== undefined;
    const hasSingleField =
      dto.userId !== undefined ||
      dto.assignedTo !== undefined ||
      dto.assigned_to !== undefined ||
      dto.assignee !== undefined;

    if (!hasArrayField && !hasSingleField) {
      return { hasAssigneeUpdate: false, assignedTo: null, assignedUserIds: [] };
    }

    let assignedUserIds: string[] = [];
    if (dto.assignedUserIds !== undefined) {
      assignedUserIds = this.extractUserIdsFromArray(dto.assignedUserIds);
    } else if (dto.assigned_user_ids !== undefined) {
      assignedUserIds = this.extractUserIdsFromArray(dto.assigned_user_ids);
    } else if (dto.assignedUsers !== undefined) {
      assignedUserIds = this.extractUserIdsFromArray(dto.assignedUsers);
    }

    const rawSingle =
      dto.userId ?? dto.assignedTo ?? dto.assigned_to ?? dto.assignee?.id ?? dto.assignee?._id;
    let assignedTo = rawSingle ? String(rawSingle).trim() : null;

    if (assignedTo && !assignedUserIds.includes(assignedTo)) {
      assignedUserIds.push(assignedTo);
    }
    if (!assignedTo && assignedUserIds.length > 0) {
      assignedTo = assignedUserIds[0];
    }

    assignedUserIds = Array.from(new Set(assignedUserIds));
    return { hasAssigneeUpdate: true, assignedTo, assignedUserIds };
  }

  private isAdminRole(userRole?: string): boolean {
    return userRole === 'admin' || userRole === 'super_admin';
  }

  private hasSameAssignees(existing: any, nextIds: string[]): boolean {
    const existingSet = new Set(this.collectTaskAssigneeIds(existing));
    const nextSet = new Set(
      (nextIds || []).map(id => String(id || '').trim()).filter(Boolean),
    );
    if (existingSet.size !== nextSet.size) return false;
    for (const id of existingSet) {
      if (!nextSet.has(id)) return false;
    }
    return true;
  }

  private collectTaskAssigneeIds(task: any): string[] {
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

  private async resolveActorName(actorUserId?: string | null): Promise<string | null> {
    if (!actorUserId) return null;
    try {
      const users = await this.usersRepository
        .find(buildIdFilter(actorUserId))
        .select('id name')
        .lean()
        .exec();
      const actor = users?.[0];
      return actor?.name ? String(actor.name) : null;
    } catch {
      return null;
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

  private formatShortDate(rawDate: any): string | null {
    if (!rawDate) return null;
    const d = new Date(rawDate);
    if (Number.isNaN(d.getTime())) return null;
    return d.toLocaleDateString('en-IN', { day: 'numeric', month: 'short' });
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

  private buildTaskLocationPhrase(populated: any): {
    projectName: string;
    flatLabel: string;
    phrase: string;
  } {
    const projectName = String(populated?.project?.name || '').trim();
    const rawFlat = String(populated?.flat?.flat_number || populated?.area_name || '').trim();
    const flatLabel = this.formatLocationLabel(
      rawFlat,
      populated?.flat?.area_type || populated?.area_type,
    );

    let phrase = '';
    if (flatLabel && projectName) {
      phrase = ` for ${flatLabel} in ${projectName}`;
    } else if (projectName) {
      phrase = ` in ${projectName}`;
    } else if (flatLabel) {
      phrase = ` for ${flatLabel}`;
    }

    return { projectName, flatLabel, phrase };
  }

  private async notifyAssignedUsers(
    populatedTask: any,
    recipientUserIds: string[],
    actorUserId?: string,
    actorName?: string | null,
  ): Promise<string[]> {
    const targets = Array.from(
      new Set((recipientUserIds || []).map(id => String(id || '').trim()).filter(Boolean)),
    ).filter(uid => !actorUserId || uid !== actorUserId);

    if (!targets.length) return [];

    const resolvedActorName = actorName ?? (await this.resolveActorName(actorUserId));

    if (typeof (this.notificationsService as any).sendTaskAssignmentNotification === 'function') {
      await this.notificationsService.sendTaskAssignmentNotification({
        task: populatedTask,
        recipientUserIds: targets,
        assignedByUserId: actorUserId || null,
        assignedByName: resolvedActorName,
      });
    } else if (typeof (this.notificationsService as any).sendToUsers === 'function') {
      await this.notificationsService.sendToUsers({
        userIds: targets,
        title: '📋 New Task Assigned',
        body: `You have been assigned "${populatedTask.title || 'a task'}".`,
        type: 'task_assigned',
        taskId: populatedTask.id,
        projectId: populatedTask.project_id,
        flatId: populatedTask.flat_id,
        route: `/my-tasks?taskId=${encodeURIComponent(String(populatedTask.id || ''))}`,
      });
    }

    return targets;
  }

  async create(createTaskDto: any, userId?: string, userRole?: string): Promise<Task> {
    const syncId = createTaskDto.client_sync_id || createTaskDto.clientSyncId;
    if (syncId) {
      const existing = await this.tasksRepository.findOne({ client_sync_id: syncId }).exec();
      if (existing) {
        return (await this.populateTasks([toCleanObject<Task>(existing)]))[0];
      }
    }

    const taskId = randomUUID();
    const projectId = createTaskDto.projectId || createTaskDto.project?.id;
    const flatId = createTaskDto.flatId || createTaskDto.flat?.id || null;

    // Resolve assigned user(s) — only admin and super_admin may assign users
    const resolvedAssignees = this.resolveAssigneesFromDto(createTaskDto);
    if (
      userRole &&
      !this.isAdminRole(userRole) &&
      (resolvedAssignees.assignedTo || resolvedAssignees.assignedUserIds.length > 0)
    ) {
      throw new ForbiddenException('Only admins and super admins can assign users to tasks');
    }
    const assignedTo = this.isAdminRole(userRole) || !userRole ? resolvedAssignees.assignedTo : null;
    const assignedUserIds = this.isAdminRole(userRole) || !userRole ? resolvedAssignees.assignedUserIds : [];

    const milestoneId = createTaskDto.milestoneId || createTaskDto.milestone_id || null;
    const milestoneName = createTaskDto.milestoneName || createTaskDto.milestone_name || null;
    const areaType = createTaskDto.areaType || createTaskDto.area_type || (flatId ? 'flat' : 'project');
    const areaName = createTaskDto.areaName || createTaskDto.area_name || null;

    // Normalize subtasks
    const rawSubtasks = Array.isArray(createTaskDto.subtasks) ? createTaskDto.subtasks : [];
    const subtasks = rawSubtasks.map((st: any, idx: number) => ({
      id: st.id || randomUUID(),
      title: typeof st === 'string' ? st : (st.title || ''),
      status: st.status || TaskStatus.TODO,
      order: st.order !== undefined ? st.order : idx + 1,
      completed_by: st.completed_by || null,
      completed_at: st.completed_at ? new Date(st.completed_at) : null,
    }));

    // Normalize initial notes
    const rawNotes = Array.isArray(createTaskDto.notes) ? createTaskDto.notes : [];
    const notes = rawNotes.map((n: any) => ({
      id: n.id || randomUUID(),
      author_id: n.author_id || userId || 'system',
      author_name: n.author_name || 'Site User',
      author_role: n.author_role || 'site_manager',
      content: n.content || '',
      created_at: n.created_at ? new Date(n.created_at) : new Date(),
      needs_follow_up: !!n.needs_follow_up,
      follow_up_status: n.follow_up_status || (n.needs_follow_up ? 'pending' : 'resolved'),
      followed_up_by: n.followed_up_by || null,
      followed_up_name: n.followed_up_name || null,
      followed_up_at: n.followed_up_at ? new Date(n.followed_up_at) : null,
      follow_up_note: n.follow_up_note || null,
    }));

    const needsFollowUp = notes.some((n: any) => n.follow_up_status === 'pending');

    const task = new this.tasksRepository({
      id: taskId,
      title: createTaskDto.title,
      description: createTaskDto.description || null,
      status: createTaskDto.status || TaskStatus.TODO,
      due_date: createTaskDto.dueDate || createTaskDto.due_date || null,
      project_id: projectId,
      flat_id: flatId,
      assigned_to: assignedTo,
      assigned_user_ids: assignedUserIds,
      created_by: userId || null,
      completed_by: null,
      completed_at: null,
      milestone_id: milestoneId,
      milestone_name: milestoneName,
      priority: createTaskDto.priority || 'medium',
      area_type: areaType,
      area_name: areaName,
      subtasks,
      notes,
      needs_follow_up: needsFollowUp,
      prerequisite_task_id: createTaskDto.prerequisite_task_id || createTaskDto.prerequisiteTaskId || null,
      progress_pct: createTaskDto.progress_pct !== undefined ? Number(createTaskDto.progress_pct) : 0,
      target_qty: createTaskDto.target_qty !== undefined ? Number(createTaskDto.target_qty) : undefined,
      completed_qty: createTaskDto.completed_qty !== undefined ? Number(createTaskDto.completed_qty) : 0,
      unit: createTaskDto.unit || undefined,
      blocker_category: createTaskDto.blocker_category || undefined,
      client_sync_id: syncId || undefined,
      title_translations: {},
      description_translations: {},
    });

    const savedTask = await task.save();
    const result = toCleanObject<Task>(savedTask);

    // Asynchronously update translations
    this.translateTaskAndSave(taskId, createTaskDto.title, createTaskDto.description);

    const [populated] = await this.populateTasks([result]);

    // Notify specifically assigned user(s)
    let notifiedAssigneeIds: string[] = [];
    if (assignedUserIds.length > 0) {
      notifiedAssigneeIds = await this.notifyAssignedUsers(
        populated,
        assignedUserIds,
        userId,
        populated?.createdBy?.name || null,
      );
    }

    // Fire and forget general creation notification to non-assignee stakeholders
    if (userId) {
      const taskTitle = populated.title || 'Untitled Task';
      const creatorName =
        populated?.createdBy?.name || (await this.resolveActorName(userId)) || 'A team member';
      const { projectName, phrase } = this.buildTaskLocationPhrase(populated);
      const priorityLabel = this.formatPriorityLabel(populated.priority);
      const dueStr = this.formatShortDate(populated.due_date);
      const assigneeNames = Array.isArray(populated?.assignees)
        ? populated.assignees.map((a: any) => a?.name).filter(Boolean)
        : [];

      const metaParts = [`Priority: ${priorityLabel}`];
      if (dueStr) metaParts.push(`Due ${dueStr}`);
      metaParts.push(
        assigneeNames.length > 0
          ? `Assigned to ${assigneeNames.join(', ')}`
          : 'Unassigned',
      );

      this.notificationsService.sendNotification(
        'New Task Created',
        `"${taskTitle}" created by ${creatorName}${phrase} (${metaParts.join(' • ')}).`,
        ['super_admin', 'admin', 'site_manager', 'viewer'],
        userId,
        {
          route: `/projects/${projectId || ''}`,
          taskId: populated.id,
          projectId: projectId || '',
          projectName,
          type: 'task_created',
          actorName: creatorName,
        },
        projectId,
        notifiedAssigneeIds,
      );
    }

    return populated;
  }

  async findAllByProject(
    projectId: string,
    range?: string,
    startDate?: string,
    endDate?: string,
    flatId?: string,
    milestoneId?: string,
    needsFollowUp?: string,
    assignedTo?: string,
  ): Promise<Task[]> {
    const filter: any = { project_id: projectId };

    if (flatId) {
      filter.flat_id = flatId;
    }

    if (milestoneId) {
      filter.milestone_id = milestoneId;
    }

    if (needsFollowUp === 'true') {
      filter.needs_follow_up = true;
    }

    if (assignedTo) {
      filter.$or = [
        { assigned_to: assignedTo },
        { assigned_user_ids: assignedTo },
      ];
    }

    if (range && range !== 'all') {
      if (range === 'custom' && startDate && endDate) {
        filter.created_at = { $gte: new Date(startDate), $lte: new Date(endDate) };
      } else {
        const now = new Date();
        const ms = now.getTime();
        if (range === 'daily') {
          filter.created_at = { $gte: new Date(ms - 24 * 60 * 60 * 1000) };
        } else if (range === 'weekly') {
          filter.created_at = { $gte: new Date(ms - 7 * 24 * 60 * 60 * 1000) };
        } else if (range === 'monthly') {
          filter.created_at = { $gte: new Date(ms - 30 * 24 * 60 * 60 * 1000) };
        }
      }
    }

    const tasks = await this.tasksRepository.find(filter).sort({ created_at: -1 }).lean().exec();
    return this.populateTasks(tasks);
  }

  async findMyAssigned(userId: string, status?: string, projectId?: string): Promise<Task[]> {
    if (!userId) return [];

    const filter: any = {
      $or: [
        { assigned_to: userId },
        { assigned_user_ids: userId },
      ],
    };

    if (status && status !== 'all') {
      filter.status = status;
    }

    if (projectId && projectId !== 'all') {
      filter.project_id = projectId;
    }

    const tasks = await this.tasksRepository
      .find(filter)
      .sort({ due_date: 1, created_at: -1 })
      .lean()
      .exec();

    return this.populateTasks(tasks);
  }

  async findAllGlobal(range?: string, startDate?: string, endDate?: string): Promise<Task[]> {
    const filter: any = {};

    if (range && range !== 'all') {
      if (range === 'custom' && startDate && endDate) {
        filter.created_at = { $gte: new Date(startDate), $lte: new Date(endDate) };
      } else {
        const now = new Date();
        const ms = now.getTime();
        if (range === 'daily') {
          filter.created_at = { $gte: new Date(ms - 24 * 60 * 60 * 1000) };
        } else if (range === 'weekly') {
          filter.created_at = { $gte: new Date(ms - 7 * 24 * 60 * 60 * 1000) };
        } else if (range === 'monthly') {
          filter.created_at = { $gte: new Date(ms - 30 * 24 * 60 * 60 * 1000) };
        }
      }
    }

    const tasks = await this.tasksRepository.find(filter).sort({ created_at: -1 }).lean().exec();
    return this.populateTasks(tasks);
  }

  async findOne(id: string): Promise<Task> {
    const task = await this.tasksRepository.findOne(buildIdFilter(id)).lean().exec();
    if (!task) throw new NotFoundException('Task not found');
    const [populated] = await this.populateTasks([task]);
    return populated;
  }

  async update(id: string, updateTaskDto: any, userId?: string, userRole?: string): Promise<Task> {
    const existing = await this.tasksRepository.findOne(buildIdFilter(id)).lean().exec();
    if (!existing) throw new NotFoundException('Task not found');

    if (userRole === 'viewer') {
      const isAssigned =
        (userId && existing.assigned_to === userId) ||
        (userId && Array.isArray(existing.assigned_user_ids) && existing.assigned_user_ids.includes(userId));
      if (!isAssigned) {
        throw new ForbiddenException('You can only update tasks assigned to you');
      }
    }

    const previousAssigneeIds = new Set(this.collectTaskAssigneeIds(existing));

    const safeDto: Record<string, any> =
      userRole === 'viewer'
        ? {
            ...(updateTaskDto?.status !== undefined ? { status: updateTaskDto.status } : {}),
            ...(updateTaskDto?.progress_pct !== undefined ? { progress_pct: updateTaskDto.progress_pct } : {}),
            ...(updateTaskDto?.completed_qty !== undefined ? { completed_qty: updateTaskDto.completed_qty } : {}),
            ...(updateTaskDto?.blocker_category !== undefined ? { blocker_category: updateTaskDto.blocker_category } : {}),
          }
        : { ...updateTaskDto };

    delete safeDto.id;
    delete safeDto._id;
    delete safeDto.created_by;
    delete safeDto.created_at;

    const updateFields: any = { ...safeDto };

    if (safeDto.projectId) {
      updateFields.project_id = safeDto.projectId;
      delete updateFields.projectId;
    }
    if (safeDto.flatId !== undefined) {
      updateFields.flat_id = safeDto.flatId;
      delete updateFields.flatId;
    }

    const assigneeResolution = this.resolveAssigneesFromDto(safeDto);
    const canModifyAssignees = !userRole || this.isAdminRole(userRole);
    if (!canModifyAssignees && assigneeResolution.hasAssigneeUpdate) {
      if (!this.hasSameAssignees(existing, assigneeResolution.assignedUserIds)) {
        throw new ForbiddenException('Only admins and super admins can assign users to tasks');
      }
      assigneeResolution.hasAssigneeUpdate = false;
      delete updateFields.assigned_to;
      delete updateFields.assigned_user_ids;
      delete updateFields.assignedUserIds;
      delete updateFields.assignedUsers;
      delete updateFields.userId;
      delete updateFields.assignedTo;
      delete updateFields.assignee;
    } else if (assigneeResolution.hasAssigneeUpdate) {
      updateFields.assigned_to = assigneeResolution.assignedTo;
      updateFields.assigned_user_ids = assigneeResolution.assignedUserIds;
      delete updateFields.assignedUserIds;
      delete updateFields.assignedUsers;
      delete updateFields.userId;
      delete updateFields.assignedTo;
      delete updateFields.assignee;
    }
    if (safeDto.milestoneId !== undefined) {
      updateFields.milestone_id = safeDto.milestoneId;
      delete updateFields.milestoneId;
    }
    if (safeDto.milestoneName !== undefined) {
      updateFields.milestone_name = safeDto.milestoneName;
      delete updateFields.milestoneName;
    }
    if (safeDto.dueDate !== undefined) {
      updateFields.due_date = safeDto.dueDate ? new Date(safeDto.dueDate) : null;
      delete updateFields.dueDate;
    }

    // Support thumb progress slider / stepper
    if (safeDto.progress_pct !== undefined) {
      const pct = Math.max(0, Math.min(100, Number(safeDto.progress_pct)));
      updateFields.progress_pct = pct;
      if (pct === 100 && safeDto.status === undefined) {
        updateFields.status = TaskStatus.COMPLETED;
      } else if (pct < 100 && existing.status === TaskStatus.COMPLETED && safeDto.status === undefined) {
        updateFields.status = TaskStatus.IN_PROGRESS;
      }
    }
    if (safeDto.target_qty !== undefined) {
      updateFields.target_qty = Number(safeDto.target_qty);
    }
    if (safeDto.completed_qty !== undefined) {
      updateFields.completed_qty = Number(safeDto.completed_qty);
    }
    if (safeDto.unit !== undefined) {
      updateFields.unit = safeDto.unit;
    }
    if (safeDto.prerequisite_task_id !== undefined || safeDto.prerequisiteTaskId !== undefined) {
      updateFields.prerequisite_task_id = safeDto.prerequisite_task_id ?? safeDto.prerequisiteTaskId;
      delete updateFields.prerequisiteTaskId;
    }
    if (safeDto.blocker_category !== undefined) {
      updateFields.blocker_category = safeDto.blocker_category;
    }

    // Natively intercept completion bounds locking the Time securely
    if (updateFields.status === 'completed' || safeDto.status === 'completed') {
      updateFields.completed_at = new Date();
      if (userId) {
        updateFields.completed_by = userId;
      }
    } else if (
      (updateFields.status === 'todo' || updateFields.status === 'in_progress') ||
      (safeDto.status === 'todo' || safeDto.status === 'in_progress')
    ) {
      updateFields.completed_at = null;
      updateFields.completed_by = null;
    }

    const updatedTask = await this.tasksRepository
      .findOneAndUpdate(
        buildIdFilter(id),
        { $set: updateFields },
        { returnDocument: 'after' },
      )
      .lean()
      .exec();

    if (!updatedTask) throw new NotFoundException('Task not found');

    if (safeDto.title !== undefined || safeDto.description !== undefined) {
      this.translateTaskAndSave(id, safeDto.title, safeDto.description);
    }

    const [populated] = await this.populateTasks([updatedTask]);

    // Notify any newly assigned user(s)
    if (assigneeResolution.hasAssigneeUpdate) {
      const currentAssigneeIds = this.collectTaskAssigneeIds(updatedTask);
      const newlyAssignedIds = currentAssigneeIds.filter(
        uid => !previousAssigneeIds.has(uid),
      );
      if (newlyAssignedIds.length > 0) {
        await this.notifyAssignedUsers(populated, newlyAssignedIds, userId);
      }
    }

    if (safeDto.status === 'completed' && userId) {
      const taskTitle = populated.title || 'Untitled Task';
      const actorName =
        populated?.completedBy?.name || (await this.resolveActorName(userId)) || 'A team member';
      const { projectName, phrase } = this.buildTaskLocationPhrase(populated);
      const milestonePart = populated.milestone_name ? ` (${populated.milestone_name})` : '';

      this.notificationsService.sendNotification(
        `Task Completed: ${taskTitle}`,
        `"${taskTitle}" was marked completed by ${actorName}${phrase}${milestonePart}.`,
        ['super_admin', 'admin', 'site_manager', 'viewer'],
        userId,
        {
          route: `/projects/${populated.project_id || ''}`,
          taskId: populated.id,
          projectId: populated.project_id || '',
          projectName,
          type: 'task_completed',
          actorName,
        },
        populated.project_id,
      );
    }

    // Structured Blocker Push Alert
    const hasBlocker =
      (updateTaskDto.blocker_category || existing.blocker_category) &&
      (updateTaskDto.needs_follow_up === true || (existing.needs_follow_up && updateTaskDto.blocker_category));
    if (hasBlocker && userId) {
      const taskTitle = populated.title || existing.title || 'Untitled Task';
      const cat = (updateTaskDto.blocker_category || existing.blocker_category || 'blocker').toUpperCase();
      const actorName = (await this.resolveActorName(userId)) || 'Site staff';
      const { projectName, phrase } = this.buildTaskLocationPhrase(populated);
      const latestPendingNote = Array.isArray(populated.notes)
        ? populated.notes.find((n: any) => n?.follow_up_status === 'pending' && n?.content)
        : null;
      const blockerDetail = String(
        updateTaskDto.blocker_note ||
          updateTaskDto.follow_up_note ||
          latestPendingNote?.content ||
          '',
      ).trim();

      this.notificationsService.sendNotification(
        `🚨 Site Blocker Alert: ${taskTitle}${projectName ? ` (${projectName})` : ''}`,
        `[${cat}] ${actorName} reported a blocker on "${taskTitle}"${phrase}${blockerDetail ? `: "${blockerDetail}"` : '. Immediate review needed.'}`,
        ['super_admin', 'admin'],
        userId,
        {
          route: `/projects/${populated.project_id || existing.project_id}`,
          taskId: id,
          projectId: populated.project_id || existing.project_id || '',
          projectName,
          type: 'task_blocker',
          priority: 'critical',
          actorName,
        },
        populated.project_id || existing.project_id,
      );
    }

    return populated;
  }

  async copyTasks(taskIds: string[], targetFlatId: string, projectId: string, userId?: string): Promise<Task[]> {
    const sourceTasks = await this.tasksRepository
      .find({
        ...buildIdsFilter(taskIds),
        project_id: projectId,
      })
      .lean()
      .exec();

    if (!sourceTasks.length) throw new NotFoundException('No source tasks found');

    const newTasks: any[] = [];
    for (const source of sourceTasks) {
      newTasks.push({
        id: randomUUID(),
        title: source.title,
        description: null,
        title_translations: source.title_translations || {},
        description_translations: {},
        status: TaskStatus.TODO,
        project_id: projectId,
        flat_id: targetFlatId,
        assigned_to: null,
        created_by: userId || null,
        completed_by: null,
        completed_at: null,
      });
    }

    const savedTasks = await this.tasksRepository.insertMany(newTasks);
    return this.populateTasks(savedTasks);
  }

  async remove(id: string): Promise<void> {
    const result = await this.tasksRepository.findOneAndDelete(buildIdFilter(id)).exec();
    if (!result) throw new NotFoundException('Task not found');
    const deletedId = (result as any).id || (result as any)._id?.toString();
    const attachmentTaskIds = Array.from(new Set([id, deletedId].filter(Boolean)));
    if (attachmentTaskIds.length > 0) {
      await this.attachmentsRepository.deleteMany({ task_id: { $in: attachmentTaskIds } }).exec();
    }
  }

  async batchRemove(taskIds: string[]): Promise<{ deletedCount: number }> {
    const cleanIds = Array.from(
      new Set(
        (Array.isArray(taskIds) ? taskIds : [])
          .map(id => String(id || '').trim())
          .filter(Boolean),
      ),
    );
    if (!cleanIds.length) {
      return { deletedCount: 0 };
    }

    const existingTasks = await this.tasksRepository
      .find(buildIdsFilter(cleanIds))
      .select('id _id')
      .lean()
      .exec();

    const attachmentTaskIds = Array.from(
      new Set(
        existingTasks
          .flatMap((t: any) => [
            t.id ? String(t.id) : '',
            t._id ? String(t._id) : '',
          ])
          .filter(Boolean)
          .concat(cleanIds),
      ),
    );

    const res = await this.tasksRepository.deleteMany(buildIdsFilter(cleanIds)).exec();
    if (attachmentTaskIds.length > 0) {
      await this.attachmentsRepository.deleteMany({ task_id: { $in: attachmentTaskIds } }).exec();
    }

    return { deletedCount: res?.deletedCount ?? 0 };
  }

  // ── Subtasks Management ──

  async addSubtask(taskId: string, title: string, userId?: string): Promise<Task> {
    const task = await this.tasksRepository.findOne(buildIdFilter(taskId));
    if (!task) throw new NotFoundException('Task not found');

    const newSubtask = {
      id: randomUUID(),
      title: (title || '').trim(),
      status: TaskStatus.TODO,
      order: (task.subtasks?.length || 0) + 1,
      completed_by: null,
      completed_at: null,
    };

    task.subtasks = [...(task.subtasks || []), newSubtask];
    const saved = await task.save();
    const [populated] = await this.populateTasks([saved.toObject()]);
    return populated;
  }

  async updateSubtask(taskId: string, subtaskId: string, updates: any, userId?: string, userRole?: string): Promise<Task> {
    const task = await this.tasksRepository.findOne(buildIdFilter(taskId));
    if (!task) throw new NotFoundException('Task not found');

    if (userRole === 'viewer') {
      const isAssigned =
        (userId && task.assigned_to === userId) ||
        (userId && Array.isArray(task.assigned_user_ids) && task.assigned_user_ids.includes(userId));
      if (!isAssigned) {
        throw new ForbiddenException('You can only update subtasks for tasks assigned to you');
      }
    }

    const subtasks = [...(task.subtasks || [])];
    const index = subtasks.findIndex((st: any) => st.id === subtaskId);
    if (index === -1) throw new NotFoundException('Subtask not found');

    const current = subtasks[index];
    const newStatus = updates.status !== undefined ? updates.status : current.status;
    const isNowCompleted = newStatus === TaskStatus.COMPLETED || newStatus === 'completed';

    subtasks[index] = {
      ...current,
      ...(updates.title !== undefined ? { title: updates.title } : {}),
      status: newStatus,
      completed_by: isNowCompleted ? (userId || current.completed_by || null) : null,
      completed_at: isNowCompleted ? (current.completed_at || new Date()) : null,
    };

    task.subtasks = subtasks;
    const saved = await task.save();
    const [populated] = await this.populateTasks([saved.toObject()]);
    return populated;
  }

  async removeSubtask(taskId: string, subtaskId: string): Promise<Task> {
    const task = await this.tasksRepository.findOne(buildIdFilter(taskId));
    if (!task) throw new NotFoundException('Task not found');

    task.subtasks = (task.subtasks || []).filter((st: any) => st.id !== subtaskId);
    const saved = await task.save();
    const [populated] = await this.populateTasks([saved.toObject()]);
    return populated;
  }

  // ── Structured Notes & Follow-up Lifecycle ──

  async addNote(
    taskId: string,
    data: { content: string; needs_follow_up?: boolean; blocker_category?: string },
    user: { id: string; name?: string; role?: string },
  ): Promise<Task> {
    const task = await this.tasksRepository.findOne(buildIdFilter(taskId));
    if (!task) throw new NotFoundException('Task not found');

    const needsFollowUp = !!data.needs_follow_up;
    if (data.blocker_category) {
      task.blocker_category = data.blocker_category;
    }

    const newNote: any = {
      id: randomUUID(),
      author_id: user.id,
      author_name: user.name || 'Site User',
      author_role: user.role || 'site_manager',
      content: (data.content || '').trim(),
      created_at: new Date(),
      needs_follow_up: needsFollowUp,
      follow_up_status: (needsFollowUp ? 'pending' : 'resolved') as 'pending' | 'followed_up' | 'resolved',
      followed_up_by: null,
      followed_up_name: null,
      followed_up_at: null,
      follow_up_note: null,
    };

    const notes = [newNote, ...(task.notes || [])];
    task.notes = notes;
    task.needs_follow_up = notes.some((n: any) => n.follow_up_status === 'pending');

    const saved = await task.save();
    const [populated] = await this.populateTasks([saved.toObject()]);

    if (needsFollowUp && (data.blocker_category || task.blocker_category)) {
      const cat = (data.blocker_category || task.blocker_category || 'blocker').toUpperCase();
      const actorName = user.name?.trim() || 'Site staff';
      const { projectName, phrase } = this.buildTaskLocationPhrase(populated);
      const noteText = (data.content || '').trim();

      this.notificationsService.sendNotification(
        `🚨 Site Blocker Alert: ${task.title}${projectName ? ` (${projectName})` : ''}`,
        `[${cat}] ${actorName} reported a blocker on "${task.title}"${phrase}: "${noteText || 'Immediate blocker reported on site.'}"`,
        ['super_admin', 'admin'],
        user.id,
        {
          route: `/projects/${task.project_id}`,
          taskId: task.id,
          projectId: task.project_id || '',
          projectName,
          type: 'task_blocker',
          priority: 'critical',
          actorName,
        },
        task.project_id,
      );
    }

    return populated;
  }

  async resolveNote(
    taskId: string,
    noteId: string,
    data: { follow_up_note?: string },
    user: { id: string; name?: string },
  ): Promise<Task> {
    const task = await this.tasksRepository.findOne(buildIdFilter(taskId));
    if (!task) throw new NotFoundException('Task not found');

    const notes = [...(task.notes || [])];
    const index = notes.findIndex((n: any) => n.id === noteId);
    if (index === -1) throw new NotFoundException('Note not found');

    notes[index] = {
      ...notes[index],
      follow_up_status: 'resolved',
      followed_up_by: user.id,
      followed_up_name: user.name || 'Site Staff',
      followed_up_at: new Date(),
      follow_up_note: data.follow_up_note || 'Resolved',
    };

    task.notes = notes;
    task.needs_follow_up = notes.some((n: any) => n.follow_up_status === 'pending');

    const saved = await task.save();
    const [populated] = await this.populateTasks([saved.toObject()]);
    return populated;
  }

  async batchCreateTasks(tasksDto: any[], userId?: string, userRole?: string): Promise<Task[]> {
    if (!tasksDto || !tasksDto.length) return [];

    const canAssign = !userRole || this.isAdminRole(userRole);
    const newDocs: any[] = [];
    for (const item of tasksDto) {
      const taskId = randomUUID();
      const rawSubtasks = Array.isArray(item.subtasks) ? item.subtasks : [];
      const subtasks = rawSubtasks.map((st: any, idx: number) => ({
        id: st.id || randomUUID(),
        title: typeof st === 'string' ? st : (st.title || ''),
        status: st.status || TaskStatus.TODO,
        order: st.order !== undefined ? st.order : idx + 1,
        completed_by: null,
        completed_at: null,
      }));

      const resolved = this.resolveAssigneesFromDto(item);
      if (!canAssign && (resolved.assignedTo || resolved.assignedUserIds.length > 0)) {
        throw new ForbiddenException('Only admins and super admins can assign users to tasks');
      }
      const assignedTo = canAssign ? resolved.assignedTo : null;
      const assignedUserIds = canAssign ? resolved.assignedUserIds : [];

      newDocs.push({
        id: taskId,
        title: item.title,
        description: item.description || null,
        status: item.status || TaskStatus.TODO,
        due_date: item.dueDate || item.due_date || null,
        project_id: item.projectId || item.project_id,
        flat_id: item.flatId || item.flat_id || null,
        assigned_to: assignedTo,
        assigned_user_ids: assignedUserIds,
        created_by: userId || null,
        completed_by: null,
        completed_at: null,
        milestone_id: item.milestoneId || item.milestone_id || null,
        milestone_name: item.milestoneName || item.milestone_name || null,
        priority: item.priority || 'medium',
        area_type: item.areaType || item.area_type || (item.flatId ? 'flat' : 'project'),
        area_name: item.areaName || item.area_name || null,
        subtasks,
        notes: [],
        needs_follow_up: false,
        title_translations: {},
        description_translations: {},
      });
    }

    const inserted = await this.tasksRepository.insertMany(newDocs);
    const populatedTasks = await this.populateTasks(inserted);

    for (const popTask of populatedTasks) {
      const assignees = this.collectTaskAssigneeIds(popTask);
      if (assignees.length > 0) {
        await this.notifyAssignedUsers(
          popTask,
          assignees,
          userId,
          popTask?.createdBy?.name || null,
        );
      }
    }

    return populatedTasks;
  }

  // ── Task Attachments ──

  async addAttachment(
    taskId: string,
    data: any,
    userId?: string,
    userRole?: string,
  ): Promise<TaskAttachment> {
    const task = await this.tasksRepository.findOne(buildIdFilter(taskId)).lean().exec();
    if (!task) throw new NotFoundException('Task not found');

    const syncId = data.client_sync_id || data.clientSyncId;
    if (syncId) {
      const existing = await this.attachmentsRepository.findOne({ client_sync_id: syncId }).exec();
      if (existing) {
        return toCleanObject<TaskAttachment>(existing);
      }
    }

    const fileType = data.fileType || data.file_type || 'document';

    // Enforce daily_media_limit for site_manager role if image
    if (userRole === 'site_manager' && fileType === 'image') {
      const project = await this.projectsRepository.findOne(buildIdFilter(task.project_id)).exec();
      const limit = project?.daily_media_limit ?? 5;
      if (limit > 0) {
        const startOfDay = new Date();
        startOfDay.setHours(0, 0, 0, 0);
        const todayCount = await this.attachmentsRepository.countDocuments({
          file_type: 'image',
          task_id: taskId,
          created_at: { $gte: startOfDay },
        }).exec();

        if (todayCount >= limit) {
          throw new ForbiddenException({
            code: 'DAILY_MEDIA_LIMIT_EXCEEDED',
            message: `Daily media upload limit of ${limit} photos reached for today on this site.`,
          });
        }
      }
    }

    const attachmentId = randomUUID();
    const attachment = new this.attachmentsRepository({
      id: attachmentId,
      url: data.url,
      storage_provider: data.storageProvider || data.storage_provider || 'external',
      display_name: data.displayName || data.display_name || data.originalName || data.original_name || 'attachment',
      original_name: data.originalName || data.original_name || 'attachment',
      file_type: fileType,
      mime_type: data.mimeType || data.mime_type || null,
      file_size: data.fileSize || data.file_size || null,
      file_data: null,
      task_id: taskId,
      uploaded_by: userId || null,
      stage: data.stage || 'general',
      voice_note_url: data.voiceNoteUrl || data.voice_note_url || null,
      ai_tags: data.aiTags || data.ai_tags || [],
      ai_quality_notes: data.aiQualityNotes || data.ai_quality_notes || null,
      gps_lat: data.gpsLat || data.gps_lat || null,
      gps_lng: data.gpsLng || data.gps_lng || null,
      off_site_logged: !!(data.offSiteLogged || data.off_site_logged),
      client_sync_id: syncId || null,
    });

    const saved = await attachment.save();
    return toCleanObject<TaskAttachment>(saved);
  }

  async addUploadedAttachment(
    taskId: string,
    file: any,
    displayName?: string,
    userId?: string,
    userRole?: string,
    stage?: string,
    clientSyncId?: string,
  ): Promise<TaskAttachment> {
    const task = await this.tasksRepository.findOne(buildIdFilter(taskId)).lean().exec();
    if (!task) throw new NotFoundException('Task not found');
    if (!file?.buffer?.length) {
      throw new NotFoundException('Attachment file is missing');
    }

    if (clientSyncId) {
      const existing = await this.attachmentsRepository.findOne({ client_sync_id: clientSyncId }).exec();
      if (existing) {
        return toCleanObject<TaskAttachment>(existing);
      }
    }

    const fileType = this.classifyAttachmentType(file.originalname, file.mimetype);

    // Enforce daily_media_limit for site_manager role if image
    if (userRole === 'site_manager' && fileType === 'image') {
      const project = await this.projectsRepository.findOne(buildIdFilter(task.project_id)).exec();
      const limit = project?.daily_media_limit ?? 5;
      if (limit > 0) {
        const startOfDay = new Date();
        startOfDay.setHours(0, 0, 0, 0);
        const todayCount = await this.attachmentsRepository.countDocuments({
          file_type: 'image',
          task_id: taskId,
          created_at: { $gte: startOfDay },
        }).exec();

        if (todayCount >= limit) {
          throw new ForbiddenException({
            code: 'DAILY_MEDIA_LIMIT_EXCEEDED',
            message: `Daily media upload limit of ${limit} photos reached for today on this site.`,
          });
        }
      }
    }

    const attachmentId = randomUUID();
    const attachment = new this.attachmentsRepository({
      id: attachmentId,
      url: '',
      storage_provider: 'database',
      display_name: displayName?.trim() || file.originalname,
      original_name: file.originalname,
      file_type: fileType,
      mime_type: file.mimetype || null,
      file_size: file.size || null,
      file_data: file.buffer,
      task_id: taskId,
      uploaded_by: userId || null,
      stage: stage || 'general',
      client_sync_id: clientSyncId || null,
    });

    const saved = await attachment.save();
    const updated = await this.attachmentsRepository
      .findOneAndUpdate(
        buildIdFilter(attachmentId),
        { $set: { url: `/tasks/attachments/${saved.id}/file` } },
        { returnDocument: 'after' },
      )
      .lean()
      .exec();

    // ── Agent 3: Visual Progress & Quality Tagger ──
    if (fileType === 'image' && file.buffer) {
      this.tagAttachmentVisualProgress(attachmentId, file.buffer, file.mimetype || 'image/jpeg')
        .catch(err => this.logger.warn(`Visual tagger background error on attachment ${attachmentId}: ${err.message}`));
    }

    return toCleanObject<TaskAttachment>(updated || saved);
  }

  async getAttachments(taskId: string): Promise<TaskAttachment[]> {
    const attachments = await this.attachmentsRepository
      .find({ task_id: taskId })
      .sort({ created_at: -1 })
      .lean()
      .exec();

    if (!attachments.length) return [];

    const userIds = attachments.map(a => a.uploaded_by).filter(Boolean);
    const users = await this.usersRepository
      .find(buildIdsFilter(userIds))
      .select('id name phone email')
      .lean()
      .exec();

    const userMap = new Map<string, any>();
    for (const u of users) {
      const cleanU = toCleanObject(u);
      userMap.set(cleanU.id, cleanU);
      if (u._id) userMap.set(u._id.toString(), cleanU);
    }

    return attachments.map(a => {
      const cleanA = toCleanObject<any>(a);
      cleanA.uploadedBy = userMap.get(a.uploaded_by) || null;
      return cleanA;
    });
  }

  async renameAttachment(attachmentId: string, displayName: string): Promise<TaskAttachment> {
    const updated = await this.attachmentsRepository
      .findOneAndUpdate(
        buildIdFilter(attachmentId),
        { $set: { display_name: displayName } },
        { returnDocument: 'after' },
      )
      .lean()
      .exec();

    if (!updated) throw new NotFoundException('Attachment not found');
    return toCleanObject<TaskAttachment>(updated);
  }

  async getAttachmentFile(attachmentId: string): Promise<TaskAttachment> {
    const attachment = await this.attachmentsRepository
      .findOne(buildIdFilter(attachmentId))
      .select('+file_data')
      .lean()
      .exec();

    if (!attachment) {
      throw new NotFoundException('Attachment not found');
    }

    if (attachment.storage_provider !== 'database' || !attachment.file_data) {
      throw new NotFoundException('Attachment file not stored on server');
    }

    return toCleanObject<TaskAttachment>(attachment);
  }

  async removeAttachment(attachmentId: string): Promise<void> {
    const result = await this.attachmentsRepository
      .findOneAndDelete(buildIdFilter(attachmentId))
      .exec();
    if (!result) throw new NotFoundException('Attachment not found');
  }

  // ── Agent 3: Async Visual Progress & Quality Tagger ──

  async tagAttachmentVisualProgress(attachmentId: string, imageBuffer: Buffer, mimeType: string): Promise<void> {
    const apiKey = process.env.GEMINI_API_KEY;
    if (!apiKey) return;

    try {
      const base64Data = imageBuffer.toString('base64');
      const systemPrompt = `You are an expert civil construction site inspection engineer. Inspect this construction site photo.
Classify all visible construction trades and activities from:
['shuttering', 'rebar', 'dhalai', 'gathuni', 'plaster', 'putty', 'tiles', 'electrical', 'plumbing', 'excavation', 'finishing']
Generate:
- tags: string array of matching trade tags
- quality_notes: 1-sentence engineering observation regarding workmanship, safety, and defect inspection.

Return STRICTLY valid JSON:
{
  "tags": string[],
  "quality_notes": string
}`;

      const url = `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent?key=${apiKey}`;
      const response = await fetch(url, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          contents: [
            {
              role: 'user',
              parts: [
                { text: systemPrompt },
                {
                  inlineData: {
                    mimeType: mimeType || 'image/jpeg',
                    data: base64Data,
                  },
                },
              ],
            },
          ],
          generationConfig: {
            temperature: 0.1,
            responseMimeType: 'application/json',
          },
        }),
      });

      if (!response.ok) return;
      const resData = await response.json();
      const content = resData?.candidates?.[0]?.content?.parts?.[0]?.text;
      if (!content) return;

      const parsed = JSON.parse(content);
      if (parsed.tags || parsed.quality_notes) {
        await this.attachmentsRepository.findOneAndUpdate(
          buildIdFilter(attachmentId),
          {
            $set: {
              ai_tags: parsed.tags || [],
              ai_quality_notes: parsed.quality_notes || null,
            },
          },
        );
      }
    } catch (err: any) {
      this.logger.warn(`Visual tagger failed for attachment ${attachmentId}: ${err.message}`);
    }
  }
}
