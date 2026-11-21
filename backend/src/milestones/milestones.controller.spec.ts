import { Test, TestingModule } from '@nestjs/testing';
import { MilestonesController } from './milestones.controller';
import { MilestonesService } from './milestones.service';

describe('MilestonesController', () => {
  let controller: MilestonesController;
  let service: MilestonesService;

  const mockService = {
    findAllByProject: jest.fn(),
    create: jest.fn(),
    findOne: jest.fn(),
    update: jest.fn(),
    remove: jest.fn(),
    seedDefaults: jest.fn(),
  };

  beforeEach(async () => {
    const module: TestingModule = await Test.createTestingModule({
      controllers: [MilestonesController],
      providers: [
        {
          provide: MilestonesService,
          useValue: mockService,
        },
      ],
    }).compile();

    controller = module.get<MilestonesController>(MilestonesController);
    service = module.get<MilestonesService>(MilestonesService);
  });

  it('should be defined', () => {
    expect(controller).toBeDefined();
  });

  it('findAll should call service.findAllByProject', async () => {
    mockService.findAllByProject.mockResolvedValueOnce([{ id: 'm1' }]);
    const result = await controller.findAll('p1');
    expect(result).toEqual([{ id: 'm1' }]);
    expect(mockService.findAllByProject).toHaveBeenCalledWith('p1');
  });

  it('seedDefaults should call service.seedDefaults', async () => {
    mockService.seedDefaults.mockResolvedValueOnce([{ id: 'm1' }]);
    const result = await controller.seedDefaults({ user: { id: 'u1' } }, { projectId: 'p1' });
    expect(result).toEqual([{ id: 'm1' }]);
    expect(mockService.seedDefaults).toHaveBeenCalledWith('p1', 'u1');
  });
});
