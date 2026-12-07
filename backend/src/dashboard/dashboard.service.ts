import { Injectable } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model } from 'mongoose';

import { ProjectDocument, Project } from '../projects/entities/project.entity';
import { TaskDocument, Task, TaskStatus } from '../tasks/entities/task.entity';
import { MaterialRequestDocument, MaterialRequest, MaterialRequestStatus } from '../materials/entities/material-request.entity';
import { MilestoneDocument, Milestone } from '../milestones/entities/milestone.entity';
import { AttendanceDocument, Attendance } from '../attendance/entities/attendance.entity';
import { UserDocument, User } from '../users/entities/user.entity';
import { toCleanObject, toCleanObjects } from '../common/mongo-id.util';

export interface ProjectCardData {
  project_id: string;
  project_name: string;
  location: string;
  accent_color: string;
  status: string;
  health_status: 'healthy' | 'at_risk' | 'critical';
  urgency_score: number;
  overdue_tasks_count: number;
  open_blockers_count: number;
  pending_pos_count: number;
  today_crew_total: number;
  total_tasks: number;
  completed_tasks: number;
  completion_percentage: number;
  completion_pct?: number;
  overdue_tasks?: number;
  open_blockers?: number;
  workers_today?: number;
}

export interface ApprovalInboxItem {
  id: string;
  type: 'material_request' | 'task_blocker';
  project_id: string;
  project_name: string;
  accent_color: string;
  title: string;
  subtitle: string;
  urgency: string;
  created_at: Date;
  data: any;
}

export interface MilestoneCalendarItem {
  id: string;
  project_id: string;
  project_name: string;
  accent_color: string;
  title: string;
  status: string;
  start_date: Date | null;
  target_date: Date | null;
  has_collision: boolean;
  order: number;
}

export interface ControlTowerResponse {
  summary: {
    total_active_sites: number;
    active_projects?: number;
    critical_sites_count: number;
    at_risk_sites_count: number;
    healthy_sites_count: number;
    pending_approvals_count: number;
    total_workers_today: number;
    today_workers_count?: number;
    avg_completion_pct?: number;
    avg_completion_percentage?: number;
  };
  projects: ProjectCardData[];
  approval_inbox: ApprovalInboxItem[];
  milestone_calendar: MilestoneCalendarItem[];
}

export interface ContractorRollupItem {
  contractor_name: string;
  total_workers: number;
  total_labourers: number;
  total_mistris: number;
  total_maati_kata: number;
  total_santras: number;
  records_count: number;
  sites_count: number;
  projects: { id: string; name: string; accent_color: string }[];
}

@Injectable()
export class DashboardService {
  constructor(
    @InjectModel(Project.name)
    private readonly projectsRepo: Model<ProjectDocument>,
    @InjectModel(Task.name)
    private readonly tasksRepo: Model<TaskDocument>,
    @InjectModel(MaterialRequest.name)
    private readonly requestsRepo: Model<MaterialRequestDocument>,
    @InjectModel(Milestone.name)
    private readonly milestonesRepo: Model<MilestoneDocument>,
    @InjectModel(Attendance.name)
    private readonly attendanceRepo: Model<AttendanceDocument>,
    @InjectModel(User.name)
    private readonly usersRepo: Model<UserDocument>,
  ) {}

