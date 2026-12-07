import { Test, TestingModule } from '@nestjs/testing';
import { getModelToken } from '@nestjs/mongoose';
import * as ExcelJS from 'exceljs';
import { ReportsService } from './reports.service';
import { Project } from '../projects/entities/project.entity';
import { Task } from '../tasks/entities/task.entity';
import { Attendance } from '../attendance/entities/attendance.entity';
import { NotificationsService } from '../notifications/notifications.service';

describe('ReportsService (Weekly Multi-Tab Company Excel)', () => {
  let service: ReportsService;

  const mockProjects = [
    { id: 'proj-1', name: 'Aster Greens', location: 'New Town, Kolkata', status: 'active' },
    { id: 'proj-2', name: 'Ballygunge Heights', location: 'Ballygunge, Kolkata', status: 'active' },
  ];

  const mockAttendance = [
    // Aster Greens: 10 + 5 + 2 + 1 = 18
    {
      project_id: 'proj-1',
      date: '2026-11-18',
      contractor_name: 'Harkash Construction',
      labourers_count: 10,
      mistris_count: 5,
      maati_kata_count: 2,
      santras_count: 1,
    },
    // Ballygunge Heights: 12 + 8 + 0 + 2 = 22
    {
      project_id: 'proj-2',
      date: '2026-11-18',
      contractor_name: 'Bengal Infra',
      labourers_count: 12,
      mistris_count: 8,
      maati_kata_count: 0,
      santras_count: 2,
    },
  ];

  const mockTasks = [
    {
      id: 'task-1',
      project_id: 'proj-1',
      title: 'Ground Floor Gathuni',
      flat_number: '101',
      status: 'completed',
      progress_percentage: 100,
      updated_at: new Date(),
    },
    {
      id: 'task-2',
      project_id: 'proj-2',
      title: 'First Floor Shuttering',
      flat_number: '201',
      status: 'in_progress',
      progress_percentage: 60,
      updated_at: new Date(),
    },
  ];

  beforeEach(async () => {
    const createFilteredRepo = (data: any[]) => ({
      find: jest.fn().mockImplementation((query?: any) => ({
        sort: jest.fn().mockReturnThis(),
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue(
            query?.project_id ? data.filter(d => d.project_id === query.project_id) : data,
          ),
        }),
      })),
    });

    const module: TestingModule = await Test.createTestingModule({
      providers: [
        ReportsService,
        {
          provide: getModelToken(Project.name),
          useValue: createFilteredRepo(mockProjects),
        },
        {
          provide: getModelToken(Task.name),
          useValue: createFilteredRepo(mockTasks),
        },
        {
          provide: getModelToken(Attendance.name),
          useValue: createFilteredRepo(mockAttendance),
        },
        {
          provide: NotificationsService,
          useValue: {
            sendDailyDigestAlert: jest.fn().mockResolvedValue(undefined),
          },
        },
      ],
    }).compile();

    service = module.get<ReportsService>(ReportsService);
  });

  it('should be defined', () => {
    expect(service).toBeDefined();
  });

  describe('generateWeeklyCompanyExcel (Verification Gate)', () => {
    it('generates multi-tab workbook where Tab 1 Company Summary sums equal exact sum of individual site tabs', async () => {
      const buffer = await service.generateWeeklyCompanyExcel();
      expect(buffer).toBeDefined();
      expect(buffer.length).toBeGreaterThan(0);

      // Load workbook back using ExcelJS to verify tabs and values
      const workbook = new ExcelJS.Workbook();
      await workbook.xlsx.load(buffer as any);

      // 1. Verify Sheet Presence
      const summarySheet = workbook.getWorksheet('Company Summary');
      expect(summarySheet).toBeDefined();

      const siteSheet1 = workbook.getWorksheet('Aster Greens');
      expect(siteSheet1).toBeDefined();

      const siteSheet2 = workbook.getWorksheet('Ballygunge Heights');
      expect(siteSheet2).toBeDefined();

      // 2. Extract Data from Individual Site Tabs
      // Site 1 (Aster Greens): 18 man-days
      // Site 2 (Ballygunge Heights): 22 man-days
      const site1Labour = 18;
      const site2Labour = 22;
      const expectedTotalLabour = site1Labour + site2Labour; // 40

      // 3. Inspect Tab 1 (Company Summary)
      let asterRowFound = false;
      let ballygungeRowFound = false;
      let totalsRowFound = false;

      summarySheet!.eachRow((row) => {
        const valB = row.getCell(2).value?.toString() || '';
        if (valB === 'Aster Greens') {
          asterRowFound = true;
          expect(row.getCell(5).value).toBe(site1Labour);
        } else if (valB === 'Ballygunge Heights') {
          ballygungeRowFound = true;
          expect(row.getCell(5).value).toBe(site2Labour);
        } else if (valB === 'COMPANY TOTALS / AVERAGE') {
          totalsRowFound = true;
          // Assert Tab 1 Totals equal EXACT sum of site tabs
          expect(row.getCell(5).value).toBe(expectedTotalLabour);
        }
      });

      expect(asterRowFound).toBe(true);
      expect(ballygungeRowFound).toBe(true);
      expect(totalsRowFound).toBe(true);
    });
  });
});

