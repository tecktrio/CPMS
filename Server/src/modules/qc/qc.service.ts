import {
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model } from 'mongoose';
import { v4 as uuidv4 } from 'uuid';
import { QcReport, QcReportDocument } from '../../database/schemas/qc-report.schema';
import {
  QcDailyReport,
  QcDailyReportDocument,
} from '../../database/schemas/qc-daily-report.schema';
import {
  PurchaseOrder,
  PurchaseOrderDocument,
} from '../../database/schemas/purchase-order.schema';
import { User, UserDocument } from '../../database/schemas/user.schema';
import { CreateQcReportDto } from './dtos/create-qc-report.dto';
import { UpsertQcDailyReportDto } from './dtos/upsert-qc-daily-report.dto';

@Injectable()
export class QcService {
  constructor(
    @InjectModel(QcReport.name)
    private readonly qcReportModel: Model<QcReportDocument>,
    @InjectModel(QcDailyReport.name)
    private readonly qcDailyReportModel: Model<QcDailyReportDocument>,
    @InjectModel(PurchaseOrder.name)
    private readonly poModel: Model<PurchaseOrderDocument>,
    @InjectModel(User.name)
    private readonly userModel: Model<UserDocument>,
  ) {}

  async createReport(
    tenantId: string,
    inspectorUserId: string,
    dto: CreateQcReportDto,
  ) {
    const po = await this.poModel.findOne({
      tenant_id: tenantId,
      po_id: dto.po_id,
    });
    if (!po) {
      throw new NotFoundException(`Purchase Order "${dto.po_id}" not found`);
    }

    const item = po.items.find((it) => it.item_id === dto.item_id);
    if (!item) {
      throw new NotFoundException(
        `Item "${dto.item_id}" not found in Purchase Order "${po.po_number}"`,
      );
    }

    const inspector = await this.userModel.findOne({
      user_id: inspectorUserId,
    });

    const isPassed =
      dto.status === 'PASSED' || dto.status === 'CONDITIONAL_PASS';

    const newReport = new this.qcReportModel({
      qc_report_id: uuidv4(),
      tenant_id: tenantId,
      po_id: po.po_id,
      po_number: po.po_number,
      po_item_id: item.item_id,
      item_id: item.item_id,
      item_name: item.item_name,
      inspector_user_id: inspectorUserId,
      inspector_name:
        inspector?.full_name || inspector?.email_address || 'QC Inspector',
      status: dto.status,
      inspected_cartons: dto.inspected_cartons,
      rejected_cartons: dto.rejected_cartons || 0,
      remarks: dto.remarks?.trim() || '',
      attachment_urls: dto.attachment_urls || [],
      inspected_at: new Date(),
    });

    await newReport.save();

    // Sync PO line item
    item.qc_passed = isPassed;
    if (isPassed && item.item_status !== 'SHIPPED' && item.item_status !== 'PACKED') {
      item.item_status = 'QC_APPROVED';
    }

    // Recalculate total_qc_passed_items
    po.total_qc_passed_items = po.items.filter((it) => it.qc_passed).length;
    await po.save();

    return newReport;
  }

  async getReportsByPo(tenantId: string, poId: string, inspectorId?: string) {
    return this.qcReportModel
      .find({ tenant_id: tenantId, po_id: poId, ...(inspectorId && { inspector_user_id: inspectorId }) })
      .sort({ created_at: -1 });
  }

  async getReportById(tenantId: string, reportId: string, inspectorId?: string) {
    const report = await this.qcReportModel.findOne({
      tenant_id: tenantId,
      qc_report_id: reportId,
      ...(inspectorId && { inspector_user_id: inspectorId }),
    });
    if (!report) {
      throw new NotFoundException('QC Report not found');
    }
    return report;
  }

  async getDailyReports(tenantId: string, reportDate: string) {
    return this.qcDailyReportModel
      .find({ tenant_id: tenantId, report_date: reportDate })
      .sort({ updated_at: -1 });
  }

  async getDailyReportsRange(
    tenantId: string,
    fromDate?: string,
    toDate?: string,
  ) {
    const dateFilter: Record<string, string> = {};
    if (fromDate) dateFilter.$gte = fromDate;
    if (toDate) dateFilter.$lte = toDate;
    return this.qcDailyReportModel
      .find({
        tenant_id: tenantId,
        ...(Object.keys(dateFilter).length > 0 && { report_date: dateFilter }),
      })
      .sort({ report_date: -1, updated_at: -1 });
  }

  async getDailyReport(tenantId: string, formId: string, reportDate: string) {
    return this.qcDailyReportModel.findOne({
      tenant_id: tenantId,
      form_id: formId,
      report_date: reportDate,
    });
  }

  async upsertDailyReport(
    tenantId: string,
    userId: string,
    formId: string,
    dto: UpsertQcDailyReportDto,
  ) {
    const user = await this.userModel.findOne({ user_id: userId });
    const userName = user?.full_name || user?.user_name || '';
    const total = Math.max(dto.total_fields ?? 0, 0);
    const completed = Math.min(Math.max(dto.completed_fields ?? 0, 0), total || Number.MAX_SAFE_INTEGER);
    const computedPercent =
      total > 0 ? Math.min(100, Math.round((completed / total) * 100)) : 0;
    const isCompleted = dto.mark_completed === true || (total > 0 && completed >= total);
    const status = isCompleted
      ? 'COMPLETED'
      : completed > 0
        ? 'IN_PROGRESS'
        : 'NOT_STARTED';
    const progressPercent = isCompleted ? 100 : computedPercent;

    const existing = await this.qcDailyReportModel.findOne({
      tenant_id: tenantId,
      form_id: formId,
      report_date: dto.report_date,
    });

    if (existing) {
      existing.payload = dto.payload ?? {};
      existing.completed_fields = completed;
      existing.total_fields = total;
      existing.progress_percent = progressPercent;
      existing.status = status;
      existing.submitted_by_user_id = userId;
      existing.submitted_by_name = userName;
      existing.submitted_at = isCompleted ? new Date() : existing.submitted_at;
      return existing.save();
    }

    return this.qcDailyReportModel.create({
      report_id: uuidv4(),
      tenant_id: tenantId,
      form_id: formId,
      report_date: dto.report_date,
      status,
      completed_fields: completed,
      total_fields: total,
      progress_percent: progressPercent,
      payload: dto.payload ?? {},
      submitted_by_user_id: userId,
      submitted_by_name: userName,
      submitted_at: isCompleted ? new Date() : null,
    });
  }
}

