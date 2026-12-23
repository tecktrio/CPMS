import { ApiHideProperty, ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsArray,
  IsBoolean,
  IsEnum,
  IsNumber,
  IsOptional,
  IsString,
  Length,
  Min,
} from 'class-validator';
import {
  ItemType,
  MeasurementUnit,
} from '../../../database/schemas/item.schema';

export class UpdateItemDto {
  @ApiPropertyOptional({ example: 'IN', nullable: true })
  @IsOptional()
  @IsString()
  @Length(2, 2)
  country_code?: string | null;

  // Accepted from older clients for backward compatibility.
  @ApiHideProperty()
  @IsOptional()
  @IsString()
  sku?: string;

  @ApiPropertyOptional({ example: 'Organic Wheat Flour Grade A' })
  @IsString()
  @IsOptional()
  item_name?: string;

  @ApiPropertyOptional({ example: 'RAW_MATERIAL' })
  @IsString()
  @IsOptional()
  item_type?: string;

  @ApiPropertyOptional({
    enum: MeasurementUnit,
    example: MeasurementUnit.KILOGRAM,
  })
  @IsEnum(MeasurementUnit)
  @IsOptional()
  measurement_unit?: MeasurementUnit;

  @ApiPropertyOptional({ example: 'Pouches with rider' })
  @IsString()
  @IsOptional()
  packing_material?: string;

  @ApiPropertyOptional({ example: 100 })
  @IsNumber()
  @Min(0)
  @IsOptional()
  quantity?: number;

  @ApiPropertyOptional({ example: 300 })
  @IsNumber()
  @Min(0)
  @IsOptional()
  reorder_threshold_quantity?: number;

  @ApiPropertyOptional({ example: 'Updated item description' })
  @IsString()
  @IsOptional()
  description?: string;

  @ApiPropertyOptional({ example: true })
  @IsBoolean()
  @IsOptional()
  has_ingredients?: boolean;

  @ApiPropertyOptional({ example: [{ item_id: 'item-uuid-1', quantity: 2.5 }] })
  @IsArray()
  @IsOptional()
  ingredients?: any[];

  @ApiPropertyOptional({
    example: 'https://my-bucket.s3.amazonaws.com/items/flour.jpg',
  })
  @IsString()
  @IsOptional()
  image_url?: string;

  @ApiPropertyOptional({ example: true })
  @IsBoolean()
  @IsOptional()
  is_active?: boolean;
}
