import { productionManagerPoPermissions, QUALITY_DEPARTMENT_NAME } from '../departments/departments.constants';
import {
  Injectable,
  NotFoundException,
  ForbiddenException,
  BadRequestException,
  ConflictException,
} from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model } from 'mongoose';
import { v4 as uuidv4 } from 'uuid';
import { Tenant, TenantDocument } from '../../database/schemas/tenant.schema';
import {
  TenantMembership,
  TenantMembershipDocument,
} from '../../database/schemas/tenant-membership.schema';
import {
  User,
  UserDocument,
  UserAccountStatus,
} from '../../database/schemas/user.schema';
import { Item, ItemDocument } from '../../database/schemas/item.schema';
import {
  StoreRoom,
  StoreRoomDocument,
} from '../../database/schemas/store-room.schema';
import {
  StockBatch,
  StockBatchDocument,
} from '../../database/schemas/stock-batch.schema';
import {
  PurchaseOrder,
  PurchaseOrderDocument,
} from '../../database/schemas/purchase-order.schema';
import {
  Department,
  DepartmentDocument,
} from '../../database/schemas/department.schema';
import {
  Customer,
  CustomerDocument,
} from '../../database/schemas/customer.schema';
import {
  OtpRecord,
  OtpRecordDocument,
} from '../../database/schemas/otp-record.schema';
import { CreateTenantDto } from './dtos/create-tenant.dto';
import { InviteUserDto } from './dtos/invite-user.dto';
import { AddUserDto } from './dtos/add-user.dto';
import { UpdateTenantUserDto } from './dtos/update-tenant-user.dto';
import { DepartmentsService } from '../departments/departments.service';

@Injectable()
export class TenantsService {
  constructor(
    @InjectModel(Tenant.name)
    private readonly tenantModel: Model<TenantDocument>,
    @InjectModel(TenantMembership.name)
    private readonly membershipModel: Model<TenantMembershipDocument>,
    @InjectModel(User.name)
    private readonly userModel: Model<UserDocument>,
    @InjectModel(Item.name)
    private readonly itemModel: Model<ItemDocument>,
    @InjectModel(StoreRoom.name)
    private readonly storeRoomModel: Model<StoreRoomDocument>,
    @InjectModel(StockBatch.name)
    private readonly stockBatchModel: Model<StockBatchDocument>,
    @InjectModel(PurchaseOrder.name)
    private readonly purchaseOrderModel: Model<PurchaseOrderDocument>,
    @InjectModel(Department.name)
    private readonly departmentModel: Model<DepartmentDocument>,
    @InjectModel(Customer.name)
    private readonly customerModel: Model<CustomerDocument>,
    @InjectModel(OtpRecord.name)
    private readonly otpRecordModel: Model<OtpRecordDocument>,
    private readonly departmentsService: DepartmentsService,
  ) {}

  async createTenant(userId: string, dto: CreateTenantDto) {
    // Ensure user does not already own or belong to another organization
    const existingOwnership = await this.tenantModel.findOne({
      admin_user_id: userId,
      is_active: true,
    });
    if (existingOwnership) {
      throw new BadRequestException(
        `You already own an organization (${existingOwnership.company_name}). A user can belong to only one organization.`,
      );
    }

    const existingMembership = await this.membershipModel.findOne({
      user_id: userId,
      is_active: true,
    });
    if (existingMembership) {
      throw new BadRequestException(
        'You already belong to an organization. A user can belong to only one organization.',
      );
    }

    const tenantId = uuidv4();

    const newTenant = new this.tenantModel({
      tenant_id: tenantId,
      company_name: dto.company_name.trim(),
      admin_user_id: userId,
      is_active: true,
    });

    await newTenant.save();

    // Automatically seed the 9 fixed preset departments for the new tenant
    const seededDepts = await this.departmentsService.seedFixedDepartments(tenantId);
    const administrator = seededDepts.find((d) => d.department_name === 'Administrator');

    const membership = new this.membershipModel({
      membership_id: uuidv4(),
      user_id: userId,
      tenant_id: tenantId,
      department_ids: [administrator.department_id],
      is_active: true,
    });

    await membership.save();

    return {
      message: 'Tenant created successfully',
      tenant: newTenant,
    };
  }

