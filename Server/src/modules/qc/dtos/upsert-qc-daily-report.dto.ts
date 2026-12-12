import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsBoolean,
  IsInt,
  IsObject,
  IsOptional,
  IsString,
  Matches,
  Min,
} from 'class-validator';

export class UpsertQcDailyReportDto {
  @ApiProperty({ example: '2026-12-12' })
  @IsString()
  @Matches(/^\d{4}-\d{2}-\d{2}$/, {
    message: 'report_date must be YYYY-MM-DD',
  })
  report_date: string;

  @ApiProperty({ type: Object })
  @IsObject()
  payload: Record<string, any>;

  @ApiPropertyOptional({ example: 10 })
  @IsOptional()
  @IsInt()
  @Min(0)
  completed_fields?: number;

  @ApiPropertyOptional({ example: 19 })
  @IsOptional()
  @IsInt()
  @Min(0)
  total_fields?: number;

  @ApiPropertyOptional({ example: false })
  @IsOptional()
  @IsBoolean()
  mark_completed?: boolean;
}
