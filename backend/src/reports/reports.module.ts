import { Module } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import { ReportsService } from './reports.service';
import { ReportsController } from './reports.controller';
import { ReportsCronController } from './reports-cron.controller';
import { NotificationsModule } from '../notifications/notifications.module';

import { Project, ProjectSchema } from '../projects/entities/project.entity';
import { Task, TaskSchema } from '../tasks/entities/task.entity';
import { Attendance, AttendanceSchema } from '../attendance/entities/attendance.entity';

@Module({
  imports: [
    NotificationsModule,
    MongooseModule.forFeature([
      { name: Project.name, schema: ProjectSchema },
      { name: Task.name, schema: TaskSchema },
      { name: Attendance.name, schema: AttendanceSchema },
    ]),
  ],
  controllers: [ReportsController, ReportsCronController],
  providers: [ReportsService],
  exports: [ReportsService],
})
export class ReportsModule {}
