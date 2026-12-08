import { Test, TestingModule } from '@nestjs/testing';
import { getModelToken } from '@nestjs/mongoose';
import { BadRequestException, NotFoundException } from '@nestjs/common';
import { TaskRemindersService } from './task-reminders.service';
import { NotificationsService } from './notifications.service';
import { UsersService } from '../users/users.service';
import { Task, TaskStatus } from '../tasks/entities/task.entity';
import { Project } from '../projects/entities/project.entity';
import { Flat } from '../flats/entities/flat.entity';

describe('TaskRemindersService', () => {
  let service: TaskRemindersService;
  let mockTaskRepo: any;
  let mockProjectRepo: any;
  let mockFlatRepo: any;
  let mockUsersService: any;
  let mockNotificationsService: any;

  const sampleTasks = [
    {
      id: 't-1',
      title: 'Pour Concrete Slab',
      status: TaskStatus.TODO,
      priority: 'high',
      due_date: new Date('2025-01-01T00:00:00Z'), // overdue
      project_id: 'proj-1',
      flat_id: 'flat-1',
      assigned_to: 'u-1',
      assigned_user_ids: ['u-1'],
      needs_follow_up: false,
    },
    {
      id: 't-2',
      title: 'Electrical Conduits',
      status: TaskStatus.IN_PROGRESS,
      priority: 'medium',
      due_date: null,
      project_id: 'proj-1',
      flat_id: 'flat-2',
      assigned_to: 'u-1',
      assigned_user_ids: ['u-1', 'u-2'],
      needs_follow_up: false,
    },
  ];

  const sampleUsers = [
    { id: 'u-1', name: 'Raju', role: 'site_manager', phone: '+919000000001', fcm_token: 'tok-1', fcm_tokens: ['tok-1'] },
    { id: 'u-2', name: 'Amit', role: 'viewer', email: 'amit@test.com', fcm_token: null, fcm_tokens: [] },
  ];

  beforeEach(async () => {
    const leanExec = (val: any) => ({
      lean: jest.fn().mockReturnValue({
        exec: jest.fn().mockResolvedValue(val),
      }),
    });

    mockTaskRepo = {
      findOne: jest.fn().mockReturnValue(leanExec(sampleTasks[0])),
      find: jest.fn().mockReturnValue({
        sort: jest.fn().mockReturnValue(leanExec(sampleTasks)),
      }),
    };

    mockProjectRepo = {
      find: jest.fn().mockReturnValue({
        select: jest.fn().mockReturnValue(
          leanExec([{ id: 'proj-1', name: 'Aster Greens' }]),
        ),
      }),
    };

    mockFlatRepo = {
      find: jest.fn().mockReturnValue({
        select: jest.fn().mockReturnValue(
          leanExec([
            { id: 'flat-1', flat_number: '101' },
            { id: 'flat-2', flat_number: '102' },
          ]),
        ),
      }),
    };

    mockUsersService = {
      findUsersByIds: jest.fn().mockImplementation((ids: string[]) =>
        Promise.resolve(sampleUsers.filter(u => ids.includes(u.id))),
      ),
      extractUserTokens: jest.fn((u: any) => (u?.fcm_token ? [u.fcm_token] : [])),
      findOne: jest.fn().mockResolvedValue({ id: 'admin-1', name: 'Super Boss' }),
    };

    mockNotificationsService = {
      sendToUsers: jest.fn().mockImplementation((opts: any) =>
        Promise.resolve({
          recipientCount: opts.userIds.length,
          pushSentCount: opts.userIds.includes('u-1') ? 1 : 0,
          pushFailureCount: 0,
          usersWithTokensCount: opts.userIds.includes('u-1') ? 1 : 0,
          usersWithoutTokensCount: opts.userIds.includes('u-2') ? 1 : 0,
          notifications: [
            {
              id: `notif-${opts.userIds[0]}`,
              push_status: opts.userIds.includes('u-1') ? 'sent' : 'no_token',
            },
          ],
        }),
      ),
    };

    const module: TestingModule = await Test.createTestingModule({
      providers: [
        TaskRemindersService,
        { provide: getModelToken(Task.name), useValue: mockTaskRepo },
        { provide: getModelToken(Project.name), useValue: mockProjectRepo },
        { provide: getModelToken(Flat.name), useValue: mockFlatRepo },
        { provide: UsersService, useValue: mockUsersService },
        { provide: NotificationsService, useValue: mockNotificationsService },
      ],
    }).compile();

    service = module.get<TaskRemindersService>(TaskRemindersService);
  });

  it('previews assigned recipients grouped by their own tasks', async () => {
    const preview = await service.previewReminders({ status: 'pending' });
    expect(preview.totalMatchingTasks).toBe(2);
    expect(preview.totalAssignedUsers).toBe(2);
    expect(preview.usersWithPushEnabled).toBe(1);

    const raju = preview.recipients.find(r => r.userId === 'u-1');
    const amit = preview.recipients.find(r => r.userId === 'u-2');
    expect(raju?.taskCount).toBe(2);
    expect(raju?.overdueCount).toBe(1);
    expect(amit?.taskCount).toBe(1);
    expect(amit?.tasks[0].title).toBe('Electrical Conduits');
  });

  it('sends personalized reminders to all assignees based only on their assigned tasks', async () => {
    const result = await service.sendReminders(
      { mode: 'all', customMessage: 'Please update before 6 PM' },
      { id: 'admin-1', name: 'Boss Admin', role: 'super_admin' },
    );

    expect(result.success).toBe(true);
    expect(result.notifiedUsersCount).toBe(2);
    expect(result.tasksCount).toBe(2);
    expect(result.pushSentCount).toBe(1);
    expect(result.usersWithoutPushTokenCount).toBe(1);

    expect(mockNotificationsService.sendToUsers).toHaveBeenCalledTimes(2);
    expect(mockNotificationsService.sendToUsers).toHaveBeenCalledWith(
      expect.objectContaining({
        userIds: ['u-1'],
        type: 'task_reminder',
        taskIds: ['t-1', 't-2'],
        body: expect.stringContaining('Flat 101 • Aster Greens'),
      }),
    );
    expect(mockNotificationsService.sendToUsers).toHaveBeenCalledWith(
      expect.objectContaining({
        userIds: ['u-1'],
        body: expect.stringContaining('Please update before 6 PM'),
      }),
    );
    expect(mockNotificationsService.sendToUsers).toHaveBeenCalledWith(
      expect.objectContaining({
        userIds: ['u-2'],
        type: 'task_reminder',
        taskIds: ['t-2'],
        body: expect.stringContaining('Flat 102 • Aster Greens'),
      }),
    );
  });

  it('sends a single-task reminder only to the task assignee(s)', async () => {
    const result = await service.sendReminders(
      { mode: 'task', taskId: 't-1' },
      { id: 'admin-1', name: 'Boss Admin', role: 'admin' },
    );

    expect(result.notifiedUsersCount).toBe(1);
    expect(mockNotificationsService.sendToUsers).toHaveBeenCalledWith(
      expect.objectContaining({
        userIds: ['u-1'],
        taskId: 't-1',
        route: '/my-tasks?taskId=t-1',
      }),
    );
  });

  it('throws BadRequestException when sending reminder on an unassigned task', async () => {
    mockTaskRepo.findOne.mockReturnValue({
      lean: jest.fn().mockReturnValue({
        exec: jest.fn().mockResolvedValue({
          id: 't-unassigned',
          title: 'Unassigned Work',
          assigned_to: null,
          assigned_user_ids: [],
        }),
      }),
    });

    await expect(
      service.sendReminders({ mode: 'task', taskId: 't-unassigned' }, { id: 'admin-1' }),
    ).rejects.toThrow(BadRequestException);
  });

  it('throws NotFoundException when taskId does not exist', async () => {
    mockTaskRepo.findOne.mockReturnValue({
      lean: jest.fn().mockReturnValue({
        exec: jest.fn().mockResolvedValue(null),
      }),
    });

    await expect(
      service.sendReminders({ mode: 'task', taskId: 'missing' }, { id: 'admin-1' }),
    ).rejects.toThrow(NotFoundException);
  });
});
