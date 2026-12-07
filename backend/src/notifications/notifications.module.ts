import { forwardRef, Module } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import { NotificationsService } from './notifications.service';
import { DailyDigestService } from './daily-digest.service';
import { TaskRemindersService } from './task-reminders.service';
import { NotificationsController } from './notifications.controller';
import { NotificationsCronController } from './notifications-cron.controller';
import { UsersModule } from '../users/users.module';

import { DailyDigest, DailyDigestSchema } from './entities/daily-digest.entity';
import {
  UserNotification,
  UserNotificationSchema,
} from './entities/user-notification.entity';
import { Project, ProjectSchema } from '../projects/entities/project.entity';
import { Flat, FlatSchema } from '../flats/entities/flat.entity';
import { Task, TaskSchema } from '../tasks/entities/task.entity';
import { Attendance, AttendanceSchema } from '../attendance/entities/attendance.entity';
import { TaskAttachment, TaskAttachmentSchema } from '../tasks/entities/task-attachment.entity';
import { ProjectImage, ProjectImageSchema } from '../projects/entities/project-image.entity';
import { MaterialRequest, MaterialRequestSchema } from '../materials/entities/material-request.entity';

@Module({
  imports: [
    forwardRef(() => UsersModule),
    MongooseModule.forFeature([
      { name: DailyDigest.name, schema: DailyDigestSchema },
      { name: UserNotification.name, schema: UserNotificationSchema },
      { name: Project.name, schema: ProjectSchema },
      { name: Flat.name, schema: FlatSchema },
      { name: Task.name, schema: TaskSchema },
      { name: Attendance.name, schema: AttendanceSchema },
      { name: TaskAttachment.name, schema: TaskAttachmentSchema },
      { name: ProjectImage.name, schema: ProjectImageSchema },
      { name: MaterialRequest.name, schema: MaterialRequestSchema },
    ]),
  ],
  controllers: [NotificationsController, NotificationsCronController],
  providers: [NotificationsService, DailyDigestService, TaskRemindersService],
  exports: [NotificationsService, DailyDigestService, TaskRemindersService],
})
export class NotificationsModule {}
