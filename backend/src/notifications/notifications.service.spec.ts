import { Test, TestingModule } from '@nestjs/testing';
import { NotificationsService } from './notifications.service';
import { UsersService } from '../users/users.service';

describe('NotificationsService (Tiered Routing)', () => {
  let service: NotificationsService;
  let usersService: any;

  beforeEach(async () => {
    usersService = {
      findTokensByRoles: jest.fn().mockResolvedValue(['token-1', 'token-2']),
    };

    const module: TestingModule = await Test.createTestingModule({
      providers: [
        NotificationsService,
        { provide: UsersService, useValue: usersService },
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
});
