import { Test, TestingModule } from '@nestjs/testing';
import { getModelToken } from '@nestjs/mongoose';
import { AttendanceService } from './attendance.service';
import { Attendance } from './entities/attendance.entity';
import { User } from '../users/entities/user.entity';

describe('AttendanceService', () => {
  let service: AttendanceService;
  let mockAttendanceRepo: any;
  let mockUserRepo: any;

  beforeEach(async () => {
    mockAttendanceRepo = {
      findOne: jest.fn(),
      insertMany: jest.fn().mockResolvedValue([]),
      find: jest.fn().mockReturnValue({
        sort: jest.fn().mockReturnValue({
          lean: jest.fn().mockReturnValue({
            exec: jest.fn().mockResolvedValue([]),
          }),
        }),
      }),
    };

    mockUserRepo = {
      find: jest.fn().mockReturnValue({
        select: jest.fn().mockReturnValue({
          lean: jest.fn().mockReturnValue({
            exec: jest.fn().mockResolvedValue([]),
          }),
        }),
      }),
    };

    const module: TestingModule = await Test.createTestingModule({
      providers: [
        AttendanceService,
        { provide: getModelToken(Attendance.name), useValue: mockAttendanceRepo },
        { provide: getModelToken(User.name), useValue: mockUserRepo },
      ],
    }).compile();

    service = module.get<AttendanceService>(AttendanceService);
  });

  it('should be defined', () => {
    expect(service).toBeDefined();
  });

  describe('createBulk idempotency', () => {
    it('should skip duplicate records when client_sync_id already exists in DB', async () => {
      mockAttendanceRepo.findOne.mockImplementation(({ client_sync_id }: any) => {
        return {
          exec: jest.fn().mockResolvedValue(
            client_sync_id === 'sync-dup-1' ? { id: 'existing-att-1', client_sync_id } : null,
          ),
        };
      });

      await service.createBulk(
        {
          siteAddress: 'Plot 42',
          projectId: 'proj-1',
          records: [
            { contractor_name: 'Contractor A', labourers_count: 5, client_sync_id: 'sync-dup-1' },
            { contractor_name: 'Contractor B', labourers_count: 3, client_sync_id: 'sync-new-2' },
          ],
        },
        'user-1',
      );

      expect(mockAttendanceRepo.insertMany).toHaveBeenCalledTimes(1);
      const inserted = mockAttendanceRepo.insertMany.mock.calls[0][0];
      expect(inserted.length).toBe(1);
      expect(inserted[0].contractor_name).toBe('Contractor B');
      expect(inserted[0].client_sync_id).toBe('sync-new-2');
    });

    it('should insert all records when no client_sync_id matches', async () => {
      mockAttendanceRepo.findOne.mockReturnValue({
        exec: jest.fn().mockResolvedValue(null),
      });

      await service.createBulk(
        {
          siteAddress: 'Plot 42',
          projectId: 'proj-1',
          records: [
            { contractor_name: 'Contractor A', labourers_count: 5, client_sync_id: 'sync-1' },
            { contractor_name: 'Contractor B', labourers_count: 3, client_sync_id: 'sync-2' },
          ],
        },
        'user-1',
      );

      expect(mockAttendanceRepo.insertMany).toHaveBeenCalledTimes(1);
      const inserted = mockAttendanceRepo.insertMany.mock.calls[0][0];
      expect(inserted.length).toBe(2);
    });
  });
});
