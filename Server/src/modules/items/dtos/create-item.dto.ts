import { ApiHideProperty, ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsArray,
  IsBoolean,
  IsEnum,
  IsNotEmpty,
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

export class CreateItemDto {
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

  @ApiProperty({
    example: 'Organic Wheat Flour',
    description: 'Item name or title',
  })
  @IsString()
  @IsNotEmpty()
  item_name: string;

  @ApiProperty({
    example: 'RAW_MATERIAL',
    description: 'Item classification / category code',
  })
  @IsString()
  @IsNotEmpty()
  item_type: string;

  @ApiProperty({
    enum: MeasurementUnit,
    example: MeasurementUnit.KILOGRAM,
    description: 'Unit of measure',
  })
  @IsEnum(MeasurementUnit)
  @IsNotEmpty()
  measurement_unit: MeasurementUnit;

  @ApiPropertyOptional({ example: 'Pouches with rider' })
  @IsString()
  @IsOptional()
  packing_material?: string;

  @ApiPropertyOptional({
    example: 100,
    description: 'Quantity / pack specification',
  })
  @IsNumber()
  @Min(0)
  @IsOptional()
  quantity?: number;

  @ApiPropertyOptional({
    example: 250,
    description: 'Stock threshold triggering reorder shortfall alerts',
  })
  @IsNumber()
  @Min(0)
  @IsOptional()
  reorder_threshold_quantity?: number;

  @ApiPropertyOptional({
    example: 'High quality organic wheat flour for bakery products',
    description: 'Item description',
  })
  @IsString()
  @IsOptional()
  description?: string;

  @ApiPropertyOptional({
    example: false,
    description: 'Whether the item has ingredients',
  })
  @IsBoolean()
  @IsOptional()
  has_ingredients?: boolean;

  @ApiPropertyOptional({
    example: [{ item_id: 'item-uuid-1', quantity: 2.5 }],
    description: 'List of raw material ingredients with quantities',
  })
  @IsArray()
  @IsOptional()
  ingredients?: any[];

  @ApiPropertyOptional({
    example: 'https://my-bucket.s3.amazonaws.com/items/flour.jpg',
    description: 'Image URL of the item',
  })
  @IsString()
  @IsOptional()
  image_url?: string;
}
