import { Injectable, Logger, OnModuleInit, OnModuleDestroy } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model } from 'mongoose';
import * as ExcelJS from 'exceljs';

import { Project, ProjectDocument } from '../projects/entities/project.entity';
import { Task, TaskDocument, TaskStatus } from '../tasks/entities/task.entity';
import { Attendance, AttendanceDocument } from '../attendance/entities/attendance.entity';
import { SiteInventory, SiteInventoryDocument } from '../materials/entities/site-inventory.entity';
import { InventoryTransaction, InventoryTransactionDocument } from '../materials/entities/inventory-transaction.entity';
import { MaterialCatalog, MaterialCatalogDocument } from '../materials/entities/material-catalog.entity';
import { MaterialInvoice, MaterialInvoiceDocument } from '../materials/entities/material-invoice.entity';
import { NotificationsService } from '../notifications/notifications.service';
import { buildIdFilter } from '../common/mongo-id.util';

@Injectable()
export class ReportsService implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(ReportsService.name);
  private sundayCronTimer: NodeJS.Timeout | null = null;

  constructor(
    @InjectModel(Project.name)
    private readonly projectRepo: Model<ProjectDocument>,
    @InjectModel(Task.name)
    private readonly taskRepo: Model<TaskDocument>,
    @InjectModel(Attendance.name)
    private readonly attendanceRepo: Model<AttendanceDocument>,
    @InjectModel(SiteInventory.name)
    private readonly inventoryRepo: Model<SiteInventoryDocument>,
    @InjectModel(InventoryTransaction.name)
    private readonly transactionRepo: Model<InventoryTransactionDocument>,
    @InjectModel(MaterialCatalog.name)
    private readonly catalogRepo: Model<MaterialCatalogDocument>,
    @InjectModel(MaterialInvoice.name)
    private readonly invoiceRepo: Model<MaterialInvoiceDocument>,
    private readonly notificationsService: NotificationsService,
  ) {}

  onModuleInit() {
    this.scheduleSundayNightCron();
  }

  onModuleDestroy() {
    if (this.sundayCronTimer) {
      clearInterval(this.sundayCronTimer);
      this.sundayCronTimer = null;
    }
  }

  /**
   * Schedules Sunday 21:00 IST (9:00 PM) weekly report generation
   */
  private scheduleSundayNightCron() {
    const calculateDelayUntilSunday9PM = () => {
      const now = new Date();
      const dayOfWeek = now.getDay(); // 0 is Sunday
      const daysUntilSunday = (7 - dayOfWeek) % 7;
      const target = new Date(now.getFullYear(), now.getMonth(), now.getDate() + daysUntilSunday, 21, 0, 0, 0);
      if (now.getTime() >= target.getTime()) {
        target.setDate(target.getDate() + 7);
      }
      return target.getTime() - now.getTime();
    };

    const firstDelay = calculateDelayUntilSunday9PM();
    this.logger.log(`Sunday Night Weekly Company Excel scheduled. Next run in ${Math.round(firstDelay / 1000 / 60)} minutes.`);

    setTimeout(() => {
      this.runSundayNightWeeklyReport().catch(err =>
        this.logger.error('Error during scheduled Sunday report execution', err),
      );
      this.sundayCronTimer = setInterval(() => {
        this.runSundayNightWeeklyReport().catch(err =>
          this.logger.error('Error during periodic Sunday report execution', err),
        );
      }, 7 * 24 * 60 * 60 * 1000);
    }, firstDelay);
  }

  /**
   * Executes Sunday report and dispatches notification
   */
  async runSundayNightWeeklyReport(): Promise<Buffer> {
    this.logger.log('Executing automated Sunday Night Weekly Company Report generation...');
    const buffer = await this.generateWeeklyCompanyExcel();

    // Alert Admins & Super Admins that report is archived and ready
    await this.notificationsService.sendDailyDigestAlert({
      title: '📊 Weekly Company Portfolio Report Ready',
      body: 'Your weekly multi-site Excel executive audit has been compiled. Tap to download from Control Tower.',
      data: {
        type: 'weekly_report_ready',
        timestamp: new Date().toISOString(),
      },
    });

    return buffer;
  }

  /**
   * Generates the multi-tab Excel workbook:
   * Tab 1: Company Summary
   * Tabs 2..N: One tab per active project
   */
  async generateWeeklyCompanyExcel(startDateInput?: Date | string, endDateInput?: Date | string): Promise<Buffer> {
    const now = new Date();
    const endDate = endDateInput ? new Date(endDateInput) : now;
    const startDate = startDateInput
      ? new Date(startDateInput)
      : new Date(endDate.getTime() - 7 * 24 * 60 * 60 * 1000);

    const rangeStr = `${startDate.toISOString().split('T')[0]} to ${endDate.toISOString().split('T')[0]}`;

    // 1. Fetch active projects
    const projects = await this.projectRepo
      .find({ status: { $ne: 'archived' } })
      .sort({ created_at: -1 })
      .lean()
      .exec();

    // 2. Fetch catalogs for name resolution
    const catalogs = await this.catalogRepo.find().lean().exec();
    const catalogMap = new Map<string, any>();
    for (const c of catalogs) {
      catalogMap.set(c.id, c);
      if ((c as any)._id) catalogMap.set((c as any)._id.toString(), c);
    }

    // Initialize ExcelJS Workbook
    const workbook = new ExcelJS.Workbook();
    workbook.creator = 'SiteSync Platform';
    workbook.created = now;

    // Palette tokens
    const brandNavy = '16324F';
    const brandAmber = 'D79A45';
    const subheaderBg = 'F1F5F9';
    const totalsBg = 'E2E8F0';

    const headerFill: ExcelJS.Fill = {
      type: 'pattern',
      pattern: 'solid',
      fgColor: { argb: `FF${brandNavy}` },
    };

    const headerFont: Partial<ExcelJS.Font> = {
      name: 'Calibri',
      size: 11,
      bold: true,
      color: { argb: 'FFFFFFFF' },
    };

    const sectionFill: ExcelJS.Fill = {
      type: 'pattern',
      pattern: 'solid',
      fgColor: { argb: `FF${brandAmber}` },
    };

    const totalsFill: ExcelJS.Fill = {
      type: 'pattern',
      pattern: 'solid',
      fgColor: { argb: `FF${totalsBg}` },
    };

    const thinBorder: Partial<ExcelJS.Borders> = {
      top: { style: 'thin', color: { argb: 'FFCBD5E1' } },
      bottom: { style: 'thin', color: { argb: 'FFCBD5E1' } },
      left: { style: 'thin', color: { argb: 'FFCBD5E1' } },
      right: { style: 'thin', color: { argb: 'FFCBD5E1' } },
    };

    // Pre-calculate per-project metrics so Tab 1 and Tabs 2..N are 100% consistent
    interface ProjectReportAggregate {
      project: any;
      safeSheetName: string;
      tasks: any[];
      attendance: any[];
      inventory: any[];
      transactions: any[];
      invoices: any[];
      totalLabourManDays: number;
      totalVerifiedSpend: number;
      totalPendingDues: number;
      tasksCompleted: number;
      activeTasks: number;
      openBlockers: number;
      completionPercentage: number;
    }

    const projectAggregates: ProjectReportAggregate[] = [];
    const usedSheetNames = new Set<string>(['Company Summary']);

    for (const p of projects) {
      const [tasks, attendance, inventory, transactions, invoices] = await Promise.all([
        this.taskRepo.find({ project_id: p.id }).lean().exec(),
        this.attendanceRepo.find({
          project_id: p.id,
          $or: [
            { created_at: { $gte: startDate, $lte: endDate } },
            { date: { $gte: startDate.toISOString().split('T')[0], $lte: endDate.toISOString().split('T')[0] } },
          ],
        }).lean().exec(),
        this.inventoryRepo.find({ project_id: p.id }).lean().exec(),
        this.transactionRepo.find({
          project_id: p.id,
          created_at: { $gte: startDate, $lte: endDate },
        }).lean().exec(),
        this.invoiceRepo.find({
          project_id: p.id,
          received_at: { $gte: startDate, $lte: endDate },
        }).lean().exec(),
      ]);

      // Calculate attendance man-days
      let totalLabourManDays = 0;
      for (const a of attendance) {
        totalLabourManDays +=
          (a.labourers_count || 0) +
          (a.mistris_count || 0) +
          (a.maati_kata_count || 0) +
          (a.santras_count || 0);
      }

      // Calculate invoice totals
      let totalVerifiedSpend = 0;
      let totalPendingDues = 0;
      for (const inv of invoices) {
        const amt = inv.ocr_extracted?.total_amount || 0;
        if (inv.ocr_status === 'verified') {
          totalVerifiedSpend += amt;
        }
        if (inv.payment_status === 'pending') {
          totalPendingDues += amt;
        }
      }

      // Calculate task progress
      const totalTasks = tasks.length;
      const completedTasks = tasks.filter(t => t.status === TaskStatus.COMPLETED).length;
      const tasksCompletedInWindow = tasks.filter(
        t => t.status === TaskStatus.COMPLETED && t.updated_at && t.updated_at >= startDate && t.updated_at <= endDate,
      ).length;
      const activeTasks = tasks.filter(t => t.status !== TaskStatus.COMPLETED).length;
      const openBlockers = tasks.filter(t => t.status !== TaskStatus.COMPLETED && (t.needs_follow_up || t.blocker_category)).length;
      const completionPercentage = totalTasks > 0 ? Math.round((completedTasks / totalTasks) * 100) : 0;

      // Unique sanitized sheet name (<= 31 chars, no illegal chars)
      let rawName = (p.name || `Project_${p.id.slice(0, 6)}`).replace(/[:\\/?*\[\]]/g, '').trim().substring(0, 28);
      if (!rawName) rawName = `Site_${p.id.slice(0, 6)}`;
      let sheetName = rawName;
      let counter = 1;
      while (usedSheetNames.has(sheetName)) {
        sheetName = `${rawName}_${counter}`;
        counter++;
      }
      usedSheetNames.add(sheetName);

      projectAggregates.push({
        project: p,
        safeSheetName: sheetName,
        tasks,
        attendance,
        inventory,
        transactions,
        invoices,
        totalLabourManDays,
        totalVerifiedSpend,
        totalPendingDues,
        tasksCompleted: tasksCompletedInWindow,
        activeTasks,
        openBlockers,
        completionPercentage,
      });
    }

    // ==========================================
    // TAB 1: COMPANY SUMMARY
    // ==========================================
    const summarySheet = workbook.addWorksheet('Company Summary', {
      properties: { tabColor: { argb: `FF${brandNavy}` } },
      views: [{ showGridLines: true }],
    });

    // 1. Title Banner
    summarySheet.mergeCells('A1:J1');
    const titleCell = summarySheet.getCell('A1');
    titleCell.value = 'SiteSync Construction Portfolio — Weekly Executive Report';
    titleCell.font = { name: 'Calibri', size: 16, bold: true, color: { argb: `FF${brandNavy}` } };
    titleCell.alignment = { vertical: 'middle', horizontal: 'left' };
    summarySheet.getRow(1).height = 32;

    summarySheet.mergeCells('A2:J2');
    const subCell = summarySheet.getCell('A2');
    subCell.value = `Audit Period: ${rangeStr} | Generated: ${now.toLocaleString('en-IN', { timeZone: 'Asia/Kolkata' })} IST`;
    subCell.font = { name: 'Calibri', size: 10, italic: true, color: { argb: 'FF64748B' } };
    summarySheet.getRow(2).height = 18;

    // 2. Summary KPI Cards
    const companyTotalLabour = projectAggregates.reduce((sum, p) => sum + p.totalLabourManDays, 0);
    const companyTotalVerifiedSpend = projectAggregates.reduce((sum, p) => sum + p.totalVerifiedSpend, 0);
    const companyTotalPendingDues = projectAggregates.reduce((sum, p) => sum + p.totalPendingDues, 0);
    const companyAvgProgress =
      projectAggregates.length > 0
        ? Math.round(projectAggregates.reduce((sum, p) => sum + p.completionPercentage, 0) / projectAggregates.length)
        : 0;

    summarySheet.addRow([]); // Row 3 empty

    const kpiHeaderRow = summarySheet.addRow([
      'Active Sites',
      'Total Weekly Labour',
      'Total Verified Spend',
      'Pending Vendor Dues',
      'Portfolio Avg Progress',
    ]);
    kpiHeaderRow.font = { name: 'Calibri', size: 10, bold: true, color: { argb: 'FF475569' } };
    kpiHeaderRow.height = 20;

    const kpiValuesRow = summarySheet.addRow([
      projectAggregates.length,
      `${companyTotalLabour} Man-Days`,
      `₹ ${companyTotalVerifiedSpend.toLocaleString('en-IN')}`,
      `₹ ${companyTotalPendingDues.toLocaleString('en-IN')}`,
      `${companyAvgProgress}%`,
    ]);
    kpiValuesRow.font = { name: 'Calibri', size: 13, bold: true, color: { argb: `FF${brandNavy}` } };
    kpiValuesRow.height = 26;

    summarySheet.addRow([]); // Row 6 empty

    // 3. Cross-Site Progress & Spend Table
    const tableHeaderRow = summarySheet.addRow([
      '#',
      'Project Name',
      'Location',
      'Overall Progress %',
      'Weekly Labour (Man-Days)',
      'Tasks Completed',
      'Active Tasks',
      'Open Blockers',
      'Verified Material Spend (₹)',
      'Pending Vendor Invoices (₹)',
    ]);
    tableHeaderRow.height = 26;
    tableHeaderRow.eachCell(cell => {
      cell.fill = headerFill;
      cell.font = headerFont;
      cell.alignment = { vertical: 'middle', horizontal: 'center' };
      cell.border = thinBorder;
    });

    let rowIdx = 1;
    for (const agg of projectAggregates) {
      const dataRow = summarySheet.addRow([
        rowIdx++,
        agg.project.name || 'Unnamed Site',
        agg.project.location || 'Kolkata, WB',
        agg.completionPercentage,
        agg.totalLabourManDays,
        agg.tasksCompleted,
        agg.activeTasks,
        agg.openBlockers,
        agg.totalVerifiedSpend,
        agg.totalPendingDues,
      ]);
      dataRow.height = 22;
      dataRow.eachCell((cell, colNumber) => {
        cell.border = thinBorder;
        cell.font = { name: 'Calibri', size: 10 };
        if (colNumber === 2 || colNumber === 3) {
          cell.alignment = { vertical: 'middle', horizontal: 'left' };
        } else if (colNumber === 9 || colNumber === 10) {
          cell.alignment = { vertical: 'middle', horizontal: 'right' };
          cell.numFmt = '₹ #,##0.00';
        } else {
          cell.alignment = { vertical: 'middle', horizontal: 'center' };
        }
      });
    }

    // 4. Totals Row
    const totalsRow = summarySheet.addRow([
      '',
      'COMPANY TOTALS / AVERAGE',
      '',
      companyAvgProgress,
      companyTotalLabour,
      projectAggregates.reduce((sum, p) => sum + p.tasksCompleted, 0),
      projectAggregates.reduce((sum, p) => sum + p.activeTasks, 0),
      projectAggregates.reduce((sum, p) => sum + p.openBlockers, 0),
      companyTotalVerifiedSpend,
      companyTotalPendingDues,
    ]);
    totalsRow.height = 26;
    totalsRow.eachCell((cell, colNumber) => {
      cell.fill = totalsFill;
      cell.font = { name: 'Calibri', size: 11, bold: true, color: { argb: `FF${brandNavy}` } };
      cell.border = thinBorder;
      if (colNumber === 2) {
        cell.alignment = { vertical: 'middle', horizontal: 'left' };
      } else if (colNumber === 9 || colNumber === 10) {
        cell.alignment = { vertical: 'middle', horizontal: 'right' };
        cell.numFmt = '₹ #,##0.00';
      } else {
        cell.alignment = { vertical: 'middle', horizontal: 'center' };
      }
    });

    summarySheet.columns = [
      { width: 6 },
      { width: 30 },
      { width: 22 },
      { width: 18 },
      { width: 24 },
      { width: 18 },
      { width: 16 },
      { width: 16 },
      { width: 26 },
      { width: 26 },
    ];

    // ==========================================
    // TABS 2..N: ONE TAB PER ACTIVE PROJECT
    // ==========================================
    for (const agg of projectAggregates) {
      const sheet = workbook.addWorksheet(agg.safeSheetName, {
        views: [{ showGridLines: true }],
      });

      // Section A: Project Metadata Header
      sheet.mergeCells('A1:G1');
      const pTitle = sheet.getCell('A1');
      pTitle.value = `${agg.project.name || 'Site'} — Detailed Weekly Site Audit`;
      pTitle.font = { name: 'Calibri', size: 15, bold: true, color: { argb: `FF${brandNavy}` } };
      sheet.getRow(1).height = 30;

      sheet.addRow([
        'Location:',
        agg.project.location || 'Kolkata',
        'Overall Progress:',
        `${agg.completionPercentage}%`,
        'Weekly Labour:',
        `${agg.totalLabourManDays} Man-Days`,
      ]).font = { name: 'Calibri', size: 10, bold: true };

      sheet.addRow([]); // Blank row 3

      // Section B: Task Progress Deltas
      const taskSecHeader = sheet.addRow(['SECTION 1: TASK PROGRESS DELTAS (WEEKLY)']);
      taskSecHeader.font = { name: 'Calibri', size: 11, bold: true, color: { argb: `FF${brandNavy}` } };
      sheet.getRow(4).height = 22;

      const taskHeader = sheet.addRow([
        'Task Title',
        'Flat / Unit',
        'Start Date',
        'Due Date',
        'Status',
        'Progress %',
        'Blocker Note',
      ]);
      taskHeader.height = 24;
      taskHeader.eachCell(cell => {
        cell.fill = headerFill;
        cell.font = headerFont;
        cell.alignment = { vertical: 'middle', horizontal: 'center' };
        cell.border = thinBorder;
      });

      if (agg.tasks.length === 0) {
        const r = sheet.addRow(['No tasks recorded on this project', '', '', '', '', '', '']);
        r.eachCell(c => (c.font = { italic: true, color: { argb: 'FF94A3B8' } }));
      } else {
        for (const t of agg.tasks) {
          const r = sheet.addRow([
            t.title || 'Untitled',
            t.flat_number || t.flat_id || 'Common Area',
            t.start_date ? new Date(t.start_date).toISOString().split('T')[0] : 'N/A',
            t.due_date ? new Date(t.due_date).toISOString().split('T')[0] : 'N/A',
            t.status?.toUpperCase() || 'TODO',
            t.progress_percentage || 0,
            t.blocker_category ? `[${t.blocker_category}] ${t.notes || ''}` : 'None',
          ]);
          r.height = 20;
          r.eachCell(cell => {
            cell.border = thinBorder;
            cell.font = { name: 'Calibri', size: 10 };
          });
        }
      }

      sheet.addRow([]); // Spacer

      // Section C: Daily Trade Attendance Matrix
      const attSecHeader = sheet.addRow(['SECTION 2: DAILY TRADE ATTENDANCE MATRIX']);
      attSecHeader.font = { name: 'Calibri', size: 11, bold: true, color: { argb: `FF${brandNavy}` } };

      const attHeader = sheet.addRow([
        'Date',
        'Contractor',
        'Labourers',
        'Mistris',
        'Maati Kata',
        'Santras',
        'Total Headcount',
      ]);
      attHeader.height = 24;
      attHeader.eachCell(cell => {
        cell.fill = headerFill;
        cell.font = headerFont;
        cell.alignment = { vertical: 'middle', horizontal: 'center' };
        cell.border = thinBorder;
      });

      if (agg.attendance.length === 0) {
        const r = sheet.addRow(['No attendance logs during this period', '', '', '', '', '', '']);
        r.eachCell(c => (c.font = { italic: true, color: { argb: 'FF94A3B8' } }));
      } else {
        for (const a of agg.attendance) {
          const dayTotal =
            (a.labourers_count || 0) +
            (a.mistris_count || 0) +
            (a.maati_kata_count || 0) +
            (a.santras_count || 0);
          const r = sheet.addRow([
            a.date || (a.created_at ? new Date(a.created_at).toISOString().split('T')[0] : 'N/A'),
            a.contractor_name || 'Direct / General',
            a.labourers_count || 0,
            a.mistris_count || 0,
            a.maati_kata_count || 0,
            a.santras_count || 0,
            dayTotal,
          ]);
          r.height = 20;
          r.eachCell(cell => {
            cell.border = thinBorder;
            cell.font = { name: 'Calibri', size: 10 };
            cell.alignment = { vertical: 'middle', horizontal: 'center' };
          });
        }

        // Attendance Project Totals
        const attTotalRow = sheet.addRow([
          'PROJECT TOTAL MAN-DAYS',
          '',
          agg.attendance.reduce((sum, a) => sum + (a.labourers_count || 0), 0),
          agg.attendance.reduce((sum, a) => sum + (a.mistris_count || 0), 0),
          agg.attendance.reduce((sum, a) => sum + (a.maati_kata_count || 0), 0),
          agg.attendance.reduce((sum, a) => sum + (a.santras_count || 0), 0),
          agg.totalLabourManDays,
        ]);
        attTotalRow.height = 24;
        attTotalRow.eachCell(c => {
          c.fill = totalsFill;
          c.font = { name: 'Calibri', size: 10, bold: true };
          c.border = thinBorder;
          c.alignment = { vertical: 'middle', horizontal: 'center' };
        });
      }

      sheet.addRow([]); // Spacer

      // Section D: Material Stock Movement Ledger
      const matSecHeader = sheet.addRow(['SECTION 3: MATERIAL STOCK MOVEMENT LEDGER']);
      matSecHeader.font = { name: 'Calibri', size: 11, bold: true, color: { argb: `FF${brandNavy}` } };

      const matHeader = sheet.addRow([
        'Material SKU',
        'Category',
        'Unit',
        'Opening / Base Stock',
        'Received (+)',
        'Consumed (-)',
        'Closing Stock',
      ]);
      matHeader.height = 24;
      matHeader.eachCell(cell => {
        cell.fill = headerFill;
        cell.font = headerFont;
        cell.alignment = { vertical: 'middle', horizontal: 'center' };
        cell.border = thinBorder;
      });

      if (agg.inventory.length === 0) {
        const r = sheet.addRow(['No inventory tracked for this project', '', '', '', '', '', '']);
        r.eachCell(c => (c.font = { italic: true, color: { argb: 'FF94A3B8' } }));
      } else {
        for (const item of agg.inventory) {
          const catalog = catalogMap.get(item.material_sku_id) || {};
          const itemTxns = agg.transactions.filter(t => t.material_sku_id === item.material_sku_id);
          const received = itemTxns
            .filter(t => t.type === 'received' || t.type === 'transfer_in')
            .reduce((sum, t) => sum + (t.qty_delta || 0), 0);
          const consumed = itemTxns
            .filter(t => t.type === 'consumed' || t.type === 'transfer_out')
            .reduce((sum, t) => sum + Math.abs(t.qty_delta || 0), 0);

          const r = sheet.addRow([
            catalog.name || item.material_sku_id,
            catalog.category || 'General',
            catalog.default_unit || 'Units',
            item.current_qty - received + consumed,
            received,
            consumed,
            item.current_qty,
          ]);
          r.height = 20;
          r.eachCell(cell => {
            cell.border = thinBorder;
            cell.font = { name: 'Calibri', size: 10 };
            cell.alignment = { vertical: 'middle', horizontal: 'center' };
          });
        }
      }

      sheet.addRow([]); // Spacer

      // Section E: Verified & Pending Invoices Breakdown
      const invSecHeader = sheet.addRow(['SECTION 4: VERIFIED & PENDING INVOICES BREAKDOWN']);
      invSecHeader.font = { name: 'Calibri', size: 11, bold: true, color: { argb: `FF${brandNavy}` } };

      const invHeader = sheet.addRow([
        'Invoice / Challan No.',
        'Vendor Name',
        'Received Date',
        'Total Amount (₹)',
        'OCR Status',
        'Payment Status',
      ]);
      invHeader.height = 24;
      invHeader.eachCell(cell => {
        cell.fill = headerFill;
        cell.font = headerFont;
        cell.alignment = { vertical: 'middle', horizontal: 'center' };
        cell.border = thinBorder;
      });

      if (agg.invoices.length === 0) {
        const r = sheet.addRow(['No invoices or challans recorded during this period', '', '', '', '', '']);
        r.eachCell(c => (c.font = { italic: true, color: { argb: 'FF94A3B8' } }));
      } else {
        for (const inv of agg.invoices) {
          const amt = inv.ocr_extracted?.total_amount || 0;
          const r = sheet.addRow([
            inv.ocr_extracted?.invoice_no || inv.id.slice(0, 8),
            inv.ocr_extracted?.vendor_name || 'Standard Vendor',
            inv.received_at ? new Date(inv.received_at).toISOString().split('T')[0] : 'N/A',
            amt,
            inv.ocr_status?.toUpperCase() || 'PENDING',
            inv.payment_status?.toUpperCase() || 'PENDING',
          ]);
          r.height = 20;
          r.eachCell((cell, colNum) => {
            cell.border = thinBorder;
            cell.font = { name: 'Calibri', size: 10 };
            if (colNum === 4) {
              cell.alignment = { vertical: 'middle', horizontal: 'right' };
              cell.numFmt = '₹ #,##0.00';
            } else {
              cell.alignment = { vertical: 'middle', horizontal: 'center' };
            }
          });
        }

        // Invoices Project Totals
        const invTotalRow = sheet.addRow([
          'PROJECT VERIFIED SPEND TOTAL',
          '',
          '',
          agg.totalVerifiedSpend,
          `PENDING DUES: ₹ ${agg.totalPendingDues.toLocaleString('en-IN')}`,
          '',
        ]);
        invTotalRow.height = 24;
        invTotalRow.eachCell((c, colNum) => {
          c.fill = totalsFill;
          c.font = { name: 'Calibri', size: 10, bold: true };
          c.border = thinBorder;
          if (colNum === 4) {
            c.alignment = { vertical: 'middle', horizontal: 'right' };
            c.numFmt = '₹ #,##0.00';
          }
        });
      }

      sheet.columns = [
        { width: 28 },
        { width: 22 },
        { width: 16 },
        { width: 18 },
        { width: 18 },
        { width: 16 },
        { width: 30 },
      ];
    }

    const buffer = await workbook.xlsx.writeBuffer();
    return Buffer.from(buffer);
  }
}
