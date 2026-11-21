import { Test, TestingModule } from '@nestjs/testing';
import { getModelToken } from '@nestjs/mongoose';
import { ConfigService } from '@nestjs/config';
import { DailyDigestService } from './daily-digest.service';
import { DailyDigest } from './entities/daily-digest.entity';
import { Project } from '../projects/entities/project.entity';
import { Task } from '../tasks/entities/task.entity';
import { Attendance } from '../attendance/entities/attendance.entity';
import { TaskAttachment } from '../tasks/entities/task-attachment.entity';
import { ProjectImage } from '../projects/entities/project-image.entity';
import { SiteInventory } from '../materials/entities/site-inventory.entity';
import { MaterialRequest } from '../materials/entities/material-request.entity';
import { MaterialInvoice } from '../materials/entities/material-invoice.entity';
import { NotificationsService } from './notifications.service';

describe('DailyDigestService', () => {
  let service: DailyDigestService;
  let notifService: any;

  const mockProjects = [
    { id: 'proj-1', name: 'Aster Greens', status: 'active' },
    { id: 'proj-2', name: 'Ballygunge Heights', status: 'active' },
  ];

  const mockAttendance = [
    {
      project_id: 'proj-1',
      labourers_count: 8,
      mistris_count: 4,
      maati_kata_count: 2,
      santras_count: 1,
    },
    {
      project_id: 'proj-2',
      labourers_count: 10,
      mistris_count: 5,
      maati_kata_count: 0,
      santras_count: 0,
    },
  ];

  beforeEach(async () => {
    class MockDigestDoc {
      constructor(public data: any) {
        Object.assign(this, data);
      }
      async save() {
        return {
          id: 'digest-123',
          toObject: () => ({ id: 'digest-123', ...this.data }),
          ...this.data,
        };
      }
      static findOne = jest.fn().mockReturnValue({
        sort: jest.fn().mockReturnValue({
          lean: jest.fn().mockReturnValue({
            exec: jest.fn().mockResolvedValue({
              id: 'digest-prev',
              date: '2026-11-18',
              title: 'Portfolio Briefing — 2026-11-18',
              summary: 'Operations running smoothly.',
            }),
          }),
        }),
      });
    }

    const createFindMock = (data: any[]) => ({
      find: jest.fn().mockReturnValue({
        select: jest.fn().mockReturnThis(),
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue(data),
        }),
      }),
      countDocuments: jest.fn().mockResolvedValue(data.length),
    });

    notifService = {
      sendDailyDigestAlert: jest.fn().mockResolvedValue(undefined),
    };

    const module: TestingModule = await Test.createTestingModule({
      providers: [
        DailyDigestService,
        {
          provide: getModelToken(DailyDigest.name),
          useValue: MockDigestDoc,
        },
        {
          provide: getModelToken(Project.name),
          useValue: createFindMock(mockProjects),
        },
        {
          provide: getModelToken(Task.name),
          useValue: createFindMock([]),
        },
        {
          provide: getModelToken(Attendance.name),
          useValue: createFindMock(mockAttendance),
        },
        {
          provide: getModelToken(TaskAttachment.name),
          useValue: { countDocuments: jest.fn().mockResolvedValue(4) },
        },
        {
          provide: getModelToken(ProjectImage.name),
          useValue: { countDocuments: jest.fn().mockResolvedValue(2) },
        },
        {
          provide: getModelToken(SiteInventory.name),
          useValue: createFindMock([]),
        },
        {
          provide: getModelToken(MaterialRequest.name),
          useValue: createFindMock([]),
        },
        {
          provide: getModelToken(MaterialInvoice.name),
          useValue: createFindMock([]),
        },
        {
          provide: NotificationsService,
          useValue: notifService,
        },
        {
          provide: ConfigService,
          useValue: {
            get: jest.fn().mockReturnValue(''), // Empty API key to test deterministic fallback
          },
        },
      ],
    }).compile();

    service = module.get<DailyDigestService>(DailyDigestService);
  });

  it('should be defined', () => {
    expect(service).toBeDefined();
  });

  it('synthesizes daily operations into an executive briefing and dispatches push alert', async () => {
    const digest = await service.generateAndDispatchDigest('2026-11-19');
    expect(digest).toBeDefined();
    expect(digest.date).toBe('2026-11-19');
    expect(digest.metrics.total_crew).toBe(30); // (8+4+2+1) + (10+5+0+0) = 15 + 15 = 30
    expect(digest.metrics.photos_uploaded).toBe(6); // 4 + 2
    expect(digest.summary).toContain('Across 2 active projects');
    expect(notifService.sendDailyDigestAlert).toHaveBeenCalledWith(
      expect.objectContaining({
        title: expect.stringContaining('8:00 PM Briefing'),
      }),
    );
  });
});
