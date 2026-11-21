import { Module } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import { DashboardController } from './dashboard.controller';
import { DashboardService } from './dashboard.service';
import { Project, ProjectSchema } from '../projects/entities/project.entity';
import { Task, TaskSchema } from '../tasks/entities/task.entity';
import { SiteInventory, SiteInventorySchema } from '../materials/entities/site-inventory.entity';
import { MaterialRequest, MaterialRequestSchema } from '../materials/entities/material-request.entity';
import { MaterialInvoice, MaterialInvoiceSchema } from '../materials/entities/material-invoice.entity';
import { Milestone, MilestoneSchema } from '../milestones/entities/milestone.entity';
import { Attendance, AttendanceSchema } from '../attendance/entities/attendance.entity';
import { User, UserSchema } from '../users/entities/user.entity';

@Module({
  imports: [
    MongooseModule.forFeature([
      { name: Project.name, schema: ProjectSchema },
      { name: Task.name, schema: TaskSchema },
      { name: SiteInventory.name, schema: SiteInventorySchema },
      { name: MaterialRequest.name, schema: MaterialRequestSchema },
      { name: MaterialInvoice.name, schema: MaterialInvoiceSchema },
      { name: Milestone.name, schema: MilestoneSchema },
      { name: Attendance.name, schema: AttendanceSchema },
      { name: User.name, schema: UserSchema },
    ]),
  ],
  controllers: [DashboardController],
  providers: [DashboardService],
  exports: [DashboardService],
})
export class DashboardModule {}
