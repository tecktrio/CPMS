import { Module } from '@nestjs/common';
import { DatabaseModule } from '../../database/database.module';
import { QcController } from './qc.controller';
import { QcService } from './qc.service';
import { RateChartService } from './ratechart.service';

@Module({
  imports: [DatabaseModule],
  controllers: [QcController],
  providers: [QcService, RateChartService],
  exports: [QcService],
})
export class QcModule {}

