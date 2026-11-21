import { Test, TestingModule } from '@nestjs/testing';
import { getModelToken } from '@nestjs/mongoose';
import { TasksService } from './tasks.service';
import { Task, TaskStatus } from './entities/task.entity';
import { TaskAttachment } from './entities/task-attachment.entity';
import { Project } from '../projects/entities/project.entity';
import { Flat } from '../flats/entities/flat.entity';
import { User } from '../users/entities/user.entity';
import { NotificationsService } from '../notifications/notifications.service';
import { TranslationService } from '../translation/translation.service';

describe('TasksService', () => {
  let service: TasksService;
  let mockTasksRepo: any;
  let mockAttachmentsRepo: any;
  let mockProjectsRepo: any;
  let mockFlatsRepo: any;
  let mockUsersRepo: any;
  let mockNotificationsService: any;
  let mockTranslationService: any;

  beforeEach(async () => {
    mockTasksRepo = function (data: any) {
      return {
        ...data,
        save: jest.fn().mockResolvedValue(data),
        toObject: jest.fn().mockReturnValue(data),
      };
    };
    mockTasksRepo.findOne = jest.fn();
    mockTasksRepo.findOneAndUpdate = jest.fn().mockReturnValue({
      exec: jest.fn().mockResolvedValue({}),
      lean: jest.fn().mockReturnValue({
        exec: jest.fn().mockResolvedValue({}),
      }),
    });
    mockTasksRepo.find = jest.fn().mockReturnValue({
      sort: jest.fn().mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue([]),
        }),
      }),
    });

    mockAttachmentsRepo = function (data: any) {
      return {
        ...data,
        save: jest.fn().mockResolvedValue(data),
      };
    };
    mockAttachmentsRepo.findOne = jest.fn();
    mockAttachmentsRepo.countDocuments = jest.fn().mockReturnValue({
      exec: jest.fn().mockResolvedValue(0),
    });

    mockProjectsRepo = {
      findOne: jest.fn().mockReturnValue({
        exec: jest.fn().mockResolvedValue({ id: 'proj-1', daily_media_limit: 5 }),
      }),
      find: jest.fn().mockReturnValue({
        select: jest.fn().mockReturnValue({
          lean: jest.fn().mockReturnValue({
            exec: jest.fn().mockResolvedValue([]),
          }),
        }),
      }),
    };

    mockFlatsRepo = {
      find: jest.fn().mockReturnValue({
        select: jest.fn().mockReturnValue({
          lean: jest.fn().mockReturnValue({
            exec: jest.fn().mockResolvedValue([]),
          }),
        }),
      }),
    };

    mockUsersRepo = {
      find: jest.fn().mockReturnValue({
        select: jest.fn().mockReturnValue({
          lean: jest.fn().mockReturnValue({
            exec: jest.fn().mockResolvedValue([]),
          }),
        }),
      }),
    };

    mockNotificationsService = {
      sendNotification: jest.fn().mockResolvedValue(undefined),
    };

    mockTranslationService = {
      translateText: jest.fn().mockResolvedValue({}),
    };

    const module: TestingModule = await Test.createTestingModule({
      providers: [
        TasksService,
        { provide: getModelToken(Task.name), useValue: mockTasksRepo },
        { provide: getModelToken(TaskAttachment.name), useValue: mockAttachmentsRepo },
        { provide: getModelToken(Project.name), useValue: mockProjectsRepo },
        { provide: getModelToken(Flat.name), useValue: mockFlatsRepo },
        { provide: getModelToken(User.name), useValue: mockUsersRepo },
        { provide: NotificationsService, useValue: mockNotificationsService },
        { provide: TranslationService, useValue: mockTranslationService },
      ],
    }).compile();

    service = module.get<TasksService>(TasksService);
  });

  it('should be defined', () => {
    expect(service).toBeDefined();
  });

  describe('create idempotency', () => {
    it('should return existing task when client_sync_id already exists', async () => {
      const existingTask = {
        id: 'task-100',
        title: 'Existing Task',
        client_sync_id: 'sync-task-1',
        status: TaskStatus.TODO,
      };
      mockTasksRepo.findOne.mockReturnValue({
        exec: jest.fn().mockResolvedValue(existingTask),
      });

      const res = await service.create({
        title: 'Existing Task',
        projectId: 'proj-1',
        client_sync_id: 'sync-task-1',
      });

      expect(res.id).toBe('task-100');
      expect(mockNotificationsService.sendNotification).not.toHaveBeenCalled();
    });

    it('should create new task with progress and dependency attributes when client_sync_id is new', async () => {
      mockTasksRepo.findOne.mockReturnValue({
        exec: jest.fn().mockResolvedValue(null),
      });

      const res = await service.create(
        {
          title: 'Wiring conduits',
          projectId: 'proj-1',
          prerequisite_task_id: 'pre-1',
          progress_pct: 25,
          target_qty: 100,
          completed_qty: 25,
          unit: 'mtr',
          blocker_category: 'material_shortage',
          client_sync_id: 'sync-task-2',
        },
        'user-1',
      );

      expect(res.title).toBe('Wiring conduits');
      expect(res.progress_pct).toBe(25);
      expect(res.client_sync_id).toBe('sync-task-2');
      expect(mockNotificationsService.sendNotification).toHaveBeenCalled();
    });
  });

  describe('blocker escalation in addNote and update', () => {
    it('should trigger FCM alert when note has needs_follow_up and blocker_category', async () => {
      const taskObj: any = {
        id: 'task-1',
        title: 'Living Room Flooring',
        project_id: 'proj-1',
        notes: [],
        needs_follow_up: false,
      };
      taskObj.save = jest.fn().mockResolvedValue(taskObj);
      taskObj.toObject = jest.fn().mockReturnValue({
        id: 'task-1',
        title: 'Living Room Flooring',
        project_id: 'proj-1',
        notes: [],
        needs_follow_up: true,
      });
      mockTasksRepo.findOne.mockResolvedValue(taskObj);

      await service.addNote(
        'task-1',
        {
          content: 'Ran out of adhesive cement bags',
          needs_follow_up: true,
          blocker_category: 'material_shortage',
        },
        { id: 'user-1', name: 'Raju Mistri', role: 'site_manager' },
      );

      expect(mockNotificationsService.sendNotification).toHaveBeenCalledWith(
        expect.stringContaining('Site Blocker Alert'),
        expect.stringContaining('MATERIAL_SHORTAGE'),
        ['super_admin', 'admin'],
        'user-1',
        expect.any(Object),
        'proj-1',
      );
    });
  });

  describe('addAttachment idempotency', () => {
    it('should return existing attachment when client_sync_id exists', async () => {
      mockTasksRepo.findOne.mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue({ id: 'task-1', project_id: 'proj-1' }),
        }),
      });

      mockAttachmentsRepo.findOne.mockReturnValue({
        exec: jest.fn().mockResolvedValue({
          id: 'att-1',
          url: 'https://cloudinary.com/pic.jpg',
          client_sync_id: 'sync-att-1',
        }),
      });

      const res = await service.addAttachment('task-1', {
        url: 'https://cloudinary.com/pic.jpg',
        client_sync_id: 'sync-att-1',
      });

      expect(res.id).toBe('att-1');
    });
  });
});
