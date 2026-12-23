import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';

@Schema({ collection: 'countries' })
export class Country {
  @Prop({ type: String, required: true, unique: true })
  code: string;

  @Prop({ type: String, required: true })
  name: string;
}

export const CountrySchema = SchemaFactory.createForClass(Country);
