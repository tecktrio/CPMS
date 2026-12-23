import { Transform } from 'class-transformer';
import { IsBoolean, IsOptional, IsNotEmpty, IsNumber, IsString, Max, MaxLength, Min } from 'class-validator';

export class SaveRateChartEntryDto {
  @IsString()
  @IsNotEmpty()
  @MaxLength(100)
  item_id: string;

  @Transform(({ value }) => typeof value === 'string' ? value.trim().replace(/\s+/g, ' ') : value)
  @IsString()
  @IsNotEmpty()
  @MaxLength(100)
  country: string;

  @IsNumber()
  @Min(0)
  @Max(Number.MAX_SAFE_INTEGER / 10000)
  price: number;

  @IsOptional()
  @IsBoolean()
  create_only?: boolean;
}
