import { Module } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import { ProjectsService } from './projects.service';
import { ProjectsController } from './projects.controller';
import { ProjectSchema, Project } from './entities/project.entity';
import { ProjectMemberSchema, ProjectMember } from './entities/project-member.entity';
import { ProjectImageSchema, ProjectImage } from './entities/project-image.entity';
import { UserSchema, User } from '../users/entities/user.entity';
import { FlatSchema, Flat } from '../flats/entities/flat.entity';
import { MilestoneSchema, Milestone } from '../milestones/entities/milestone.entity';
import { TaskSchema, Task } from '../tasks/entities/task.entity';
import { AttendanceSchema, Attendance } from '../attendance/entities/attendance.entity';
import { MaterialRequestSchema, MaterialRequest } from '../materials/entities/material-request.entity';
import { NotificationsModule } from '../notifications/notifications.module';
import { UsersModule } from '../users/users.module';

@Module({
  imports: [
    MongooseModule.forFeature([
      { name: Project.name, schema: ProjectSchema },
      { name: ProjectMember.name, schema: ProjectMemberSchema },
      { name: ProjectImage.name, schema: ProjectImageSchema },
      { name: User.name, schema: UserSchema },
      { name: Flat.name, schema: FlatSchema },
      { name: Milestone.name, schema: MilestoneSchema },
      { name: Task.name, schema: TaskSchema },
      { name: Attendance.name, schema: AttendanceSchema },
      { name: MaterialRequest.name, schema: MaterialRequestSchema },
    ]),
    NotificationsModule,
    UsersModule,
  ],
  controllers: [ProjectsController],
  providers: [ProjectsService],
  exports: [ProjectsService],
})
export class ProjectsModule {}
