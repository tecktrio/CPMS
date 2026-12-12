import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { Document, Schema as MongooseSchema } from 'mongoose';

export type QcDailyReportDocument = QcDailyReport & Document;

@Schema({
  collection: 'qc_daily_reports',
  timestamps: { createdAt: 'created_at', updatedAt: 'updated_at' },
  toJSON: {
    transform: (_, ret: Record<string, any>) => {
      delete ret._id;
      delete ret.__v;
      return ret;
    },
  },
})
export class QcDailyReport {
  @Prop({ type: String, required: true, unique: true })
  report_id: string;

  @Prop({ type: String, required: true, index: true })
  tenant_id: string;

  @Prop({ type: String, required: true })
  form_id: string;

  @Prop({ type: String, required: true, index: true })
  report_date: string; // YYYY-MM-DD

  @Prop({
    type: String,
    enum: ['NOT_STARTED', 'IN_PROGRESS', 'COMPLETED'],
    default: 'NOT_STARTED',
  })
  status: string;

  @Prop({ type: Number, default: 0, min: 0 })
  completed_fields: number;

  @Prop({ type: Number, default: 0, min: 0 })
  total_fields: number;

  @Prop({ type: Number, default: 0, min: 0, max: 100 })
  progress_percent: number;

  @Prop({ type: MongooseSchema.Types.Mixed, default: {} })
  payload: Record<string, any>;

  @Prop({ type: String, default: '' })
  submitted_by_user_id: string;

  @Prop({ type: String, default: '' })
  submitted_by_name: string;

  @Prop({ type: Date, default: null })
  submitted_at: Date | null;
}

export const QcDailyReportSchema = SchemaFactory.createForClass(QcDailyReport);
QcDailyReportSchema.index(
  { tenant_id: 1, form_id: 1, report_date: 1 },
  { unique: true },
);
