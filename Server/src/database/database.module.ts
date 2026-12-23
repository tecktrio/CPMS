import { Module } from '@nestjs/common';
import { ConfigModule, ConfigService } from '@nestjs/config';
import { MongooseModule } from '@nestjs/mongoose';
import { User, UserSchema } from './schemas/user.schema';
import { Tenant, TenantSchema } from './schemas/tenant.schema';
import {
  TenantMembership,
  TenantMembershipSchema,
} from './schemas/tenant-membership.schema';
import { StoreRoom, StoreRoomSchema } from './schemas/store-room.schema';
import { Country, CountrySchema } from './schemas/country.schema';
import { Item, ItemSchema } from './schemas/item.schema';
import { RateChartEntry, RateChartEntrySchema } from './schemas/ratechart.schema';
import {
  ItemCategory,
  ItemCategorySchema,
} from './schemas/item-category.schema';
import {
  PackagingMaterial,
  PackagingMaterialSchema,
} from './schemas/packaging-material.schema';
import { StockBatch, StockBatchSchema } from './schemas/stock-batch.schema';
import { OtpRecord, OtpRecordSchema } from './schemas/otp-record.schema';
import { Department, DepartmentSchema } from './schemas/department.schema';
import { Permission, PermissionSchema } from './schemas/permission.schema';
import { Customer, CustomerSchema } from './schemas/customer.schema';
import {
  PurchaseOrder,
  PurchaseOrderSchema,
} from './schemas/purchase-order.schema';
import {
  ProductionAssignment,
  ProductionAssignmentSchema,
} from './schemas/production-assignment.schema';
import { QcReport, QcReportSchema } from './schemas/qc-report.schema';
import {
  QcDailyReport,
  QcDailyReportSchema,
} from './schemas/qc-daily-report.schema';
import {
  EmergencyContact,
  EmergencyContactSchema,
} from './schemas/emergency-contact.schema';

@Module({
  imports: [
    MongooseModule.forRootAsync({
      imports: [ConfigModule],
      useFactory: (configService: ConfigService) => ({
        uri: configService.get<string>('database.uri'),
      }),
      inject: [ConfigService],
    }),
    MongooseModule.forFeature([
      { name: User.name, schema: UserSchema },
      { name: Tenant.name, schema: TenantSchema },
      { name: TenantMembership.name, schema: TenantMembershipSchema },
      { name: StoreRoom.name, schema: StoreRoomSchema },
      { name: Item.name, schema: ItemSchema },
      { name: Country.name, schema: CountrySchema },
      { name: RateChartEntry.name, schema: RateChartEntrySchema },
      { name: ItemCategory.name, schema: ItemCategorySchema },
      { name: PackagingMaterial.name, schema: PackagingMaterialSchema },
      { name: StockBatch.name, schema: StockBatchSchema },
      { name: OtpRecord.name, schema: OtpRecordSchema },
      { name: Department.name, schema: DepartmentSchema },
      { name: Permission.name, schema: PermissionSchema },
      { name: Customer.name, schema: CustomerSchema },
      { name: PurchaseOrder.name, schema: PurchaseOrderSchema },
      { name: ProductionAssignment.name, schema: ProductionAssignmentSchema },
      { name: QcReport.name, schema: QcReportSchema },
      { name: QcDailyReport.name, schema: QcDailyReportSchema },
      { name: EmergencyContact.name, schema: EmergencyContactSchema },
    ]),
  ],
  exports: [MongooseModule],
})
export class DatabaseModule {}

