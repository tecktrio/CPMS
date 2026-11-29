import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import {
  ArrayMaxSize,
  ArrayMinSize,
  IsArray,
  IsNotEmpty,
  IsOptional,
  IsString,
  IsUUID,
} from 'class-validator';

export class AddUserDto {
  @ApiPropertyOptional({ description: 'ID of the selected registered account' })
  @IsUUID()
  @IsOptional()
  user_id?: string;

  @ApiPropertyOptional({
    example: 'tenant-uuid-001',
    description:
      'Tenant organization UUID where user is being added (optional if provided via X-Tenant-ID header)',
  })
  @IsString()
  @IsOptional()
  tenant_id?: string;

  @ApiPropertyOptional({
    example: 'operator_jane',
    description: 'Unique global username of the user to add to the tenant organization',
  })
  @IsString()
  @IsOptional()
  user_name?: string;

  @ApiPropertyOptional({
    example: 'operator.jane@example.com',
    description: 'Email address of the user to add to the tenant organization',
  })
  @IsString()
  @IsOptional()
  email_address?: string;

  @ApiProperty({
    example: ['dept-uuid-quality-control-002'],
    description:
      'The single Department ID assigned to the user within this tenant (1 user = 1 department).',
    type: [String],
  })
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(1)
  @IsString({ each: true })
  @IsNotEmpty()
  department_ids: string[];
}