  async getUserTenants(userId: string) {
    const memberships = await this.membershipModel.find({
      user_id: userId,
      is_active: true,
    });

    const tenantIds = memberships.map((m) => m.tenant_id);

    const tenants = await this.tenantModel.find({
      $or: [
        { tenant_id: { $in: tenantIds } },
        { admin_user_id: userId },
      ],
      is_active: true,
    });

    return tenants.map((tenant) => ({
      tenant_id: tenant.tenant_id,
      company_name: tenant.company_name,
      admin_user_id: tenant.admin_user_id,
      is_admin: tenant.admin_user_id === userId,
      has_all_departments_access: false,
      department_ids: memberships.find((m) => m.tenant_id === tenant.tenant_id)?.department_ids || [],
      created_at: (tenant as any).created_at,
    }));
  }

  async getTenantById(tenantId: string, userId: string) {
    const tenant = await this.tenantModel.findOne({
      tenant_id: tenantId,
      is_active: true,
    });

    if (!tenant) {
      throw new NotFoundException('Tenant not found');
    }

    const membership = await this.membershipModel.findOne({
      user_id: userId,
      tenant_id: tenantId,
      is_active: true,
    });

    if (!membership) {
      throw new ForbiddenException('Access denied to this tenant');
    }

    const isAdmin = tenant.admin_user_id === userId;
    const depts = isAdmin
      ? await this.getAdministratorDepartments(tenantId)
      : await this.departmentsService.findByIds(tenantId, membership.department_ids || []);
    const permissions = Array.from(
      new Set([...depts.flatMap((d) => d.permission_ids || []), ...productionManagerPoPermissions(depts)]),
    );

    return {
      tenant_id: tenant.tenant_id,
      company_name: tenant.company_name,
      admin_user_id: tenant.admin_user_id,
      is_admin: isAdmin,
      has_all_departments_access: false,
      department_ids: depts.map((d) => d.department_id),
      departments: depts,
      permissions,
    };
  }

  async getMyPermissions(tenantId: string, userId: string) {
    const tenant = await this.tenantModel.findOne({
      tenant_id: tenantId,
      is_active: true,
    });

    if (!tenant) {
      throw new NotFoundException('Tenant not found');
    }

    const allSystemPerms = [
      'permission.item.read',
      'permission.item.create',
      'permission.item.update',
      'permission.item.delete',
      'permission.item_category.manage',
      'permission.packaging_material.manage',
      'permission.storeroom.read',
      'permission.storeroom.create',
      'permission.storeroom.update',
      'permission.storeroom.delete',
      'permission.department.read',
      'permission.department.create',
      'permission.department.update',
      'permission.department.delete',
      'permission.user.read',
      'permission.user.add',
      'permission.user.update',
      'permission.user.delete',
      'permission.po.create',
      'permission.po.read',
      'permission.po.update',
      'permission.po.delete',
      'permission.batch.read',
      'permission.batch.create',
      'permission.batch.update',
      'permission.batch.deduct',
      'permission.production.read',
      'permission.production.create',
      'permission.production.update',
      'permission.production.delete',
      'permission.qc.read',
      'permission.qc.create',
      'permission.qc.update',
      'permission.packing.update',
      'permission.export.update',
    ];

    const isAdmin = tenant.admin_user_id === userId;

    if (isAdmin) {
      const depts = await this.getAdministratorDepartments(tenantId);
      const permissions = Array.from(
        new Set([...allSystemPerms, ...depts.flatMap((d) => d.permission_ids || [])]),
      );
      return {
        tenant_id: tenantId,
        company_name: tenant.company_name,
        is_admin: true,
        has_all_departments_access: false,
        department_ids: depts.map((d) => d.department_id),
        departments: depts,
        permissions,
      };
    }

    const membership = await this.membershipModel.findOne({
      user_id: userId,
      tenant_id: tenantId,
      is_active: true,
    });

    if (!membership) {
      return {
        tenant_id: tenantId,
        is_admin: false,
        has_all_departments_access: false,
        department_ids: [],
        departments: [],
        permissions: [],
      };
    }

    let depts = await this.departmentsService.findByIds(
      tenantId,
      membership.department_ids || [],
    );

    // Self-healing: If user has no active departments found (due to legacy department IDs), auto-resolve
    if (depts.length === 0) {
      const fixedDepts = await this.departmentsService.findAll(tenantId);
      if (fixedDepts.length > 0) {
        const oldDepts = await this.departmentModel.find({
          $or: [{ tenant_id: tenantId }, { tenant_id: null }],
          department_id: { $in: membership.department_ids || [] },
        });

        const recoveredDeptIds: string[] = [];
        for (const oldD of oldDepts) {
          const oldName = (oldD.department_name || '').trim().toLowerCase();
          if (!oldName) continue;
          const mapped = fixedDepts.find((f) => {
            const fName = f.department_name.toLowerCase();
            return fName === oldName ||
              (fName === 'qc' && QUALITY_DEPARTMENT_NAME.test(oldName)) ||
              (fName !== 'administrator' &&
              (fName.includes(oldName) || oldName.includes(fName)));
          });
          if (mapped) recoveredDeptIds.push(mapped.department_id);
        }

        const newDeptIds = [...new Set(recoveredDeptIds)];
        if (newDeptIds.length > 0) {
          membership.department_ids = newDeptIds;
          await this.membershipModel.updateOne(
            { _id: membership._id },
            { $set: { department_ids: newDeptIds } },
          );
        }

        depts = fixedDepts.filter((d) => newDeptIds.includes(d.department_id));
      }
    }

    const permissionsSet = new Set<string>([
      ...depts.flatMap((d) => d.permission_ids || []),
      ...productionManagerPoPermissions(depts),
    ]);

    if (depts.some((department) => QUALITY_DEPARTMENT_NAME.test(department.department_name))) {
      permissionsSet.add('permission.qc.check');
    }

    // Auto-grant read permission if user has any other permission in that module
    for (const p of Array.from(permissionsSet)) {
      const parts = p.split('.');
      if (parts.length >= 3) {
        permissionsSet.add(`permission.${parts[1]}.read`);
      }
    }

    return {
      tenant_id: tenantId,
      company_name: tenant.company_name,
      is_admin: false,
      has_all_departments_access: false,
      department_ids: membership.department_ids || [],
      departments: depts,
      permissions: Array.from(permissionsSet),
    };
  }

