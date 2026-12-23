import { ApiProperty } from '@nestjs/swagger';
import { IsEnum } from 'class-validator';
import { UserAccountStatus } from '../../../database/schemas/user.schema';

export class UpdateUserAccountStatusDto {
  @ApiProperty({ enum: [UserAccountStatus.ACTIVE, UserAccountStatus.INACTIVE] })
  @IsEnum(UserAccountStatus)
  account_status: UserAccountStatus.ACTIVE | UserAccountStatus.INACTIVE;
}
