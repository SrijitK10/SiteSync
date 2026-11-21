import { Injectable, Logger, OnModuleInit, OnModuleDestroy } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model } from 'mongoose';
import { ConfigService } from '@nestjs/config';

import { DailyDigest, DailyDigestDocument } from './entities/daily-digest.entity';
import { Project, ProjectDocument } from '../projects/entities/project.entity';
import { Task, TaskDocument, TaskStatus } from '../tasks/entities/task.entity';
import { Attendance, AttendanceDocument } from '../attendance/entities/attendance.entity';
import { TaskAttachment, TaskAttachmentDocument } from '../tasks/entities/task-attachment.entity';
import { ProjectImage, ProjectImageDocument } from '../projects/entities/project-image.entity';
import { SiteInventory, SiteInventoryDocument } from '../materials/entities/site-inventory.entity';
import { MaterialRequest, MaterialRequestDocument, MaterialRequestStatus } from '../materials/entities/material-request.entity';
import { MaterialInvoice, MaterialInvoiceDocument, InvoiceOcrStatus } from '../materials/entities/material-invoice.entity';
import { NotificationsService } from './notifications.service';
import { toCleanObject } from '../common/mongo-id.util';

@Injectable()
export class DailyDigestService implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(DailyDigestService.name);
  private timerHandle: NodeJS.Timeout | null = null;

  constructor(
    @InjectModel(DailyDigest.name)
    private readonly digestRepo: Model<DailyDigestDocument>,
    @InjectModel(Project.name)
    private readonly projectRepo: Model<ProjectDocument>,
    @InjectModel(Task.name)
    private readonly taskRepo: Model<TaskDocument>,
    @InjectModel(Attendance.name)
    private readonly attendanceRepo: Model<AttendanceDocument>,
    @InjectModel(TaskAttachment.name)
    private readonly attachmentRepo: Model<TaskAttachmentDocument>,
    @InjectModel(ProjectImage.name)
    private readonly projectImageRepo: Model<ProjectImageDocument>,
    @InjectModel(SiteInventory.name)
    private readonly inventoryRepo: Model<SiteInventoryDocument>,
    @InjectModel(MaterialRequest.name)
    private readonly requestRepo: Model<MaterialRequestDocument>,
    @InjectModel(MaterialInvoice.name)
    private readonly invoiceRepo: Model<MaterialInvoiceDocument>,
    private readonly notificationsService: NotificationsService,
    private readonly configService: ConfigService,
  ) {}

  onModuleInit() {
    this.scheduleEveningDigest();
  }

  onModuleDestroy() {
    if (this.timerHandle) {
      clearInterval(this.timerHandle);
      this.timerHandle = null;
    }
  }

  /**
   * Schedules the daily 8:00 PM IST (20:00) synthesis
   */
  private scheduleEveningDigest() {
    const calculateDelayUntil8PMIST = () => {
      const now = new Date();
      // Target: 20:00 (8:00 PM) today in current timezone
      const target = new Date(now.getFullYear(), now.getMonth(), now.getDate(), 20, 0, 0, 0);
      if (now.getTime() >= target.getTime()) {
        target.setDate(target.getDate() + 1);
      }
      return target.getTime() - now.getTime();
    };

    const firstDelay = calculateDelayUntil8PMIST();
    this.logger.log(`Daily 8:00 PM AI Digest scheduled. Next run in ${Math.round(firstDelay / 1000 / 60)} minutes.`);

    setTimeout(() => {
      this.generateAndDispatchDigest().catch(err =>
        this.logger.error('Error during scheduled 8 PM digest run', err),
      );
      this.timerHandle = setInterval(() => {
        this.generateAndDispatchDigest().catch(err =>
          this.logger.error('Error during periodic 8 PM digest run', err),
        );
      }, 24 * 60 * 60 * 1000);
    }, firstDelay);
  }

  /**
   * Retrieves the most recent executive digest
   */
  async getLatestDigest(): Promise<DailyDigest | null> {
    const digest = await this.digestRepo
      .findOne()
      .sort({ created_at: -1 })
      .lean()
      .exec();
    return digest ? toCleanObject(digest) : null;
  }

  /**
   * Main synthesis pipeline: aggregates daily operations, runs Gemini (or heuristic),
   * persists to DailyDigest, and triggers the push notification.
   */
  async generateAndDispatchDigest(targetDate?: string): Promise<DailyDigest> {
    const dateStr = targetDate || new Date().toISOString().split('T')[0];
    this.logger.log(`Synthesizing 8:00 PM Portfolio AI Digest for date: ${dateStr}...`);

    const startOfDay = new Date(`${dateStr}T00:00:00.000Z`);
    const endOfDay = new Date(`${dateStr}T23:59:59.999Z`);

    // 1. Fetch active projects
    const activeProjects = await this.projectRepo
      .find({ status: { $ne: 'archived' } })
      .select('id name location accent_color')
      .lean()
      .exec();

    const activeProjectIds = activeProjects.map(p => p.id);

    // 2. Aggregate Today's Attendance
    const todayAttendance = await this.attendanceRepo
      .find({
        project_id: { $in: activeProjectIds },
        $or: [
          { date: dateStr },
          { created_at: { $gte: startOfDay, $lte: endOfDay } },
        ],
      })
      .lean()
      .exec();

    let totalCrew = 0;
    const crewByProject: Record<string, number> = {};
    for (const record of todayAttendance) {
      const pId = record.project_id;
      const count =
        (record.labourers_count || 0) +
        (record.mistris_count || 0) +
        (record.maati_kata_count || 0) +
        (record.santras_count || 0);
      totalCrew += count;
      crewByProject[pId] = (crewByProject[pId] || 0) + count;
    }

    // 3. Aggregate Tasks Completed Today
    const completedTasksToday = await this.taskRepo
      .find({
        project_id: { $in: activeProjectIds },
        status: TaskStatus.COMPLETED,
        updated_at: { $gte: startOfDay, $lte: endOfDay },
      })
      .select('id project_id title')
      .lean()
      .exec();

    const completedByProject: Record<string, number> = {};
    for (const t of completedTasksToday) {
      completedByProject[t.project_id] = (completedByProject[t.project_id] || 0) + 1;
    }

    // 4. Photos uploaded today (TaskAttachment + ProjectImage)
    const [attachmentsToday, imagesToday] = await Promise.all([
      this.attachmentRepo.countDocuments({
        created_at: { $gte: startOfDay, $lte: endOfDay },
      }),
      this.projectImageRepo.countDocuments({
        created_at: { $gte: startOfDay, $lte: endOfDay },
      }),
    ]);
    const totalPhotos = attachmentsToday + imagesToday;

    // 5. Open Blockers
    const openBlockerTasks = await this.taskRepo
      .find({
        project_id: { $in: activeProjectIds },
        status: { $ne: TaskStatus.COMPLETED },
        $or: [
          { needs_follow_up: true },
          { blocker_category: { $exists: true, $ne: null } },
        ],
      })
      .select('id project_id title blocker_category notes')
      .lean()
      .exec();

    // 6. Pending Purchase Orders
    const pendingRequests = await this.requestRepo
      .find({
        project_id: { $in: activeProjectIds },
        status: MaterialRequestStatus.PENDING,
      })
      .select('id project_id item_name quantity unit')
      .lean()
      .exec();

    // 7. Critical Red Stock
    const criticalStockItems = await this.inventoryRepo
      .find({
        project_id: { $in: activeProjectIds },
        $expr: { $lte: ['$current_qty', '$low_stock_threshold'] },
      })
      .lean()
      .exec();

    // 8. Flagged Invoices
    const flaggedInvoices = await this.invoiceRepo
      .find({
        project_id: { $in: activeProjectIds },
        ocr_status: InvoiceOcrStatus.MISMATCH_FLAGGED,
      })
      .select('id project_id mismatch_note')
      .lean()
      .exec();

    // Construct site summaries & compile risk strings
    const topRisks: string[] = [];
    if (openBlockerTasks.length > 0) {
      topRisks.push(`${openBlockerTasks.length} task blockers requiring site inspection`);
    }
    if (criticalStockItems.length > 0) {
      topRisks.push(`${criticalStockItems.length} inventory items at or below low stock threshold`);
    }
    if (flaggedInvoices.length > 0) {
      topRisks.push(`${flaggedInvoices.length} delivery challans flagged with PO rate discrepancies`);
    }
    if (pendingRequests.length > 0) {
      topRisks.push(`${pendingRequests.length} purchase requisitions waiting for approval`);
    }
    if (topRisks.length === 0) {
      topRisks.push('Operations running smoothly with zero active escalations');
    }

    const siteSummaries = activeProjects.map(p => {
      const siteBlockers = openBlockerTasks.filter(b => b.project_id === p.id).length;
      const siteShortages = criticalStockItems.filter(s => s.project_id === p.id).length;
      const risks: string[] = [];
      if (siteBlockers > 0) risks.push(`${siteBlockers} blockers`);
      if (siteShortages > 0) risks.push(`${siteShortages} low-stock SKUs`);

      return {
        project_id: p.id,
        project_name: p.name,
        crew_count: crewByProject[p.id] || 0,
        tasks_completed: completedByProject[p.id] || 0,
        photos_uploaded: 0,
        risks,
      };
    });

    const metrics = {
      total_crew: totalCrew,
      tasks_completed: completedTasksToday.length,
      photos_uploaded: totalPhotos,
      active_sites: activeProjects.length,
      open_blockers: openBlockerTasks.length,
      pending_pos: pendingRequests.length,
    };

    // 9. Synthesize Briefing (Gemini AI with deterministic heuristic fallback)
    const title = `Portfolio Briefing — ${dateStr}`;
    const summary = await this.synthesizeWithGemini(
      dateStr,
      metrics,
      siteSummaries,
      topRisks,
    );

    // 10. Persist to DailyDigest collection
    const digestDoc = new this.digestRepo({
      date: dateStr,
      title,
      summary,
      metrics,
      top_risks: topRisks.slice(0, 3),
      site_summaries: siteSummaries,
      created_at: new Date(),
    });
    const saved = await digestDoc.save();

    // 11. Dispatch Tiered Push Alert to Admins & Super Admins
    await this.notificationsService.sendDailyDigestAlert({
      title: `🌙 SiteSync 8:00 PM Briefing`,
      body: summary.length > 180 ? `${summary.slice(0, 177)}...` : summary,
      digestId: saved.id,
      data: {
        date: dateStr,
        total_crew: String(totalCrew),
        tasks_completed: String(completedTasksToday.length),
      },
    });

    return toCleanObject(saved);
  }

  private async synthesizeWithGemini(
    dateStr: string,
    metrics: any,
    siteSummaries: any[],
    topRisks: string[],
  ): Promise<string> {
    const apiKey = this.configService.get<string>('GEMINI_API_KEY') || process.env.GEMINI_API_KEY;

    if (!apiKey) {
      return this.generateDeterministicSummary(dateStr, metrics, topRisks);
    }

    const prompt = `You are the AI Executive Chief of Staff for a premier real estate construction company (Rupayan Group).
Synthesize today's operations across ${metrics.active_sites} active building projects into an authoritative, crisp 2-3 sentence executive briefing for the Owner and Managing Directors.

Date: ${dateStr}
Operational Metrics:
- Total On-Site Crew Today: ${metrics.total_crew} workers across trades
- Tasks Completed Today: ${metrics.tasks_completed}
- Site Inspection Photos Uploaded Today: ${metrics.photos_uploaded}
- Open Blockers: ${metrics.open_blockers}
- Pending Purchase Orders: ${metrics.pending_pos}

Project Highlights:
${siteSummaries.map(s => `- ${s.project_name}: ${s.crew_count} crew, ${s.tasks_completed} tasks completed${s.risks.length ? ` (Risks: ${s.risks.join(', ')})` : ''}`).join('\n')}

Top Risks Identified:
${topRisks.join('\n')}

Guidelines:
1. Write in clear, professional English.
2. In the first sentence, state the overall portfolio velocity (total crew deployed and tasks completed across active sites).
3. In the second/third sentence, call out the top 1 or 2 operational items or project risks needing attention tomorrow.
4. Keep the output under 300 characters. Return ONLY the plain text summary with no preamble, markdown headers, or quotes.`;

    try {
      const url = `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent?key=${apiKey}`;
      const response = await fetch(url, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          contents: [{ parts: [{ text: prompt }] }],
          generationConfig: { temperature: 0.2, maxOutputTokens: 250 },
        }),
      });

      if (response.ok) {
        const data = await response.json();
        const text = data?.candidates?.[0]?.content?.parts?.[0]?.text?.trim();
        if (text) {
          return text;
        }
      }
    } catch (err) {
      this.logger.warn('Gemini briefing generation failed, using deterministic summary', err);
    }

    return this.generateDeterministicSummary(dateStr, metrics, topRisks);
  }

  private generateDeterministicSummary(
    dateStr: string,
    metrics: any,
    topRisks: string[],
  ): string {
    const riskNote =
      topRisks.length > 0 && !topRisks[0].includes('zero active escalations')
        ? ` Priority for tomorrow: ${topRisks[0]}.`
        : ' All projects progressing on schedule without critical delays.';

    return `Across ${metrics.active_sites} active projects, a total crew of ${metrics.total_crew} workers logged attendance today with ${metrics.tasks_completed} tasks completed and ${metrics.photos_uploaded} verification photos uploaded.${riskNote}`;
  }
}