  private async getAdministratorDepartments(tenantId: string) {
    const departments = await this.departmentsService.findAll(tenantId);
    return departments.filter((department) => department.department_name === 'Administrator');
  }

  async addUserToTenant(
    headerTenantId: string | undefined,
    requestingUserId: string,
    dto: AddUserDto,
  ) {
    const effectiveTenantId = dto.tenant_id || headerTenantId;

    if (!effectiveTenantId) {
      throw new BadRequestException(
        'Tenant ID must be specified either in the request body (tenant_id) or via the X-Tenant-ID header',
      );
    }

    const tenant = await this.tenantModel.findOne({
      tenant_id: effectiveTenantId,
      is_active: true,
    });

    if (!tenant) {
      throw new NotFoundException('Tenant organization not found');
    }

    if (tenant.admin_user_id !== requestingUserId) {
      throw new ForbiddenException(
        'Only the Tenant Admin can add users to this organization',
      );
    }

    if (!dto.department_ids || dto.department_ids.length !== 1) {
      throw new BadRequestException(
        'A user in a tenant must be assigned to exactly 1 department.',
      );
    }

    // Validate that all specified departments exist, belong to this tenant, and are active
    await this.departmentsService.validateDepartmentsExist(
      effectiveTenantId,
      dto.department_ids,
    );

    const userId = dto.user_id?.trim();
    const username = dto.user_name?.trim().toLowerCase().replace(/^@/, '');
    const email = dto.email_address?.trim().toLowerCase();
    if (!userId && !username && !email) {
      throw new BadRequestException('Select an existing registered user.');
    }

    let targetUser: UserDocument | null;
    if (userId || username) {
      targetUser = await this.userModel.findOne(
        userId ? { user_id: userId } : { user_name: username },
      );
    } else {
      const matches = await this.userModel.find({ email_address: email }).limit(2);
      if (matches.length > 1) {
        throw new BadRequestException('Multiple accounts use this email. Select the account by username.');
      }
      targetUser = matches[0] ?? null;
    }

    if (targetUser?.user_id === tenant.admin_user_id) {
      throw new ForbiddenException('The organization owner must remain in Administrator.');
    }
    if (!targetUser || targetUser.account_status !== UserAccountStatus.ACTIVE) {
      throw new NotFoundException('No active registered account found for this user.');
    }

    const ownedTenant = await this.tenantModel.findOne({
      admin_user_id: targetUser.user_id,
      is_active: true,
    });
    if (ownedTenant) {
      throw new ConflictException('This user already owns an organization.');
    }

    let membership: TenantMembershipDocument;
    try {
      membership = await this.membershipModel.findOneAndUpdate(
        {
          user_id: targetUser.user_id,
          $or: [
            { is_active: false },
            { tenant_id: effectiveTenantId, 'department_ids.0': { $exists: false } },
          ],
        },
        {
          $set: {
            tenant_id: effectiveTenantId,
            department_ids: dto.department_ids,
            is_active: true,
          },
        },
        { upsert: true, new: true, setDefaultsOnInsert: true },
      );
    } catch (error) {
      if (error?.code === 11000) {
        throw new ConflictException('This user already has a department or belongs to another organization.');
      }
      throw error;
    }

    return {
      message: 'User added to tenant and assigned to departments successfully',
      membership,
      user: {
        user_id: targetUser.user_id,
        user_name: targetUser.user_name,
        email_address: targetUser.email_address,
        full_name: targetUser.full_name,
        account_status: targetUser.account_status,
      },
    };
  }

