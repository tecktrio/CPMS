import { ApiHideProperty, ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsArray,
  IsBoolean,
  IsEnum,
  IsInt,
  IsNotEmpty,
  IsNumber,
  IsOptional,
  IsString,
  Min,
  ValidateNested,
} from 'class-validator';
import { Type } from 'class-transformer';
import { PurchaseOrderStatus } from '../../../database/schemas/purchase-order.schema';

export class PurchaseOrderStockAllocationDto {
  @IsString()
  @IsNotEmpty()
  store_room_id: string;

  @IsInt()
  @Min(1)
  packets: number;
}

export class CartonGroupDto {
  @IsInt()
  @Min(1)
  cartons: number;

  @IsInt()
  @Min(1)
  packets_per_carton: number;
}

export class PurchaseOrderItemDto {
  @ApiProperty({ example: 'item-uuid-1', description: 'Catalog Item ID' })
  @IsString()
  @IsNotEmpty()
  item_id: string;

  @ApiProperty({ example: 'Achinga Payar Thoran 400 gm' })
  @IsString()
  @IsNotEmpty()
  item_name: string;

  // Accepted from older clients for backward compatibility.
  @ApiHideProperty()
  @IsOptional()
  @IsString()
  sku?: string;

  @ApiPropertyOptional({ example: '400 GM', description: 'Catalog item quantity and measurement unit' })
  @IsString()
  @IsOptional()
  specification?: string;

  @ApiProperty({ example: 10, description: 'Packets per carton' })
  @IsNumber()
  @Min(0)
  packet_per_carton: number;

  @ApiProperty({ example: 20, description: 'Number of cartons' })
  @IsNumber()
  @Min(0)
  cartons: number;

  @ApiPropertyOptional({ type: [CartonGroupDto] })
  @IsOptional()
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => CartonGroupDto)
  carton_splits?: CartonGroupDto[];

  @ApiPropertyOptional({ type: [PurchaseOrderStockAllocationDto] })
  @IsOptional()
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => PurchaseOrderStockAllocationDto)
  stock_allocations?: PurchaseOrderStockAllocationDto[];

  @ApiPropertyOptional({ example: 200, description: 'Total packets (optional)' })
  @IsNumber()
  @Min(0)
  @IsOptional()
  total_packets?: number;

  @ApiPropertyOptional({ example: 1, description: 'Quantity or weight per packet' })
  @IsNumber()
  @Min(0)
  @IsOptional()
  quantity_per_packet?: number;

  @ApiPropertyOptional({ example: 'PIECE' })
  @IsString()
  @IsOptional()
  unit?: string;

  @ApiPropertyOptional({ example: 0, description: 'Completed cartons from production' })
  @IsNumber()
  @Min(0)
  @IsOptional()
  completed_cartons?: number;

  @ApiPropertyOptional({ example: false, description: 'QC Passed status' })
  @IsBoolean()
  @IsOptional()
  qc_passed?: boolean;

  @ApiPropertyOptional({ example: 0, description: 'Packed cartons' })
  @IsNumber()
  @Min(0)
  @IsOptional()
  packed_cartons?: number;

  @ApiPropertyOptional({ example: 0, description: 'Shipped cartons' })
  @IsNumber()
  @Min(0)
  @IsOptional()
  shipped_cartons?: number;

  @ApiPropertyOptional({ example: 'PENDING', description: 'Item production status' })
  @IsString()
  @IsOptional()
  item_status?: string;
}

export class CreatePurchaseOrderDto {
  @ApiProperty({ example: 'MALTA-PO-2026-01', description: 'Unique PO Number' })
  @IsString()
  @IsNotEmpty()
  po_number: string;

  @ApiProperty({
    example: '2026-10-27T00:00:00.000Z',
    description: 'PO Issue Date (ISO format or YYYY-MM-DD)',
  })
  @IsString()
  @IsNotEmpty()
  po_date: string;

  @ApiPropertyOptional({
    example: '2026-11-15T00:00:00.000Z',
    description: 'Expected Shipping Date',
  })
  @IsString()
  @IsOptional()
  expected_shipping_date?: string;

  @ApiProperty({ example: 'cust-uuid-1', description: 'Customer ID' })
  @IsString()
  @IsNotEmpty()
  customer_id: string;

  @ApiProperty({ example: 'KDM TRADING, MALTA', description: 'Customer Name' })
  @IsString()
  @IsNotEmpty()
  customer_name: string;

  @ApiPropertyOptional({ example: 'Malta Industrial Zone' })
  @IsString()
  @IsOptional()
  customer_address?: string;

  @ApiPropertyOptional({ example: '+356 9912 3456' })
  @IsString()
  @IsOptional()
  customer_contact?: string;

  @ApiProperty({
    type: [PurchaseOrderItemDto],
    description: 'List of order items with cartons and packet details',
  })
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => PurchaseOrderItemDto)
  items: PurchaseOrderItemDto[];

  @ApiPropertyOptional({
    enum: PurchaseOrderStatus,
    example: PurchaseOrderStatus.CONFIRMED,
  })
  @IsEnum(PurchaseOrderStatus)
  @IsOptional()
  status?: PurchaseOrderStatus;

  @ApiPropertyOptional({ example: 'Fragile frozen cargo packaging' })
  @IsString()
  @IsOptional()
  notes?: string;
}

export class UpdatePurchaseOrderDto {
  @ApiPropertyOptional({ example: 'MALTA-PO-2026-01' })
  @IsString()
  @IsOptional()
  po_number?: string;

  @ApiPropertyOptional({ example: '2026-10-27T00:00:00.000Z' })
  @IsString()
  @IsOptional()
  po_date?: string;

  @ApiPropertyOptional({ example: '2026-11-15T00:00:00.000Z' })
  @IsString()
  @IsOptional()
  expected_shipping_date?: string;

  @ApiPropertyOptional({ example: 'cust-uuid-1' })
  @IsString()
  @IsOptional()
  customer_id?: string;

  @ApiPropertyOptional({ example: 'KDM TRADING, MALTA' })
  @IsString()
  @IsOptional()
  customer_name?: string;

  @ApiPropertyOptional({ example: 'Malta Industrial Zone' })
  @IsString()
  @IsOptional()
  customer_address?: string;

  @ApiPropertyOptional({ example: '+356 9912 3456' })
  @IsString()
  @IsOptional()
  customer_contact?: string;

  @ApiPropertyOptional({ type: [PurchaseOrderItemDto] })
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => PurchaseOrderItemDto)
  @IsOptional()
  items?: PurchaseOrderItemDto[];

  @ApiPropertyOptional({
    enum: PurchaseOrderStatus,
    example: PurchaseOrderStatus.CONFIRMED,
  })
  @IsEnum(PurchaseOrderStatus)
  @IsOptional()
  status?: PurchaseOrderStatus;

  @ApiPropertyOptional({ example: 'Notes update' })
  @IsString()
  @IsOptional()
  notes?: string;
}

