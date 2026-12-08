import { Test, TestingModule } from '@nestjs/testing';
import { getModelToken } from '@nestjs/mongoose';
import { NotificationsService } from './notifications.service';
import { UsersService } from '../users/users.service';
import { UserNotification } from './entities/user-notification.entity';

describe('NotificationsService', () => {
  let service: NotificationsService;
  let usersService: any;
  let mockUserNotificationRepo: any;

  beforeEach(async () => {
    usersService = {
      findTokensByRoles: jest.fn().mockResolvedValue(['token-1', 'token-2']),
      findUsersByRoles: jest.fn().mockResolvedValue([
        { id: 'u-1', name: 'Raju', fcm_token: 'tok-u1', fcm_tokens: ['tok-u1'] },
      ]),
      findUsersByIds: jest.fn().mockResolvedValue([
        { id: 'u-1', name: 'Raju', fcm_token: 'tok-u1', fcm_tokens: ['tok-u1'] },
        { id: 'u-2', name: 'Amit', fcm_token: null, fcm_tokens: [] },
      ]),
      extractUserTokens: jest.fn((user: any) =>
        user?.fcm_token ? [user.fcm_token] : [],
      ),
      removeInvalidFcmTokens: jest.fn().mockResolvedValue(undefined),
    };

    mockUserNotificationRepo = {
      insertMany: jest.fn().mockImplementation((docs: any[]) =>
        Promise.resolve(docs.map(d => ({ ...d, toObject: () => d }))),
      ),
      find: jest.fn().mockReturnValue({
        sort: jest.fn().mockReturnValue({
          limit: jest.fn().mockReturnValue({
            lean: jest.fn().mockReturnValue({
              exec: jest.fn().mockResolvedValue([]),
            }),
          }),
        }),
      }),
      countDocuments: jest.fn().mockResolvedValue(2),
      findOneAndUpdate: jest.fn().mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue({ id: 'n-1', user_id: 'u-1', is_read: true }),
        }),
      }),
      updateMany: jest.fn().mockReturnValue({
        exec: jest.fn().mockResolvedValue({ modifiedCount: 2 }),
      }),
    };

    const module: TestingModule = await Test.createTestingModule({
      providers: [
        NotificationsService,
        { provide: UsersService, useValue: usersService },
        { provide: getModelToken(UserNotification.name), useValue: mockUserNotificationRepo },
      ],
    }).compile();

    service = module.get<NotificationsService>(NotificationsService);
  });

  it('should be defined', () => {
    expect(service).toBeDefined();
  });

  it('routes instant critical alerts requesting instant_critical preference filter', async () => {
    const dispatchSpy = jest.spyOn<any, any>(service, 'dispatchMulticast').mockResolvedValue(undefined);

    await service.sendInstantCriticalAlert({
      title: 'CRITICAL BLOCKER',
      body: 'Concrete pour delayed due to pump malfunction',
      eventType: 'task_blocker',
      projectId: 'proj-1',
    });

    expect(usersService.findTokensByRoles).toHaveBeenCalledWith(
      ['super_admin', 'admin', 'site_manager'],
      undefined,
      'proj-1',
      'instant_critical',
    );
    expect(dispatchSpy).toHaveBeenCalledWith(
      'CRITICAL BLOCKER',
      'Concrete pour delayed due to pump malfunction',
      ['token-1', 'token-2'],
      expect.objectContaining({ priority: 'critical', event_type: 'task_blocker' }),
      'high',
    );
  });

  it('routes daily digest alerts requesting daily_digest preference filter', async () => {
    const dispatchSpy = jest.spyOn<any, any>(service, 'dispatchMulticast').mockResolvedValue(undefined);

    await service.sendDailyDigestAlert({
      title: '🌙 Evening Portfolio Briefing',
      body: '45 workers deployed across 3 sites.',
      digestId: 'digest-001',
    });

    expect(usersService.findTokensByRoles).toHaveBeenCalledWith(
      ['super_admin', 'admin'],
      undefined,
      undefined,
      'daily_digest',
    );
    expect(dispatchSpy).toHaveBeenCalledWith(
      '🌙 Evening Portfolio Briefing',
      '45 workers deployed across 3 sites.',
      ['token-1', 'token-2'],
      expect.objectContaining({ type: 'daily_digest', digest_id: 'digest-001' }),
      'normal',
    );
  });

  it('sends task assignment notifications to assigned users and persists inbox entries', async () => {
    const dispatchSpy = jest
      .spyOn<any, any>(service, 'dispatchMulticast')
      .mockResolvedValue({ successCount: 1, failureCount: 0, invalidTokens: [] });

    const res = await service.sendTaskAssignmentNotification({
      task: {
        id: 'task-42',
        title: 'Plastering 2nd Floor',
        priority: 'high',
        project_id: 'proj-1',
        flat_id: 'flat-201',
        project: { id: 'proj-1', name: 'Aster Greens' },
        flat: { id: 'flat-201', flat_number: '201' },
      },
      recipientUserIds: ['u-1', 'u-2'],
      assignedByUserId: 'admin-1',
      assignedByName: 'Chief Admin',
    });

    expect(res.recipientCount).toBe(2);
    expect(res.usersWithTokensCount).toBe(1);
    expect(res.usersWithoutTokensCount).toBe(1);
    expect(res.pushSentCount).toBe(1);
    expect(dispatchSpy).toHaveBeenCalledWith(
      '🔴 High-Priority Task Assigned',
      expect.stringContaining('Flat 201 • Aster Greens'),
      ['tok-u1'],
      expect.objectContaining({
        type: 'task_assigned',
        taskId: 'task-42',
        route: '/my-tasks?taskId=task-42',
      }),
      'high',
      'task_notifications',
    );
    expect(mockUserNotificationRepo.insertMany).toHaveBeenCalledWith(
      expect.arrayContaining([
        expect.objectContaining({ user_id: 'u-1', type: 'task_assigned', push_status: 'sent' }),
        expect.objectContaining({ user_id: 'u-2', type: 'task_assigned', push_status: 'no_token' }),
      ]),
    );
  });

  it('persists role-based notifications to inbox and routes critical alerts to critical_alerts channel', async () => {
    const dispatchSpy = jest
      .spyOn<any, any>(service, 'dispatchMulticast')
      .mockResolvedValue({ successCount: 1, failureCount: 0, invalidTokens: [] });

    await service.sendNotification(
      '🚨 Site Blocker Alert: Plastering (Aster Greens)',
      '[MATERIAL_SHORTAGE] Raju reported a blocker on "Plastering" for Flat 201 in Aster Greens.',
      ['super_admin', 'admin'],
      'worker-1',
      {
        route: '/projects/proj-1',
        taskId: 'task-42',
        type: 'task_blocker',
        priority: 'critical',
        actorName: 'Raju',
      },
      'proj-1',
    );

    expect(usersService.findUsersByRoles).toHaveBeenCalledWith(
      ['super_admin', 'admin'],
      'worker-1',
      'proj-1',
      'instant_critical',
      undefined,
    );
    expect(dispatchSpy).toHaveBeenCalledWith(
      '🚨 Site Blocker Alert: Plastering (Aster Greens)',
      expect.stringContaining('Flat 201 in Aster Greens'),
      ['tok-u1'],
      expect.objectContaining({ type: 'task_blocker', taskId: 'task-42' }),
      'high',
      'critical_alerts',
    );
    expect(mockUserNotificationRepo.insertMany).toHaveBeenCalledWith(
      expect.arrayContaining([
        expect.objectContaining({
          user_id: 'u-1',
          type: 'task_blocker',
          sender_name: 'Raju',
        }),
      ]),
    );
  });

  it('marks individual and all user notifications as read', async () => {
    const single = await service.markAsRead('n-1', 'u-1');
    expect(single.is_read).toBe(true);

    const all = await service.markAllAsRead('u-1');
    expect(all.updatedCount).toBe(2);
  });
});
