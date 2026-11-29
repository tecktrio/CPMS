import { UserAccountStatus } from './schemas/user.schema';

export const assignableStaffAccount = {
  account_status: UserAccountStatus.ACTIVE,
  department_id: { $in: [null, ''] },
};

export function blockingStaffMembership(tenantId: string) {
  return {
    $or: [
      { 'department_ids.0': { $exists: true } },
      { tenant_id: { $ne: tenantId }, is_active: true },
    ],
  };
}
