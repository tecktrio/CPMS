import {
  Controller,
  Get,
  Post,
  Put,
  Param,
  Query,
  Body,
  UseGuards,
  Req,
} from '@nestjs/common';
import {
  ApiTags,
  ApiOperation,
  ApiResponse,
  ApiBearerAuth,
  ApiHeader,
} from '@nestjs/swagger';
import { QcService } from './qc.service';
import { RateChartService } from './ratechart.service';
import { SaveRateChartEntryDto } from './dtos/save-ratechart-entry.dto';
import { CreateQcReportDto } from './dtos/create-qc-report.dto';
import { UpsertQcDailyReportDto } from './dtos/upsert-qc-daily-report.dto';
import { JwtAuthGuard } from '../../common/guards/jwt-auth.guard';
import { TenantGuard } from '../../common/guards/tenant.guard';
import { PermissionsGuard } from '../../common/guards/permissions.guard';
import {
  RequireAnyPermissions,
  RequirePermissions,
} from '../../common/decorators/require-permissions.decorator';
import { CurrentTenant } from '../../common/decorators/current-tenant.decorator';
import { CurrentUser } from '../../common/decorators/current-user.decorator';

@ApiTags('Quality Control (QC)')
@ApiBearerAuth('jwt-auth')
@ApiHeader({
  name: 'X-Tenant-ID',
  description: 'Active tenant organization UUID',
  required: true,
})
@Controller('qc')
@UseGuards(JwtAuthGuard, TenantGuard, PermissionsGuard)
export class QcController {
  constructor(
    private readonly qcService: QcService,
    private readonly rateChart: RateChartService,
  ) {}

  @Get('ratechart')
  @RequireAnyPermissions(
    'permission.qc.read',
    'permission.qc.check',
    'permission.qc.update',
    'permission.export.read',
  )
  @ApiOperation({ summary: 'List item rates in INR by country' })
  getRateChart(@CurrentTenant() tenantId: string) {
    return this.rateChart.list(tenantId);
  }

  @Put('ratechart')
  @RequireAnyPermissions('permission.qc.check', 'permission.qc.update')
  @ApiOperation({ summary: 'Set an item rate in INR for a country' })
  saveRateChartEntry(
    @CurrentTenant() tenantId: string,
    @Body() dto: SaveRateChartEntryDto,
  ) {
    return this.rateChart.save(tenantId, dto);
  }

  @Get('daily-reports')
  @RequireAnyPermissions(
    'permission.qc.read',
    'permission.qc.check',
    'permission.production.read',
  )
  @ApiOperation({ summary: 'List QC daily reports for a date or date range (YYYY-MM-DD)' })
  async getDailyReports(
    @CurrentTenant() tenantId: string,
    @Query('date') date?: string,
    @Query('from') from?: string,
    @Query('to') to?: string,
  ) {
    const validDate = (d?: string) => (d && /^\d{4}-\d{2}-\d{2}$/.test(d) ? d : undefined);
    const fromDate = validDate(from);
    const toDate = validDate(to);
    if (fromDate || toDate) {
      return this.qcService.getDailyReportsRange(tenantId, fromDate, toDate);
    }
    const reportDate = validDate(date) ?? new Date().toISOString().slice(0, 10);
    return this.qcService.getDailyReports(tenantId, reportDate);
  }

  @Get('daily-reports/:formId')
  @RequireAnyPermissions(
    'permission.qc.read',
    'permission.qc.check',
    'permission.production.read',
  )
  @ApiOperation({ summary: 'Get a specific QC daily report for a date' })
  async getDailyReport(
    @CurrentTenant() tenantId: string,
    @Param('formId') formId: string,
    @Query('date') date?: string,
  ) {
    const reportDate = date && /^\d{4}-\d{2}-\d{2}$/.test(date)
      ? date
      : new Date().toISOString().slice(0, 10);
    return this.qcService.getDailyReport(tenantId, formId, reportDate);
  }

  @Put('daily-reports/:formId')
  @RequireAnyPermissions(
    'permission.qc.check',
    'permission.qc.create',
    'permission.qc.update',
  )
  @ApiOperation({ summary: 'Save or complete a QC daily report' })
  async upsertDailyReport(
    @CurrentTenant() tenantId: string,
    @CurrentUser('user_id') userId: string,
    @Param('formId') formId: string,
    @Body() dto: UpsertQcDailyReportDto,
  ) {
    return this.qcService.upsertDailyReport(tenantId, userId, formId, dto);
  }

  @Post('reports')
  @RequirePermissions('permission.qc.create')
  @ApiOperation({ summary: 'Submit inspection report for PO item' })
  async createReport(
    @CurrentTenant() tenantId: string,
    @CurrentUser('user_id') userId: string,
    @Body() dto: CreateQcReportDto,
  ) {
    return this.qcService.createReport(tenantId, userId, dto);
  }

  @Get('reports/po/:poId')
  @RequirePermissions('permission.qc.read')
  @ApiOperation({ summary: 'Get all QC inspection reports for a PO' })
  async getReportsByPo(
    @CurrentTenant() tenantId: string,
    @Param('poId') poId: string,
    @CurrentUser('user_id') userId: string,
    @Req() request: { department_codes: string[] },
  ) {
    return this.qcService.getReportsByPo(
      tenantId, poId,
      request.department_codes.includes('QC') && !request.department_codes.includes('ADMINISTRATOR') ? userId : undefined,
    );
  }

  @Get('reports/:id')
  @RequirePermissions('permission.qc.read')
  @ApiOperation({ summary: 'Get a specific QC inspection report' })
  async getReportById(
    @CurrentTenant() tenantId: string,
    @Param('id') reportId: string,
    @CurrentUser('user_id') userId: string,
    @Req() request: { department_codes: string[] },
  ) {
    return this.qcService.getReportById(
      tenantId, reportId,
      request.department_codes.includes('QC') && !request.department_codes.includes('ADMINISTRATOR') ? userId : undefined,
    );
  }
}