  async inviteUser(
    tenantId: string,
    requestingUserId: string,
    dto: InviteUserDto,
  ) {
    return this.addUserToTenant(tenantId, requestingUserId, {
      ...dto,
      tenant_id: tenantId,
    });
  }

  async updateTenantUser(
    headerTenantId: string | undefined,
    requestingUserId: string,
    targetUserId: string,
    dto: UpdateTenantUserDto,
  ) {
    const effectiveTenantId = dto.tenant_id || headerTenantId;

    if (!effectiveTenantId) {
      throw new BadRequestException(
        'Tenant ID must be specified either in the request body (tenant_id) or via the X-Tenant-ID header',
      );
    }

    const tenant = await this.tenantModel.findOne({
      tenant_id: effectiveTenantId,
      is_active: true,
    });

    if (!tenant) {
      throw new NotFoundException('Tenant organization not found');
    }

    if (tenant.admin_user_id !== requestingUserId) {
      throw new ForbiddenException(
        'Only the Tenant Admin can update users in this organization',
      );
    }

    if (targetUserId === tenant.admin_user_id) {
      throw new ForbiddenException('The organization owner must remain in Administrator.');
    }

    if (!dto.department_ids || dto.department_ids.length !== 1) {
      throw new BadRequestException(
        'A user in a tenant must be assigned to exactly 1 department.',
      );
    }

    // Validate that all specified departments exist, belong to this tenant, and are active
    await this.departmentsService.validateDepartmentsExist(
      effectiveTenantId,
      dto.department_ids,
    );

    const membership = await this.membershipModel.findOne({
      user_id: targetUserId,
      tenant_id: effectiveTenantId,
      is_active: true,
    });

    if (!membership) {
      throw new NotFoundException(
        `Active membership for user "${targetUserId}" not found in this tenant organization`,
      );
    }

    membership.department_ids = dto.department_ids;
    await membership.save();

    const user = await this.userModel.findOne({ user_id: targetUserId });

    return {
      message: 'Tenant user department assignments updated successfully',
      membership,
      user: user
        ? {
            user_id: user.user_id,
            email_address: user.email_address,
            full_name: user.full_name,
            account_status: user.account_status,
          }
        : null,
    };
  }

  async removeUserFromTenant(
    headerTenantId: string | undefined,
    requestingUserId: string,
    targetUserId: string,
  ) {
    const effectiveTenantId = headerTenantId;

    if (!effectiveTenantId) {
      throw new BadRequestException(
        'Tenant ID must be specified via the X-Tenant-ID header',
      );
    }

    const tenant = await this.tenantModel.findOne({
      tenant_id: effectiveTenantId,
      is_active: true,
    });

    if (!tenant) {
      throw new NotFoundException('Tenant organization not found');
    }

    if (tenant.admin_user_id !== requestingUserId) {
      throw new ForbiddenException(
        'Only the Tenant Admin can remove users from this organization',
      );
    }

    if (targetUserId === requestingUserId || targetUserId === tenant.admin_user_id) {
      throw new BadRequestException(
        'The Tenant Admin cannot be removed from their own organization. Please transfer admin rights first or delete the organization.',
      );
    }

    const membership = await this.membershipModel.findOne({
      user_id: targetUserId,
      tenant_id: effectiveTenantId,
      is_active: true,
    });

    if (!membership) {
      throw new NotFoundException(
        `Active membership for user "${targetUserId}" not found in this tenant organization`,
      );
    }

    membership.is_active = false;
    membership.department_ids = [];
    await membership.save();

    return {
      message: 'User removed from tenant organization successfully',
      user_id: targetUserId,
      tenant_id: effectiveTenantId,
    };
  }