  async getControlTowerData(): Promise<ControlTowerResponse> {
    const now = new Date();
    const startOfToday = new Date(now.getFullYear(), now.getMonth(), now.getDate());

    // 1. Fetch non-archived projects
    const activeProjects = await this.projectsRepo
      .find({ status: { $ne: 'archived' } })
      .sort({ created_at: -1 })
      .lean()
      .exec();

    const projectCards: ProjectCardData[] = [];
    const approvalInbox: ApprovalInboxItem[] = [];

    // Map for fast project name / accent lookup
    const projectMap = new Map<string, any>();
    for (const p of activeProjects) {
      const cleanP = toCleanObject<any>(p);
      projectMap.set(cleanP.id, cleanP);
      if (p._id) projectMap.set(p._id.toString(), cleanP);
    }

    // 2. Parallel processing per active project
    await Promise.all(
      activeProjects.map(async (rawProj) => {
        const proj = toCleanObject<any>(rawProj);
        const projId = proj.id;

        const overdueFilter: any = {
          project_id: projId,
          status: { $ne: TaskStatus.COMPLETED },
          due_date: { $lt: now, $ne: null },
        };
        const blockerFilter: any = {
          project_id: projId,
          status: { $ne: TaskStatus.COMPLETED },
          needs_follow_up: true,
        };
        const requestFilter: any = {
          project_id: projId,
          status: MaterialRequestStatus.PENDING,
        };

        const [
          overdueTasks,
          blockerTasks,
          allTasks,
          pendingRequests,
          todayAttendance,
        ] = await Promise.all([
          // Overdue tasks
          this.tasksRepo
            .find(overdueFilter)
            .lean()
            .exec(),

          // Open Blockers
          this.tasksRepo
            .find(blockerFilter)
            .lean()
            .exec(),

          // All tasks (for completion %)
          this.tasksRepo
            .find({ project_id: projId } as any)
            .select('status progress_pct subtasks')
            .lean()
            .exec(),

          // Pending material requests
          this.requestsRepo
            .find(requestFilter)
            .sort({ created_at: -1 })
            .lean()
            .exec(),

          // Today's attendance
          this.attendanceRepo
            .find({
              project_id: projId,
              date: { $gte: startOfToday },
            })
            .lean()
            .exec(),
        ]);

        // Today's Crew Total
        const todayCrewTotal = todayAttendance.reduce((sum, r) => {
          return (
            sum +
            (r.labourers_count || 0) +
            (r.mistris_count || 0) +
            (r.maati_kata_count || 0) +
            (r.santras_count || 0)
          );
        }, 0);

        // Completion % based on actual tasks and their status / progress
        const totalTasks = allTasks.length;
        let completedTasks = 0;
        let taskProgressSum = 0;
        for (const t of allTasks) {
          const isDone = t.status === 'completed' || (t.status as any) === TaskStatus.COMPLETED;
          if (isDone) {
            completedTasks++;
            taskProgressSum += 1.0;
          } else if (typeof t.progress_pct === 'number' && t.progress_pct > 0) {
            taskProgressSum += Math.min(1.0, Math.max(0, t.progress_pct / 100));
          } else if (Array.isArray(t.subtasks) && t.subtasks.length > 0) {
            const subDone = t.subtasks.filter(
              (st: any) => st.status === 'completed' || st.status === TaskStatus.COMPLETED,
            ).length;
            taskProgressSum += subDone / t.subtasks.length;
          } else if (t.status === 'in_progress' || (t.status as any) === TaskStatus.IN_PROGRESS) {
            taskProgressSum += 0.5;
          }
        }
        const completionPercentage = totalTasks > 0 ? Math.round((taskProgressSum / totalTasks) * 100) : 0;

        // Urgency Scoring Engine
        const overdueCount = overdueTasks.length;
        const blockerCount = blockerTasks.length;
        const pendingPoCount = pendingRequests.length;

        const urgencyScore =
          overdueCount * 10 +
          blockerCount * 15 +
          pendingPoCount * 5;

        let healthStatus: 'healthy' | 'at_risk' | 'critical' = 'healthy';
        if (urgencyScore >= 20) {
          healthStatus = 'critical';
        } else if (urgencyScore >= 10) {
          healthStatus = 'at_risk';
        }

        projectCards.push({
          project_id: projId,
          project_name: proj.name || 'Unnamed Project',
          location: proj.location || '',
          accent_color: proj.accent_color || '#1E3A8A',
          status: proj.status || 'active',
          health_status: healthStatus,
          urgency_score: urgencyScore,
          overdue_tasks_count: overdueCount,
          open_blockers_count: blockerCount,
          pending_pos_count: pendingPoCount,
          today_crew_total: todayCrewTotal,
          total_tasks: totalTasks,
          completed_tasks: completedTasks,
          completion_percentage: completionPercentage,
          completion_pct: completionPercentage,
          overdue_tasks: overdueCount,
          open_blockers: blockerCount,
          workers_today: todayCrewTotal,
        });

        // Add to Unified Approval Inbox
        // 1. Pending POs
        for (const req of pendingRequests) {
          const cleanReq = toCleanObject<any>(req);
          approvalInbox.push({
            id: cleanReq.id,
            type: 'material_request',
            project_id: projId,
            project_name: proj.name || 'Project',
            accent_color: proj.accent_color || '#1E3A8A',
            title: `${cleanReq.item_name} (${cleanReq.quantity} ${cleanReq.unit || 'units'})`,
            subtitle: cleanReq.notes || `Requisitioned by site staff`,
            urgency: cleanReq.urgency || 'medium',
            created_at: cleanReq.created_at || now,
            data: cleanReq,
          });
        }

        // 2. Task Blockers
        for (const task of blockerTasks) {
          const cleanTask = toCleanObject<any>(task);
          approvalInbox.push({
            id: cleanTask.id,
            type: 'task_blocker',
            project_id: projId,
            project_name: proj.name || 'Project',
            accent_color: proj.accent_color || '#1E3A8A',
            title: `Blocker: ${cleanTask.title}`,
            subtitle: cleanTask.blocker_category
              ? `Category: ${cleanTask.blocker_category}`
              : 'Requires executive follow-up',
            urgency: 'urgent',
            created_at: cleanTask.updated_at || cleanTask.created_at || now,
            data: cleanTask,
          });
        }
      }),
    );

    // Sort Project Cards: Highest Urgency Score First (#1)
    projectCards.sort((a, b) => b.urgency_score - a.urgency_score);

    // Sort Approval Inbox: Most recent first
    approvalInbox.sort(
      (a, b) => new Date(b.created_at).getTime() - new Date(a.created_at).getTime(),
    );

    // 3. Aggregate Master Milestone Calendar
    const activeProjectIds = activeProjects.map((p) => p.id || p._id?.toString());
    const rawMilestones = await this.milestonesRepo
      .find({ project_id: { $in: activeProjectIds } } as any)
      .sort({ target_date: 1, order: 1 })
      .lean()
      .exec();

    // Collision detection by date string (yyyy-mm-dd) across distinct projects
    const dateProjectMap = new Map<string, Set<string>>();
    for (const m of rawMilestones) {
      if (m.target_date) {
        const dStr = new Date(m.target_date).toISOString().split('T')[0];
        if (!dateProjectMap.has(dStr)) {
          dateProjectMap.set(dStr, new Set());
        }
        dateProjectMap.get(dStr)!.add(m.project_id);
      }
    }

    const milestoneCalendar: MilestoneCalendarItem[] = rawMilestones.map((rawM) => {
      const cleanM = toCleanObject<any>(rawM);
      const proj = projectMap.get(cleanM.project_id);
      let hasCollision = false;
      if (cleanM.target_date) {
        const dStr = new Date(cleanM.target_date).toISOString().split('T')[0];
        const projSet = dateProjectMap.get(dStr);
        if (projSet && projSet.size > 1) {
          hasCollision = true;
        }
      }

      return {
        id: cleanM.id,
        project_id: cleanM.project_id,
        project_name: proj?.name || 'Project',
        accent_color: proj?.accent_color || '#1E3A8A',
        title: cleanM.title,
        status: cleanM.status || 'pending',
        start_date: cleanM.start_date || null,
        target_date: cleanM.target_date || null,
        has_collision: hasCollision,
        order: cleanM.order ?? 0,
      };
    });

    // 4. Calculate Summary Metrics
    const totalWorkersToday = projectCards.reduce((sum, p) => sum + p.today_crew_total, 0);
    const criticalSitesCount = projectCards.filter((p) => p.health_status === 'critical').length;
    const atRiskSitesCount = projectCards.filter((p) => p.health_status === 'at_risk').length;
    const healthySitesCount = projectCards.filter((p) => p.health_status === 'healthy').length;
    const avgCompletion = projectCards.length > 0
      ? Math.round(projectCards.reduce((sum, p) => sum + p.completion_percentage, 0) / projectCards.length)
      : 0;

    return {
      summary: {
        total_active_sites: projectCards.length,
        active_projects: projectCards.length,
        critical_sites_count: criticalSitesCount,
        at_risk_sites_count: atRiskSitesCount,
        healthy_sites_count: healthySitesCount,
        pending_approvals_count: approvalInbox.length,
        total_workers_today: totalWorkersToday,
        today_workers_count: totalWorkersToday,
        avg_completion_pct: avgCompletion,
        avg_completion_percentage: avgCompletion,
      },
      projects: projectCards,
      approval_inbox: approvalInbox,
      milestone_calendar: milestoneCalendar,
    };
  }

