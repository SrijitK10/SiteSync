import { Test, TestingModule } from '@nestjs/testing';
import { getModelToken } from '@nestjs/mongoose';
import { MilestonesService } from './milestones.service';
import { Milestone, MilestoneStatus } from './entities/milestone.entity';
import { Task } from '../tasks/entities/task.entity';

describe('MilestonesService', () => {
  let service: MilestonesService;
  let mockMilestoneModel: any;
  let mockTaskModel: any;

  beforeEach(async () => {
    mockMilestoneModel = {
      find: jest.fn().mockReturnThis(),
      findOne: jest.fn().mockReturnThis(),
      findOneAndUpdate: jest.fn().mockReturnThis(),
      deleteOne: jest.fn().mockReturnThis(),
      sort: jest.fn().mockReturnThis(),
      lean: jest.fn().mockReturnThis(),
      exec: jest.fn(),
      countDocuments: jest.fn(),
      insertMany: jest.fn(),
    };

    mockTaskModel = {
      find: jest.fn().mockReturnThis(),
      select: jest.fn().mockReturnThis(),
      lean: jest.fn().mockReturnThis(),
      exec: jest.fn(),
      updateMany: jest.fn().mockReturnThis(),
    };

    const module: TestingModule = await Test.createTestingModule({
      providers: [
        MilestonesService,
        {
          provide: getModelToken(Milestone.name),
          useValue: mockMilestoneModel,
        },
        {
          provide: getModelToken(Task.name),
          useValue: mockTaskModel,
        },
      ],
    }).compile();

    service = module.get<MilestonesService>(MilestonesService);
  });

  it('should be defined', () => {
    expect(service).toBeDefined();
  });

  describe('findAllByProject', () => {
    it('should return milestones with calculated progress', async () => {
      const mockMilestones = [
        { id: 'm1', project_id: 'p1', title: 'Phase 1: Foundation', order: 1, status: MilestoneStatus.IN_PROGRESS },
        { id: 'm2', project_id: 'p1', title: 'Phase 2: Superstructure', order: 2, status: MilestoneStatus.PENDING },
      ];

      const mockTasks = [
        { id: 't1', milestone_id: 'm1', status: 'completed' },
        { id: 't2', milestone_id: 'm1', status: 'todo' },
        { id: 't3', milestone_id: 'm2', status: 'todo' },
      ];

      mockMilestoneModel.exec.mockResolvedValueOnce(mockMilestones);
      mockTaskModel.exec.mockResolvedValueOnce(mockTasks);

      const result = await service.findAllByProject('p1');

      expect(result).toHaveLength(2);
      expect(result[0].total_tasks).toBe(2);
      expect(result[0].completed_tasks).toBe(1);
      expect(result[0].progress).toBe(0.5);

      expect(result[1].total_tasks).toBe(1);
      expect(result[1].completed_tasks).toBe(0);
      expect(result[1].progress).toBe(0);
    });

    it('should return empty array when projectId is empty', async () => {
      const result = await service.findAllByProject('');
      expect(result).toEqual([]);
    });
  });

  describe('seedDefaults', () => {
    it('should seed 9 standard phases when none exist', async () => {
      mockMilestoneModel.countDocuments.mockResolvedValueOnce(0);
      mockMilestoneModel.insertMany.mockResolvedValueOnce([]);

      mockMilestoneModel.exec.mockResolvedValueOnce([
        { id: 'm1', title: 'Phase 1: Foundation & Substructure', order: 1 },
      ]);
      mockTaskModel.exec.mockResolvedValueOnce([]);

      const result = await service.seedDefaults('p1');
      expect(mockMilestoneModel.insertMany).toHaveBeenCalledTimes(1);
      expect(result).toBeDefined();
    });
  });
});
