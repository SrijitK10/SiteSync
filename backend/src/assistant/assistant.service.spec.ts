import { Test, TestingModule } from '@nestjs/testing';
import { getModelToken } from '@nestjs/mongoose';
import { ConfigService } from '@nestjs/config';
import { AssistantService } from './assistant.service';
import { AssistantMessage, AssistantIntent } from './entities/assistant-message.entity';
import { Project } from '../projects/entities/project.entity';
import { Flat } from '../flats/entities/flat.entity';
import { Contractor } from '../contractors/entities/contractor.entity';
import { TasksService } from '../tasks/tasks.service';
import { AttendanceService } from '../attendance/attendance.service';
import { MilestonesService } from '../milestones/milestones.service';
import { MaterialsService } from '../materials/materials.service';

describe('AssistantService', () => {
  let service: AssistantService;

  const mockMessageModel = function (dto: any) {
    this.data = dto;
    this.save = jest.fn().mockResolvedValue({ id: 'msg-1', ...dto, toObject: () => ({ id: 'msg-1', ...dto }) });
  };
  mockMessageModel.find = jest.fn().mockReturnValue({
    select: jest.fn().mockReturnValue({
      lean: jest.fn().mockReturnValue({
        exec: jest.fn().mockResolvedValue([]),
      }),
    }),
  });

  const mockProjectModel = {
    find: jest.fn().mockReturnValue({
      select: jest.fn().mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue([
            { id: 'proj-1', name: 'Rupayan Aster', location: 'Kolkata' },
          ]),
        }),
      }),
    }),
    findOne: jest.fn().mockReturnValue({
      lean: jest.fn().mockReturnValue({
        exec: jest.fn().mockResolvedValue({ id: 'proj-1', name: 'Rupayan Aster' }),
      }),
    }),
  };

  const mockFlatModel = {
    find: jest.fn().mockReturnValue({
      select: jest.fn().mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue([
            { id: 'flat-403', flat_number: '403', project_id: 'proj-1' },
          ]),
        }),
      }),
    }),
    findOne: jest.fn().mockReturnValue({
      lean: jest.fn().mockReturnValue({
        exec: jest.fn().mockResolvedValue({ id: 'flat-403', flat_number: '403', project_id: 'proj-1' }),
      }),
    }),
  };

  const mockContractorModel = {
    find: jest.fn().mockReturnValue({
      select: jest.fn().mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue([
            { id: 'cont-1', name: 'Harkash' },
          ]),
        }),
      }),
    }),
  };

  const mockMaterialsService = {
    findAllCatalog: jest.fn().mockResolvedValue([
      { id: 'mat-cement', name: 'Ultratech Cement', default_unit: 'bags', category: 'Cement' },
    ]),
    logConsumption: jest.fn().mockResolvedValue({ status: 'ok' }),
    createRequest: jest.fn().mockResolvedValue({ id: 'req-1', status: 'pending' }),
  };

  beforeEach(async () => {
    const module: TestingModule = await Test.createTestingModule({
      providers: [
        AssistantService,
        {
          provide: getModelToken(AssistantMessage.name),
          useValue: mockMessageModel,
        },
        {
          provide: getModelToken(Project.name),
          useValue: mockProjectModel,
        },
        {
          provide: getModelToken(Flat.name),
          useValue: mockFlatModel,
        },
        {
          provide: getModelToken(Contractor.name),
          useValue: mockContractorModel,
        },
        {
          provide: TasksService,
          useValue: {
            create: jest.fn().mockResolvedValue({ id: 'task-1', title: 'Plaster work' }),
          },
        },
        {
          provide: AttendanceService,
          useValue: {
            createBulk: jest.fn().mockResolvedValue([]),
          },
        },
        {
          provide: MilestonesService,
          useValue: {},
        },
        {
          provide: MaterialsService,
          useValue: mockMaterialsService,
        },
        {
          provide: ConfigService,
          useValue: {
            get: jest.fn().mockReturnValue(null),
          },
        },
      ],
    }).compile();

    service = module.get<AssistantService>(AssistantService);
  });

  describe('Subtask Generation', () => {
    it('should generate subtasks for flooring marble task', async () => {
      const result = await service.generateTaskSubtasks({
        taskTitle: 'Install Italian marble flooring in living area',
      });

      expect(result.subtasks).toBeDefined();
      expect(result.subtasks.length).toBeGreaterThan(4);
      expect(result.subtasks.some(st => st.toLowerCase().includes('screed') || st.toLowerCase().includes('polish'))).toBe(true);
    });

    it('should generate subtasks for plumbing piping task', async () => {
      const result = await service.generateTaskSubtasks({
        taskTitle: 'Concealed CPVC waterline piping',
      });

      expect(result.subtasks).toBeDefined();
      expect(result.subtasks.length).toBeGreaterThan(3);
      expect(result.subtasks.some(st => st.toLowerCase().includes('pressure') || st.toLowerCase().includes('chasing'))).toBe(true);
    });

    it('should throw error when task title is empty', async () => {
      await expect(service.generateTaskSubtasks({ taskTitle: '' })).rejects.toThrow();
    });
  });

  describe('Agent 1: Voice & Multi-Action', () => {
    it('should throw BadRequestException when audio buffer is empty', async () => {
      await expect(
        service.processUserAudio(Buffer.alloc(0), 'audio/m4a', { id: 'u1', name: 'Site Manager' }),
      ).rejects.toThrow();
    });

    it('should parse composite attendance and material consumption via heuristic engine', async () => {
      const text = 'rupayan aster harkash 4 labour 5 mistri 50 bosta cement laglo';
      const result = await service.processUserMessage(text, { id: 'u1', name: 'Site Manager' });

      expect(result).toBeDefined();
      expect(result.parsed_data).toBeDefined();
      expect(result.parsed_data.actions.length).toBeGreaterThanOrEqual(1);
    });
  });
});
