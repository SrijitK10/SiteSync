import { Test, TestingModule } from '@nestjs/testing';
import { getModelToken } from '@nestjs/mongoose';
import { BadRequestException } from '@nestjs/common';
import { FlatsService } from './flats.service';
import { Flat } from './entities/flat.entity';
import { Task } from '../tasks/entities/task.entity';

describe('FlatsService', () => {
  let service: FlatsService;
  let mockFlatsRepo: any;
  let mockTasksRepo: any;

  beforeEach(async () => {
    mockFlatsRepo = {
      find: jest.fn(),
      findOne: jest.fn(),
      findOneAndUpdate: jest.fn(),
      findOneAndDelete: jest.fn(),
    };
    mockTasksRepo = {
      find: jest.fn(),
      insertMany: jest.fn().mockResolvedValue([]),
    };

    const module: TestingModule = await Test.createTestingModule({
      providers: [
        FlatsService,
        { provide: getModelToken(Flat.name), useValue: mockFlatsRepo },
        { provide: getModelToken(Task.name), useValue: mockTasksRepo },
      ],
    }).compile();

    service = module.get<FlatsService>(FlatsService);
  });

  it('should be defined', () => {
    expect(service).toBeDefined();
  });

  describe('replicateTasksToFlats', () => {
    it('should throw BadRequestException if no target flats are provided', async () => {
      await expect(service.replicateTasksToFlats('flat-101', [])).rejects.toThrow(
        BadRequestException,
      );
    });

    it('should replicate tasks from source flat to target flats', async () => {
      mockTasksRepo.find.mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue([
            {
              id: 'task-1',
              title: 'Flat 101: Living Room Tiles',
              description: 'Vitrified tiles installation',
              milestone_id: 'm-1',
              milestone_name: 'Flooring',
              subtasks: [{ id: 'sub-1', title: 'Tile cutting', order: 1 }],
            },
          ]),
        }),
      });

      mockFlatsRepo.find.mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue([
            { id: 'flat-102', flat_number: 'Flat 102', category: 'flat', project_id: 'proj-1' },
            { id: 'flat-201', flat_number: 'Flat 201', category: 'flat', project_id: 'proj-1' },
          ]),
        }),
      });

      const result = await service.replicateTasksToFlats('flat-101', ['flat-102', 'flat-201'], 'user-1');
      expect(result.targetFlatsCount).toBe(2);
      expect(result.replicatedTasksCount).toBe(2);
      expect(mockTasksRepo.insertMany).toHaveBeenCalledTimes(1);

      const inserted = mockTasksRepo.insertMany.mock.calls[0][0];
      expect(inserted.length).toBe(2);
      expect(inserted[0].flat_id).toBe('flat-102');
      expect(inserted[0].title).toBe('Flat 102: Living Room Tiles');
      expect(inserted[1].flat_id).toBe('flat-201');
      expect(inserted[1].title).toBe('Flat 201: Living Room Tiles');
    });
  });
});
