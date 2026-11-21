import { Injectable } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model } from 'mongoose';

import { ProjectDocument, Project } from '../projects/entities/project.entity';
import { TaskDocument, Task, TaskStatus } from '../tasks/entities/task.entity';
import { SiteInventoryDocument, SiteInventory } from '../materials/entities/site-inventory.entity';
import { MaterialRequestDocument, MaterialRequest, MaterialRequestStatus } from '../materials/entities/material-request.entity';
import { MaterialInvoiceDocument, MaterialInvoice } from '../materials/entities/material-invoice.entity';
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
  red_stock_count: number;
  amber_stock_count: number;
  pending_pos_count: number;
  flagged_invoices_count: number;
  today_crew_total: number;
  total_tasks: number;
  completed_tasks: number;
  completion_percentage: number;
}

export interface ApprovalInboxItem {
  id: string;
  type: 'material_request' | 'invoice_mismatch' | 'task_blocker';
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
    critical_sites_count: number;
    at_risk_sites_count: number;
    healthy_sites_count: number;
    pending_approvals_count: number;
    total_workers_today: number;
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
    @InjectModel(SiteInventory.name)
    private readonly siteInventoryRepo: Model<SiteInventoryDocument>,
    @InjectModel(MaterialRequest.name)
    private readonly requestsRepo: Model<MaterialRequestDocument>,
    @InjectModel(MaterialInvoice.name)
    private readonly invoicesRepo: Model<MaterialInvoiceDocument>,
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
        const invoiceFilter: any = {
          project_id: projId,
          $or: [
            { ocr_status: 'mismatch_flagged' },
            { payment_status: 'disputed' },
            { qty_damaged: { $gt: 0 } },
          ],
        };

        const [
          overdueTasks,
          blockerTasks,
          allTasks,
          siteStock,
          pendingRequests,
          flaggedInvoices,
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
            .select('status')
            .lean()
            .exec(),

          // Site stock
          this.siteInventoryRepo
            .find({ project_id: projId } as any)
            .lean()
            .exec(),

          // Pending material requests
          this.requestsRepo
            .find(requestFilter)
            .sort({ created_at: -1 })
            .lean()
            .exec(),

          // Flagged invoices
          this.invoicesRepo
            .find(invoiceFilter)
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

        // Calculate Stock Traffic Lights
        let redStockCount = 0;
        let amberStockCount = 0;
        for (const item of siteStock) {
          const qty = item.current_qty ?? 0;
          const threshold = item.low_stock_threshold ?? 10;
          if (qty <= 0) {
            redStockCount++;
          } else if (qty <= threshold) {
            amberStockCount++;
          }
        }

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

        // Completion %
        const totalTasks = allTasks.length;
        const completedTasks = allTasks.filter((t) => t.status === 'completed').length;
        const completionPercentage = totalTasks > 0 ? Math.round((completedTasks / totalTasks) * 100) : 0;

        // Urgency Scoring Engine
        const overdueCount = overdueTasks.length;
        const blockerCount = blockerTasks.length;
        const pendingPoCount = pendingRequests.length;
        const mismatchCount = flaggedInvoices.length;

        const urgencyScore =
          overdueCount * 10 +
          blockerCount * 15 +
          redStockCount * 10 +
          amberStockCount * 4 +
          pendingPoCount * 5 +
          mismatchCount * 8;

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
          red_stock_count: redStockCount,
          amber_stock_count: amberStockCount,
          pending_pos_count: pendingPoCount,
          flagged_invoices_count: mismatchCount,
          today_crew_total: todayCrewTotal,
          total_tasks: totalTasks,
          completed_tasks: completedTasks,
          completion_percentage: completionPercentage,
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

        // 2. Flagged Invoices
        for (const inv of flaggedInvoices) {
          const cleanInv = toCleanObject<any>(inv);
          approvalInbox.push({
            id: cleanInv.id,
            type: 'invoice_mismatch',
            project_id: projId,
            project_name: proj.name || 'Project',
            accent_color: proj.accent_color || '#1E3A8A',
            title: `Challan / Invoice: ${cleanInv.invoice_no || cleanInv.id}`,
            subtitle: cleanInv.qty_damaged > 0
              ? `Damaged: ${cleanInv.qty_damaged} items • Good: ${cleanInv.qty_received}`
              : `Flagged for verification • ${cleanInv.payment_status}`,
            urgency: 'high',
            created_at: cleanInv.received_at || cleanInv.created_at || now,
            data: cleanInv,
          });
        }

        // 3. Task Blockers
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

    return {
      summary: {
        total_active_sites: projectCards.length,
        critical_sites_count: criticalSitesCount,
        at_risk_sites_count: atRiskSitesCount,
        healthy_sites_count: healthySitesCount,
        pending_approvals_count: approvalInbox.length,
        total_workers_today: totalWorkersToday,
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