  async updateUserAccountStatus(
    tenantId: string | undefined,
    requestingUserId: string,
    targetUserId: string,
    accountStatus: UserAccountStatus.ACTIVE | UserAccountStatus.INACTIVE,
  ) {
    if (!tenantId) {
      throw new BadRequestException('Tenant ID must be specified via the X-Tenant-ID header');
    }
    const tenant = await this.tenantModel.findOne({ tenant_id: tenantId, is_active: true });
    if (!tenant) throw new NotFoundException('Tenant organization not found');
    if (tenant.admin_user_id !== requestingUserId) {
      throw new ForbiddenException('Only the Tenant Admin can update user account status');
    }
    if (targetUserId === tenant.admin_user_id) {
      throw new ForbiddenException('The organization owner account cannot be deactivated here.');
    }
    const membership = await this.membershipModel.findOne({
      tenant_id: tenantId,
      user_id: targetUserId,
      is_active: true,
    });
    if (!membership) throw new NotFoundException('Active tenant membership not found');
    const user = await this.userModel.findOne({ user_id: targetUserId });
    if (!user) throw new NotFoundException('User account not found');
    user.account_status = accountStatus;
    await user.save();
    return {
      message: accountStatus === UserAccountStatus.ACTIVE
        ? 'User account activated successfully'
        : 'User account deactivated successfully',
      user_id: targetUserId,
      account_status: user.account_status,
    };
  }

  async removeUserFromDepartment(
    headerTenantId: string | undefined,
    requestingUserId: string,
    targetUserId: string,
    departmentId: string,
  ) {
    const effectiveTenantId = headerTenantId;

    if (!effectiveTenantId) {
      throw new BadRequestException(
        'Tenant ID must be specified via the X-Tenant-ID header',
      );
    }

    const tenant = await this.tenantModel.findOne({
      tenant_id: effectiveTenantId,
      is_active: true,
    });

    if (!tenant) {
      throw new NotFoundException('Tenant organization not found');
    }

    if (tenant.admin_user_id !== requestingUserId) {
      throw new ForbiddenException(
        'Only the Tenant Admin can modify department assignments in this organization',
      );
    }

    if (targetUserId === tenant.admin_user_id) {
      throw new ForbiddenException('The organization owner must remain in Administrator.');
    }

    const membership = await this.membershipModel.findOne({
      user_id: targetUserId,
      tenant_id: effectiveTenantId,
      is_active: true,
    });

    if (!membership) {
      throw new NotFoundException(
        `Active membership for user "${targetUserId}" not found in this tenant organization`,
      );
    }

    if (!membership.department_ids.includes(departmentId)) {
      throw new NotFoundException(
        `User "${targetUserId}" is not assigned to department "${departmentId}" in this organization`,
      );
    }

    membership.department_ids = membership.department_ids.filter(
      (id) => id !== departmentId,
    );
    await membership.save();

    return {
      message: `User removed from department "${departmentId}" successfully`,
      membership,
    };
  }

  /**
   * Permanently deletes a tenant organization and all its connected records.
   * Only the tenant's admin user can execute this.
   */
  async deleteTenant(userId: string, tenantId: string) {
    const tenant = await this.tenantModel.findOne({ tenant_id: tenantId });
    if (!tenant) {
      throw new NotFoundException('Organization not found');
    }

    if (tenant.admin_user_id !== userId) {
      throw new ForbiddenException(
        'Only the Tenant Admin can delete this organization',
      );
    }

    // 1. Delete all resources scoped by tenant_id
    await Promise.all([
      this.itemModel.deleteMany({ tenant_id: tenantId }),
      this.storeRoomModel.deleteMany({ tenant_id: tenantId }),
      this.stockBatchModel.deleteMany({ tenant_id: tenantId }),
      this.purchaseOrderModel.deleteMany({ tenant_id: tenantId }),
      this.customerModel.deleteMany({ tenant_id: tenantId }),
      this.membershipModel.deleteMany({ tenant_id: tenantId }),
      this.tenantModel.deleteOne({ tenant_id: tenantId }),
    ]);

    return {
      success: true,
      message: `Organization "${tenant.company_name}" and all connected data have been permanently deleted`,
      tenant_id: tenantId,
    };
  }
}