  async getContractorRollup(query?: {
    range?: string;
    startDate?: string;
    endDate?: string;
  }): Promise<ContractorRollupItem[]> {
    const filter: any = {};

    if (query?.range && query.range !== 'all') {
      if (query.range === 'custom' && query.startDate && query.endDate) {
        filter.date = { $gte: new Date(query.startDate), $lte: new Date(query.endDate) };
      } else {
        const now = new Date();
        const ms = now.getTime();
        if (query.range === 'daily' || query.range === 'today') {
          const startOfToday = new Date(now.getFullYear(), now.getMonth(), now.getDate());
          filter.date = { $gte: startOfToday };
        } else if (query.range === 'weekly') {
          filter.date = { $gte: new Date(ms - 7 * 24 * 60 * 60 * 1000) };
        } else if (query.range === 'monthly') {
          filter.date = { $gte: new Date(ms - 30 * 24 * 60 * 60 * 1000) };
        }
      }
    }

    const [records, projects] = await Promise.all([
      this.attendanceRepo.find(filter).lean().exec(),
      this.projectsRepo.find().select('id name accent_color').lean().exec(),
    ]);

    const projectMap = new Map<string, { id: string; name: string; accent_color: string }>();
    for (const p of projects) {
      const cleanP = toCleanObject<any>(p);
      projectMap.set(cleanP.id, {
        id: cleanP.id,
        name: cleanP.name || 'Project',
        accent_color: cleanP.accent_color || '#1E3A8A',
      });
      if (p._id) {
        projectMap.set(p._id.toString(), {
          id: cleanP.id,
          name: cleanP.name || 'Project',
          accent_color: cleanP.accent_color || '#1E3A8A',
        });
      }
    }

    // Group by contractor_name
    const contractorMap = new Map<string, {
      totalLabourers: number;
      totalMistris: number;
      totalMaatiKata: number;
      totalSantras: number;
      recordsCount: number;
      siteIds: Set<string>;
    }>();

    for (const r of records) {
      const contractorName = (r.contractor_name || 'Direct / General').trim();
      let entry = contractorMap.get(contractorName);
      if (!entry) {
        entry = {
          totalLabourers: 0,
          totalMistris: 0,
          totalMaatiKata: 0,
          totalSantras: 0,
          recordsCount: 0,
          siteIds: new Set<string>(),
        };
        contractorMap.set(contractorName, entry);
      }

      entry.totalLabourers += r.labourers_count || 0;
      entry.totalMistris += r.mistris_count || 0;
      entry.totalMaatiKata += r.maati_kata_count || 0;
      entry.totalSantras += r.santras_count || 0;
      entry.recordsCount += 1;
      if (r.project_id) {
        entry.siteIds.add(r.project_id);
      }
    }

    const result: ContractorRollupItem[] = [];
    for (const [name, stats] of contractorMap.entries()) {
      const totalWorkers =
        stats.totalLabourers + stats.totalMistris + stats.totalMaatiKata + stats.totalSantras;

      const projectList: { id: string; name: string; accent_color: string }[] = [];
      for (const sId of stats.siteIds) {
        const p = projectMap.get(sId);
        if (p) projectList.push(p);
      }

      result.push({
        contractor_name: name,
        total_workers: totalWorkers,
        total_labourers: stats.totalLabourers,
        total_mistris: stats.totalMistris,
        total_maati_kata: stats.totalMaatiKata,
        total_santras: stats.totalSantras,
        records_count: stats.recordsCount,
        sites_count: stats.siteIds.size,
        projects: projectList,
      });
    }

    // Sort descending by total workers
    result.sort((a, b) => b.total_workers - a.total_workers);
    return result;
  }
}
