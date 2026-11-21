import { Test, TestingModule } from '@nestjs/testing';
import { getModelToken } from '@nestjs/mongoose';
import { DashboardService } from './dashboard.service';
import { Project } from '../projects/entities/project.entity';
import { Task } from '../tasks/entities/task.entity';
import { SiteInventory } from '../materials/entities/site-inventory.entity';
import { MaterialRequest } from '../materials/entities/material-request.entity';
import { MaterialInvoice } from '../materials/entities/material-invoice.entity';
import { Milestone } from '../milestones/entities/milestone.entity';
import { Attendance } from '../attendance/entities/attendance.entity';
import { User } from '../users/entities/user.entity';

function makeQuery<T>(val: T) {
  const p = Promise.resolve(val);
  return Object.assign(p, {
    lean: () => ({
      exec: () => Promise.resolve(val),
    }),
    exec: () => Promise.resolve(val),
    sort: () => ({
      lean: () => ({
        exec: () => Promise.resolve(val),
      }),
      exec: () => Promise.resolve(val),
    }),
    select: () => ({
      lean: () => ({
        exec: () => Promise.resolve(val),
      }),
      exec: () => Promise.resolve(val),
    }),
  });
}

describe('DashboardService (Control Tower)', () => {
  let service: DashboardService;

  let mockProjectsRepo: any;
  let mockTasksRepo: any;
  let mockSiteInventoryRepo: any;
  let mockRequestsRepo: any;
  let mockInvoicesRepo: any;
  let mockMilestonesRepo: any;
  let mockAttendanceRepo: any;
  let mockUsersRepo: any;

  beforeEach(async () => {
    // 3 Test Projects
    const projects = [
      {
        id: 'proj-healthy',
        name: 'Tower Green (Healthy)',
        location: 'Sector 5, Salt Lake',
        accent_color: '#10B981',
        status: 'active',
      },
      {
        id: 'proj-at-risk',
        name: 'Tower Horizon (At-Risk)',
        location: 'New Town Action Area 2',
        accent_color: '#EF4444',
        status: 'active',
      },
      {
        id: 'proj-archived',
        name: 'Old Completed Site (Archived)',
        location: 'Rajarhat',
        accent_color: '#6B7280',
        status: 'archived',
      },
    ];

    // Tasks across projects
    const tasks = [
      // Healthy site: completed or non-overdue tasks
      {
        id: 'task-1',
        project_id: 'proj-healthy',
        title: 'Floor Tiling 101',
        status: 'completed',
        due_date: new Date('2026-01-10'),
        needs_follow_up: false,
      },
      {
        id: 'task-2',
        project_id: 'proj-healthy',
        title: 'Electrical Wiring 102',
        status: 'in_progress',
        due_date: new Date(Date.now() + 86400000 * 5), // future
        needs_follow_up: false,
      },
      // At-risk site: overdue tasks + open blocker
      {
        id: 'task-3',
        project_id: 'proj-at-risk',
        title: 'Slab Shuttering Level 4',
        status: 'in_progress',
        due_date: new Date(Date.now() - 86400000 * 3), // 3 days overdue
        needs_follow_up: false,
      },
      {
        id: 'task-4',
        project_id: 'proj-at-risk',
        title: 'Column Casting Block B',
        status: 'in_progress',
        due_date: new Date(Date.now() - 86400000 * 7), // 7 days overdue
        needs_follow_up: true, // escalated blocker!
        blocker_category: 'Equipment Breakdown',
      },
    ];

    // Inventories
    const inventory = [
      {
        project_id: 'proj-healthy',
        material_sku_id: 'sku-cement',
        current_qty: 250,
        low_stock_threshold: 20,
      },
      // At-risk site has out-of-stock and low-stock items
      {
        project_id: 'proj-at-risk',
        material_sku_id: 'sku-cement',
        current_qty: 0, // out of stock (Red)
        low_stock_threshold: 20,
      },
      {
        project_id: 'proj-at-risk',
        material_sku_id: 'sku-steel-12',
        current_qty: 5, // low stock (Amber)
        low_stock_threshold: 15,
      },
    ];

    // Material requests (pending POs)
    const requests = [
      {
        id: 'req-at-risk-1',
        project_id: 'proj-at-risk',
        item_name: 'Cement PPC (Ultratech)',
        quantity: 150,
        unit: 'Bags',
        status: 'pending',
        urgency: 'urgent',
        created_at: new Date(),
        notes: 'Urgent concrete pour foundation',
      },
    ];

    // Material Invoices (flagged OCR/damaged)
    const invoices = [
      {
        id: 'inv-at-risk-1',
        project_id: 'proj-at-risk',
        invoice_no: 'GST-CH-9901',
        vendor_name: 'Apex Steel Distributors',
        qty_received: 48,
        qty_damaged: 2,
        ocr_status: 'mismatch_flagged',
        payment_status: 'disputed',
        received_at: new Date(),
      },
    ];

    // Milestones with collision
    const collisionDate = new Date('2026-12-15T00:00:00.000Z');
    const milestones = [
      {
        id: 'm-1',
        project_id: 'proj-healthy',
        title: 'Tower Green: Foundation Complete',
        status: 'in_progress',
        start_date: new Date('2026-11-01'),
        target_date: collisionDate,
        order: 1,
      },
      {
        id: 'm-2',
        project_id: 'proj-at-risk',
        title: 'Tower Horizon: Ground Slab Pour',
        status: 'pending',
        start_date: new Date('2026-11-15'),
        target_date: collisionDate, // SAME DATE -> Collision!
        order: 1,
      },
    ];

    // Attendance records
    const today = new Date();
    const attendanceRecords = [
      {
        project_id: 'proj-healthy',
        contractor_name: 'Bengal Earthmovers',
        labourers_count: 10,
        mistris_count: 2,
        maati_kata_count: 5,
        santras_count: 0,
        date: today,
      },
      {
        project_id: 'proj-at-risk',
        contractor_name: 'Bengal Earthmovers', // Same contractor working on both sites!
        labourers_count: 8,
        mistris_count: 4,
        maati_kata_count: 2,
        santras_count: 1,
        date: today,
      },
      {
        project_id: 'proj-at-risk',
        contractor_name: 'Kolkata Masonry Syndicate',
        labourers_count: 12,
        mistris_count: 6,
        maati_kata_count: 0,
        santras_count: 3,
        date: today,
      },
    ];

    // Setup mocks
    mockProjectsRepo = {
      find: jest.fn().mockImplementation((filter: any) => {
        let res = [...projects];
        if (filter?.status?.$ne) {
          res = res.filter((p) => p.status !== filter.status.$ne);
        }
        return makeQuery(res);
      }),
    };

    mockTasksRepo = {
      find: jest.fn().mockImplementation((filter: any) => {
        let res = tasks.filter((t) => !filter?.project_id || t.project_id === filter.project_id);
        if (filter?.status?.$ne) {
          res = res.filter((t) => t.status !== filter.status.$ne);
        }
        if (filter?.due_date?.$lt) {
          res = res.filter((t) => t.due_date && t.due_date < filter.due_date.$lt);
        }
        if (filter?.needs_follow_up !== undefined) {
          res = res.filter((t) => t.needs_follow_up === filter.needs_follow_up);
        }
        return makeQuery(res);
      }),
    };

    mockSiteInventoryRepo = {
      find: jest.fn().mockImplementation((filter: any) => {
        const res = inventory.filter((i) => !filter?.project_id || i.project_id === filter.project_id);
        return makeQuery(res);
      }),
    };

    mockRequestsRepo = {
      find: jest.fn().mockImplementation((filter: any) => {
        let res = requests.filter((r) => !filter?.project_id || r.project_id === filter.project_id);
        if (filter?.status) {
          res = res.filter((r) => r.status === filter.status);
        }
        return makeQuery(res);
      }),
    };

    mockInvoicesRepo = {
      find: jest.fn().mockImplementation((filter: any) => {
        const res = invoices.filter((i) => !filter?.project_id || i.project_id === filter.project_id);
        return makeQuery(res);
      }),
    };

    mockMilestonesRepo = {
      find: jest.fn().mockImplementation((filter: any) => {
        let res = [...milestones];
        if (filter?.project_id?.$in) {
          res = res.filter((m) => filter.project_id.$in.includes(m.project_id));
        }
        return makeQuery(res);
      }),
    };

    mockAttendanceRepo = {
      find: jest.fn().mockImplementation((filter: any) => {
        const res = attendanceRecords.filter((a) => !filter?.project_id || a.project_id === filter.project_id);
        return makeQuery(res);
      }),
    };

    mockUsersRepo = {
      find: jest.fn().mockReturnValue(makeQuery([])),
    };

    const module: TestingModule = await Test.createTestingModule({
      providers: [
        DashboardService,
        { provide: getModelToken(Project.name), useValue: mockProjectsRepo },
        { provide: getModelToken(Task.name), useValue: mockTasksRepo },
        { provide: getModelToken(SiteInventory.name), useValue: mockSiteInventoryRepo },
        { provide: getModelToken(MaterialRequest.name), useValue: mockRequestsRepo },
        { provide: getModelToken(MaterialInvoice.name), useValue: mockInvoicesRepo },
        { provide: getModelToken(Milestone.name), useValue: mockMilestonesRepo },
        { provide: getModelToken(Attendance.name), useValue: mockAttendanceRepo },
        { provide: getModelToken(User.name), useValue: mockUsersRepo },
      ],
    }).compile();

    service = module.get<DashboardService>(DashboardService);
  });

  it('should be defined', () => {
    expect(service).toBeDefined();
  });

  describe('getControlTowerData', () => {
    it('omits archived projects and sorts at-risk project as #1 based on urgency score', async () => {
      const data = await service.getControlTowerData();

      expect(data).toBeDefined();
      expect(data.projects.length).toBe(2);

      // Verify archived site is completely omitted
      const archivedProject = data.projects.find((p) => p.project_id === 'proj-archived');
      expect(archivedProject).toBeUndefined();

      // Verify at-risk project sorts #1
      const topProject = data.projects[0];
      expect(topProject.project_id).toBe('proj-at-risk');
      expect(topProject.health_status).toBe('critical');
      expect(topProject.urgency_score).toBeGreaterThan(0);
      expect(topProject.overdue_tasks_count).toBe(2);
      expect(topProject.open_blockers_count).toBe(1);
      expect(topProject.red_stock_count).toBe(1);
      expect(topProject.amber_stock_count).toBe(1);
      expect(topProject.pending_pos_count).toBe(1);
      expect(topProject.flagged_invoices_count).toBe(1);

      // Verify healthy project is #2 with lower urgency score
      const secondProject = data.projects[1];
      expect(secondProject.project_id).toBe('proj-healthy');
      expect(secondProject.health_status).toBe('healthy');
      expect(secondProject.urgency_score).toBe(0);
    });

    it('aggregates Unified Approval Inbox with project tags and accent colors', async () => {
      const data = await service.getControlTowerData();

      expect(data.approval_inbox).toBeDefined();
      expect(data.approval_inbox.length).toBeGreaterThan(0);

      // Find pending material request item
      const poItem = data.approval_inbox.find((i) => i.type === 'material_request');
      expect(poItem).toBeDefined();
      expect(poItem?.project_id).toBe('proj-at-risk');
      expect(poItem?.project_name).toBe('Tower Horizon (At-Risk)');
      expect(poItem?.accent_color).toBe('#EF4444');

      // Find flagged invoice item
      const invoiceItem = data.approval_inbox.find((i) => i.type === 'invoice_mismatch');
      expect(invoiceItem).toBeDefined();
      expect(invoiceItem?.project_id).toBe('proj-at-risk');

      // Find blocker item
      const blockerItem = data.approval_inbox.find((i) => i.type === 'task_blocker');
      expect(blockerItem).toBeDefined();
      expect(blockerItem?.title).toContain('Blocker: Column Casting Block B');
    });

    it('aggregates cross-site milestones and detects scheduling collisions', async () => {
      const data = await service.getControlTowerData();

      expect(data.milestone_calendar.length).toBe(2);
      // Both milestones are scheduled for the exact same date across 2 different projects
      expect(data.milestone_calendar[0].has_collision).toBe(true);
      expect(data.milestone_calendar[1].has_collision).toBe(true);
    });

    it('accurately computes summary metrics', async () => {
      const data = await service.getControlTowerData();

      expect(data.summary.total_active_sites).toBe(2);
      expect(data.summary.critical_sites_count).toBe(1);
      expect(data.summary.healthy_sites_count).toBe(1);
      expect(data.summary.pending_approvals_count).toBe(3);
      // Total workers today = 17 (proj-healthy) + 15 (Bengal Earthmovers on at-risk) + 21 (Kolkata Masonry) = 53
      expect(data.summary.total_workers_today).toBe(53);
    });
  });

  describe('getContractorRollup', () => {
    it('aggregates total worker-days across multiple sites for floating contractors without double-counting', async () => {
      const rollup = await service.getContractorRollup();

      expect(rollup).toBeDefined();
      expect(rollup.length).toBe(2);

      // Bengal Earthmovers worked on BOTH proj-healthy and proj-at-risk
      const earthmovers = rollup.find((c) => c.contractor_name === 'Bengal Earthmovers');
      expect(earthmovers).toBeDefined();
      // Total workers = 17 (healthy) + 15 (at-risk) = 32
      expect(earthmovers?.total_workers).toBe(32);
      expect(earthmovers?.sites_count).toBe(2);
      expect(earthmovers?.projects.length).toBe(2);

      // Kolkata Masonry Syndicate worked on only 1 site
      const masonry = rollup.find((c) => c.contractor_name === 'Kolkata Masonry Syndicate');
      expect(masonry).toBeDefined();
      expect(masonry?.total_workers).toBe(21);
      expect(masonry?.sites_count).toBe(1);
    });
  });
});
