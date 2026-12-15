import { Test, TestingModule } from '@nestjs/testing';
import { ForbiddenException } from '@nestjs/common';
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
      sendTaskAssignmentNotification: jest.fn().mockResolvedValue({
        recipientCount: 1,
        pushSentCount: 1,
        pushFailureCount: 0,
        usersWithTokensCount: 1,
        usersWithoutTokensCount: 0,
        notifications: [],
      }),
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

  describe('task assignment notifications', () => {
    it('notifies assigned users when a task is created with assignees', async () => {
      mockTasksRepo.findOne.mockReturnValue({
        exec: jest.fn().mockResolvedValue(null),
      });

      await service.create(
        {
          title: 'Install Main Panel',
          projectId: 'proj-1',
          assignedUserIds: ['user-2', 'user-3'],
        },
        'admin-1',
      );

      expect(mockNotificationsService.sendTaskAssignmentNotification).toHaveBeenCalledWith(
        expect.objectContaining({
          task: expect.objectContaining({ title: 'Install Main Panel' }),
          recipientUserIds: ['user-2', 'user-3'],
          assignedByUserId: 'admin-1',
        }),
      );
      expect(mockNotificationsService.sendNotification).toHaveBeenCalledWith(
        'New Task Created',
        expect.any(String),
        ['super_admin', 'admin', 'site_manager', 'viewer'],
        'admin-1',
        expect.objectContaining({ route: '/projects/proj-1' }),
        'proj-1',
        ['user-2', 'user-3'],
      );
    });

    it('notifies only newly assigned users when updating task assignees', async () => {
      const existingTask = {
        id: 'task-99',
        title: 'Waterproofing Terrace',
        project_id: 'proj-1',
        assigned_to: 'user-2',
        assigned_user_ids: ['user-2'],
      };
      const updatedTask = {
        ...existingTask,
        assigned_to: 'user-2',
        assigned_user_ids: ['user-2', 'user-4'],
      };

      mockTasksRepo.findOne.mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue(existingTask),
        }),
      });
      mockTasksRepo.findOneAndUpdate.mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue(updatedTask),
        }),
      });

      await service.update(
        'task-99',
        { assignedUserIds: ['user-2', 'user-4'] },
        'admin-1',
        'admin',
      );

      expect(mockNotificationsService.sendTaskAssignmentNotification).toHaveBeenCalledTimes(1);
      expect(mockNotificationsService.sendTaskAssignmentNotification).toHaveBeenCalledWith(
        expect.objectContaining({
          recipientUserIds: ['user-4'],
          assignedByUserId: 'admin-1',
        }),
      );
    });

    it('does not send assignment notification when assignees did not change', async () => {
      const existingTask = {
        id: 'task-100',
        title: 'Brick Masonry',
        project_id: 'proj-1',
        assigned_to: 'user-2',
        assigned_user_ids: ['user-2'],
      };

      mockTasksRepo.findOne.mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue(existingTask),
        }),
      });
      mockTasksRepo.findOneAndUpdate.mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue({ ...existingTask, status: 'in_progress' }),
        }),
      });

      await service.update('task-100', { status: 'in_progress' }, 'admin-1', 'admin');
      expect(mockNotificationsService.sendTaskAssignmentNotification).not.toHaveBeenCalled();
    });
  });

  describe('batchRemove', () => {
    it('deletes matching tasks and their attachments', async () => {
      mockTasksRepo.find.mockReturnValue({
        select: jest.fn().mockReturnValue({
          lean: jest.fn().mockReturnValue({
            exec: jest.fn().mockResolvedValue([
              { id: 't1', _id: 'mongo-1' },
              { id: 't2', _id: 'mongo-2' },
            ]),
          }),
        }),
      });
      mockTasksRepo.deleteMany = jest.fn().mockReturnValue({
        exec: jest.fn().mockResolvedValue({ deletedCount: 2 }),
      });
      mockAttachmentsRepo.deleteMany = jest.fn().mockReturnValue({
        exec: jest.fn().mockResolvedValue({ deletedCount: 3 }),
      });

      const res = await service.batchRemove(['t1', 't2', 't1']);

      expect(res).toEqual({ deletedCount: 2 });
      expect(mockTasksRepo.deleteMany).toHaveBeenCalledTimes(1);
      expect(mockAttachmentsRepo.deleteMany).toHaveBeenCalledWith({
        task_id: { $in: ['t1', 'mongo-1', 't2', 'mongo-2'] },
      });
    });

    it('returns deletedCount 0 for empty input', async () => {
      mockTasksRepo.deleteMany = jest.fn();
      const res = await service.batchRemove([]);
      expect(res).toEqual({ deletedCount: 0 });
      expect(mockTasksRepo.deleteMany).not.toHaveBeenCalled();
    });
  });

  describe('admin-only task assignment enforcement', () => {
    it('rejects site_manager creating a task with assignees', async () => {
      mockTasksRepo.findOne.mockReturnValue({
        exec: jest.fn().mockResolvedValue(null),
      });

      await expect(
        service.create(
          {
            title: 'Assign check',
            projectId: 'proj-1',
            assignedUserIds: ['user-2'],
          },
          'mgr-1',
          'site_manager',
        ),
      ).rejects.toThrow(ForbiddenException);
    });

    it('allows site_manager creating a task without assignees', async () => {
      mockTasksRepo.findOne.mockReturnValue({
        exec: jest.fn().mockResolvedValue(null),
      });

      const res = await service.create(
        {
          title: 'Unassigned field task',
          projectId: 'proj-1',
          assignedUserIds: [],
          assignedTo: null,
        },
        'mgr-1',
        'site_manager',
      );
      expect(res.title).toBe('Unassigned field task');
    });

    it('rejects site_manager changing task assignees on update', async () => {
      const existingTask = {
        id: 'task-55',
        title: 'Plastering',
        project_id: 'proj-1',
        assigned_to: 'user-2',
        assigned_user_ids: ['user-2'],
      };
      mockTasksRepo.findOne.mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue(existingTask),
        }),
      });

      await expect(
        service.update(
          'task-55',
          { assignedUserIds: ['user-2', 'user-3'] },
          'mgr-1',
          'site_manager',
        ),
      ).rejects.toThrow(ForbiddenException);
    });

    it('allows site_manager updating status while keeping existing assignees unchanged', async () => {
      const existingTask = {
        id: 'task-55',
        title: 'Plastering',
        project_id: 'proj-1',
        assigned_to: 'user-2',
        assigned_user_ids: ['user-2'],
      };
      mockTasksRepo.findOne.mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue(existingTask),
        }),
      });
      mockTasksRepo.findOneAndUpdate.mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue({ ...existingTask, status: 'completed' }),
        }),
      });

      const updated = await service.update(
        'task-55',
        { status: 'completed', assignedUserIds: ['user-2'] },
        'mgr-1',
        'site_manager',
      );
      expect(updated.status).toBe('completed');
    });
  });
});
