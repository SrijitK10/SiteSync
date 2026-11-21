import { Module } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import { ReportsService } from './reports.service';
import { ReportsController } from './reports.controller';
import { NotificationsModule } from '../notifications/notifications.module';

import { Project, ProjectSchema } from '../projects/entities/project.entity';
import { Task, TaskSchema } from '../tasks/entities/task.entity';
import { Attendance, AttendanceSchema } from '../attendance/entities/attendance.entity';
import { SiteInventory, SiteInventorySchema } from '../materials/entities/site-inventory.entity';
import { InventoryTransaction, InventoryTransactionSchema } from '../materials/entities/inventory-transaction.entity';
import { MaterialCatalog, MaterialCatalogSchema } from '../materials/entities/material-catalog.entity';
import { MaterialInvoice, MaterialInvoiceSchema } from '../materials/entities/material-invoice.entity';

@Module({
  imports: [
    NotificationsModule,
    MongooseModule.forFeature([
      { name: Project.name, schema: ProjectSchema },
      { name: Task.name, schema: TaskSchema },
      { name: Attendance.name, schema: AttendanceSchema },
      { name: SiteInventory.name, schema: SiteInventorySchema },
      { name: InventoryTransaction.name, schema: InventoryTransactionSchema },
      { name: MaterialCatalog.name, schema: MaterialCatalogSchema },
      { name: MaterialInvoice.name, schema: MaterialInvoiceSchema },
    ]),
  ],
  controllers: [ReportsController],
  providers: [ReportsService],
  exports: [ReportsService],
})
export class ReportsModule {}
