import { Module } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import { MaterialsService } from './materials.service';
import { MaterialsController } from './materials.controller';
import { PoPdfService } from './po-pdf.service';
import { ShortageGuardianService } from './shortage-guardian.service';
import { MaterialRequest, MaterialRequestSchema } from './entities/material-request.entity';
import { Vendor, VendorSchema } from './entities/vendor.entity';
import { MaterialCatalog, MaterialCatalogSchema } from './entities/material-catalog.entity';
import { SiteInventory, SiteInventorySchema } from './entities/site-inventory.entity';
import { InventoryTransaction, InventoryTransactionSchema } from './entities/inventory-transaction.entity';
import { MaterialInvoice, MaterialInvoiceSchema } from './entities/material-invoice.entity';
import { MaterialTransfer, MaterialTransferSchema } from './entities/material-transfer.entity';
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
      { name: SiteInventory.name, schema: SiteInventorySchema },
      { name: InventoryTransaction.name, schema: InventoryTransactionSchema },
      { name: MaterialInvoice.name, schema: MaterialInvoiceSchema },
      { name: MaterialTransfer.name, schema: MaterialTransferSchema },
      { name: Project.name, schema: ProjectSchema },
      { name: Flat.name, schema: FlatSchema },
      { name: User.name, schema: UserSchema },
      { name: Task.name, schema: TaskSchema },
    ]),
    NotificationsModule,
  ],
  controllers: [MaterialsController],
  providers: [MaterialsService, PoPdfService, ShortageGuardianService],
  exports: [MaterialsService, PoPdfService, ShortageGuardianService],
})
export class MaterialsModule {}
