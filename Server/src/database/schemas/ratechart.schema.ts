import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';

@Schema({ collection: 'ratechart' })
export class RateChartEntry {
  @Prop({ type: String, required: true })
  tenant_id: string;

  @Prop({ type: String, required: true })
  item_id: string;

  @Prop({ type: String, required: true })
  country: string;

  @Prop({ type: String, required: true })
  country_key: string;

  @Prop({ type: String })
  country_code?: string;

  @Prop({ type: Number, min: 0 })
  price?: number;

  @Prop({ type: String })
  currency_code?: string;

  @Prop({ type: Number, min: 0 })
  price_inr?: number;
}

export const RateChartEntrySchema = SchemaFactory.createForClass(RateChartEntry);
RateChartEntrySchema.index(
  { tenant_id: 1, item_id: 1, country_key: 1 },
  { unique: true },
);
