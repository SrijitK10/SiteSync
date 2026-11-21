import { Module } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import { FlatsService } from './flats.service';
import { FlatsController } from './flats.controller';
import { FlatSchema, Flat } from './entities/flat.entity';
import { TaskSchema, Task } from '../tasks/entities/task.entity';

@Module({
  imports: [
    MongooseModule.forFeature([
      { name: Flat.name, schema: FlatSchema },
      { name: Task.name, schema: TaskSchema },
    ]),
  ],
  controllers: [FlatsController],
  providers: [FlatsService],
  exports: [FlatsService],
})
export class FlatsModule {}
