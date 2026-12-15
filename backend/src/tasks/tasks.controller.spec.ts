import { Test, TestingModule } from '@nestjs/testing';
import { TasksController } from './tasks.controller';
import { TasksService } from './tasks.service';
import { TranslationService } from '../translation/translation.service';
import { ROLES_KEY } from '../auth/roles.decorator';
import { MilestonesController } from '../milestones/milestones.controller';
import { FlatsController } from '../flats/flats.controller';
import { ContractorsController } from '../contractors/contractors.controller';
import { ShiftsController } from '../shifts/shifts.controller';
import { MaterialsController } from '../materials/materials.controller';

describe('TasksController', () => {
  let controller: TasksController;

  beforeEach(async () => {
    const module: TestingModule = await Test.createTestingModule({
      controllers: [TasksController],
      providers: [
        { provide: TasksService, useValue: {} },
        { provide: TranslationService, useValue: {} },
      ],
    }).compile();

    controller = module.get<TasksController>(TasksController);
  });

  it('should be defined', () => {
    expect(controller).toBeDefined();
  });

  it('restricts delete endpoints to admin and super_admin only', () => {
    const adminOnly = ['admin', 'super_admin'];
    expect(Reflect.getMetadata(ROLES_KEY, TasksController.prototype.remove)).toEqual(adminOnly);
    expect(Reflect.getMetadata(ROLES_KEY, TasksController.prototype.batchRemove)).toEqual(adminOnly);
    expect(Reflect.getMetadata(ROLES_KEY, TasksController.prototype.removeSubtask)).toEqual(adminOnly);
    expect(Reflect.getMetadata(ROLES_KEY, TasksController.prototype.removeAttachment)).toEqual(adminOnly);
    expect(Reflect.getMetadata(ROLES_KEY, MilestonesController.prototype.remove)).toEqual(adminOnly);
    expect(Reflect.getMetadata(ROLES_KEY, FlatsController.prototype.remove)).toEqual(adminOnly);
    expect(Reflect.getMetadata(ROLES_KEY, ContractorsController.prototype.remove)).toEqual(adminOnly);
    expect(Reflect.getMetadata(ROLES_KEY, ShiftsController.prototype.remove)).toEqual(adminOnly);
    expect(Reflect.getMetadata(ROLES_KEY, MaterialsController.prototype.deleteCatalogItem)).toEqual(adminOnly);
  });
});
