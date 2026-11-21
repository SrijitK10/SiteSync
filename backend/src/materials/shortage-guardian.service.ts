import { Injectable, Logger, OnModuleInit, OnModuleDestroy } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model } from 'mongoose';
import { Project, ProjectDocument } from '../projects/entities/project.entity';
import { Task, TaskDocument, TaskStatus } from '../tasks/entities/task.entity';
import { SiteInventory, SiteInventoryDocument } from './entities/site-inventory.entity';
import { MaterialCatalog, MaterialCatalogDocument } from './entities/material-catalog.entity';
import { NotificationsService } from '../notifications/notifications.service';
import { buildIdFilter, toCleanObjects } from '../common/mongo-id.util';

export interface ShortageAlert {
  project_id: string;
  project_name: string;
  material_sku_id: string;
  material_name: string;
  current_qty: number;
  projected_demand: number;
  deficit: number;
  unit: string;
  upcoming_tasks: { id: string; title: string; date: Date }[];
  severity: 'critical' | 'warning';
}

@Injectable()
export class ShortageGuardianService implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(ShortageGuardianService.name);
  private timerHandle: NodeJS.Timeout | null = null;

  constructor(
    @InjectModel(Project.name)
    private readonly projectsRepo: Model<ProjectDocument>,
    @InjectModel(Task.name)
    private readonly tasksRepo: Model<TaskDocument>,
    @InjectModel(SiteInventory.name)
    private readonly inventoryRepo: Model<SiteInventoryDocument>,
    @InjectModel(MaterialCatalog.name)
    private readonly catalogRepo: Model<MaterialCatalogDocument>,
    private readonly notificationsService: NotificationsService,
  ) {}

  onModuleInit() {
    this.scheduleNightlyCheck();
  }

  onModuleDestroy() {
    if (this.timerHandle) {
      clearInterval(this.timerHandle);
      this.timerHandle = null;
    }
  }

  /**
   * Schedules the nightly audit for 21:00 (9:00 PM)
   */
  private scheduleNightlyCheck() {
    const calculateDelayUntil9PM = () => {
      const now = new Date();
      const target = new Date(now.getFullYear(), now.getMonth(), now.getDate(), 21, 0, 0, 0);
      if (now.getTime() >= target.getTime()) {
        target.setDate(target.getDate() + 1);
      }
      return target.getTime() - now.getTime();
    };

    const firstDelay = calculateDelayUntil9PM();
    this.logger.log(`Shortage Guardian scheduled. First nightly run in ${Math.round(firstDelay / 1000 / 60)} minutes.`);

    setTimeout(() => {
      this.runShortageCheck().catch(err => this.logger.error('Scheduled shortage check error', err));
      // Then repeat every 24 hours
      this.timerHandle = setInterval(() => {
        this.runShortageCheck().catch(err => this.logger.error('Periodic shortage check error', err));
      }, 24 * 60 * 60 * 1000);
    }, firstDelay);
  }

  /**
   * Main scan: inspects upcoming 5-day tasks against current inventory across all active projects
   */
  async runShortageCheck(): Promise<ShortageAlert[]> {
    this.logger.log('Running 5-Day Material Shortage Guardian audit...');
    const now = new Date();
    const in5Days = new Date(now.getTime() + 5 * 24 * 60 * 60 * 1000);

    const [activeProjects, catalogsRaw] = await Promise.all([
      this.projectsRepo.find({ status: { $ne: 'archived' } }).lean().exec(),
      this.catalogRepo.find().lean().exec(),
    ]);

    const catalogs = catalogsRaw as any[];
    const catalogMap = new Map<string, any>();
    for (const c of catalogs) {
      catalogMap.set(c.id, c);
      if (c.name) catalogMap.set(c.name.toLowerCase(), c);
    }

    const alerts: ShortageAlert[] = [];

    for (const project of activeProjects) {
      const projId = project.id || (project as any)._id?.toString();

      // Find upcoming tasks starting or due in the next 5 days
      const upcomingTasksRaw = await this.tasksRepo
        .find({
          project_id: projId,
          status: { $ne: TaskStatus.COMPLETED } as any,
          $or: [
            { start_date: { $gte: now, $lte: in5Days } },
            { due_date: { $gte: now, $lte: in5Days } },
            { updated_at: { $gte: new Date(now.getTime() - 24 * 60 * 60 * 1000) } },
          ],
        } as any)
        .lean()
        .exec();

      const upcomingTasks = upcomingTasksRaw as any[];
      if (!upcomingTasks.length) continue;

      // Map task requirements to estimated material quantities
      const demandBySku = new Map<string, { qty: number; tasks: { id: string; title: string; date: Date }[] }>();

      for (const t of upcomingTasks) {
        const titleLower = (t.title || '').toLowerCase();
        const descLower = (t.description || '').toLowerCase();
        const combined = `${titleLower} ${descLower}`;
        const taskDate = t.start_date || t.due_date || now;

        const addDemand = (query: string, qty: number) => {
          let cat = catalogs.find((c: any) => c.name?.toLowerCase().includes(query) || c.category?.toLowerCase().includes(query));
          if (!cat && catalogs.length > 0) cat = catalogs[0];
          if (!cat) return;

          const existing = demandBySku.get(cat.id) || { qty: 0, tasks: [] };
          existing.qty += qty;
          existing.tasks.push({ id: t.id, title: t.title, date: taskDate });
          demandBySku.set(cat.id, existing);
        };

        if (combined.includes('dhalai') || combined.includes('casting') || combined.includes('slab')) {
          addDemand('cement', 50);
          addDemand('sand', 4);
          addDemand('stone', 6);
          addDemand('steel', 20);
        } else if (combined.includes('plaster')) {
          addDemand('cement', 20);
          addDemand('sand', 2);
        } else if (combined.includes('putty') || combined.includes('paint')) {
          addDemand('putty', 10);
        } else if (combined.includes('brick') || combined.includes('gathuni')) {
          addDemand('brick', 500);
          addDemand('cement', 10);
        } else if (combined.includes('tile') || combined.includes('flooring')) {
          addDemand('tile', 40);
          addDemand('cement', 15);
        }
      }

      // Check against current SiteInventory
      for (const [skuId, demand] of demandBySku.entries()) {
        const inventory = await this.inventoryRepo
          .findOne({ project_id: projId, material_sku_id: skuId })
          .lean()
          .exec();

        const currentQty = inventory ? inventory.current_qty : 0;
        const threshold = inventory ? (inventory.low_stock_threshold || 10) : 10;
        const catalogItem = catalogMap.get(skuId);
        const matName = catalogItem ? catalogItem.name : 'Materials';
        const unit = catalogItem ? (catalogItem.default_unit || 'units') : 'units';

        if (currentQty < demand.qty || currentQty <= threshold) {
          const deficit = Math.max(0, demand.qty - currentQty);
          const isCritical = currentQty <= 0 || deficit > demand.qty * 0.5;

          const alert: ShortageAlert = {
            project_id: projId,
            project_name: project.name || 'Construction Project',
            material_sku_id: skuId,
            material_name: matName,
            current_qty: currentQty,
            projected_demand: demand.qty,
            deficit,
            unit,
            upcoming_tasks: demand.tasks,
            severity: isCritical ? 'critical' : 'warning',
          };
          alerts.push(alert);

          // Dispatch immediate FCM push notification to Admins and Site Managers
          try {
            const urgencyIcon = isCritical ? '🚨' : '⚠️';
            await this.notificationsService.sendNotification(
              `${urgencyIcon} 5-Day Shortage Alert: ${matName}`,
              `${project.name} has only ${currentQty} ${unit} remaining. Upcoming 5-day tasks require ${demand.qty} ${unit} (Deficit: ${deficit} ${unit}).`,
              ['admin', 'super_admin', 'site_manager'],
              'system',
              {
                type: 'stock_shortage',
                projectId: projId,
                materialSkuId: skuId,
              },
              projId,
            );
          } catch (notifErr) {
            this.logger.warn(`Failed to dispatch shortage notification for ${matName}`, notifErr);
          }
        }
      }
    }

    this.logger.log(`Shortage Guardian audit completed. Generated ${alerts.length} proactive alerts.`);
    return alerts;
  }
}

