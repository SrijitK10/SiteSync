import { forwardRef, Module } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import { NotificationsService } from './notifications.service';
import { DailyDigestService } from './daily-digest.service';
import { NotificationsController } from './notifications.controller';
import { UsersModule } from '../users/users.module';

import { DailyDigest, DailyDigestSchema } from './entities/daily-digest.entity';
import { Project, ProjectSchema } from '../projects/entities/project.entity';
import { Task, TaskSchema } from '../tasks/entities/task.entity';
import { Attendance, AttendanceSchema } from '../attendance/entities/attendance.entity';
import { TaskAttachment, TaskAttachmentSchema } from '../tasks/entities/task-attachment.entity';
import { ProjectImage, ProjectImageSchema } from '../projects/entities/project-image.entity';
import { SiteInventory, SiteInventorySchema } from '../materials/entities/site-inventory.entity';
import { MaterialRequest, MaterialRequestSchema } from '../materials/entities/material-request.entity';
import { MaterialInvoice, MaterialInvoiceSchema } from '../materials/entities/material-invoice.entity';

@Module({
  imports: [
    forwardRef(() => UsersModule),
    MongooseModule.forFeature([
      { name: DailyDigest.name, schema: DailyDigestSchema },
      { name: Project.name, schema: ProjectSchema },
      { name: Task.name, schema: TaskSchema },
      { name: Attendance.name, schema: AttendanceSchema },
      { name: TaskAttachment.name, schema: TaskAttachmentSchema },
      { name: ProjectImage.name, schema: ProjectImageSchema },
      { name: SiteInventory.name, schema: SiteInventorySchema },
      { name: MaterialRequest.name, schema: MaterialRequestSchema },
      { name: MaterialInvoice.name, schema: MaterialInvoiceSchema },
    ]),
  ],
  controllers: [NotificationsController],
  providers: [NotificationsService, DailyDigestService],
  exports: [NotificationsService, DailyDigestService],
})
export class NotificationsModule {}
