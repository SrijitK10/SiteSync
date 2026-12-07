import { Module } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import { MaterialsService } from './materials.service';
import { MaterialsController } from './materials.controller';
import { PoPdfService } from './po-pdf.service';
import { MaterialRequest, MaterialRequestSchema } from './entities/material-request.entity';
import { Vendor, VendorSchema } from './entities/vendor.entity';
import { MaterialCatalog, MaterialCatalogSchema } from './entities/material-catalog.entity';
import { Project, ProjectSchema } from '../projects/entities/project.entity';
import { Flat, FlatSchema } from '../flats/entities/flat.entity';
import { User, UserSchema } from '../users/entities/user.entity';
import { NotificationsModule } from '../notifications/notifications.module';
import { Task, TaskSchema } from '../tasks/entities/task.entity';

@Module({
  imports: [
    MongooseModule.forFeature([
      { name: MaterialRequest.name, schema: MaterialRequestSchema },
      { name: Vendor.name, schema: VendorSchema },
      { name: MaterialCatalog.name, schema: MaterialCatalogSchema },
      { name: Project.name, schema: ProjectSchema },
      { name: Flat.name, schema: FlatSchema },
      { name: User.name, schema: UserSchema },
      { name: Task.name, schema: TaskSchema },
    ]),
    NotificationsModule,
  ],
  controllers: [MaterialsController],
  providers: [MaterialsService, PoPdfService],
  exports: [MaterialsService, PoPdfService],
})
export class MaterialsModule {}
