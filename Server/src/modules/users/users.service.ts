import { Injectable, NotFoundException } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model } from 'mongoose';
import { User, UserAccountStatus, UserDocument } from '../../database/schemas/user.schema';
import { Tenant, TenantDocument } from '../../database/schemas/tenant.schema';
import {
  TenantMembership,
  TenantMembershipDocument,
} from '../../database/schemas/tenant-membership.schema';
import { Department, DepartmentDocument } from '../../database/schemas/department.schema';
import { StorageService } from '../storage/storage.service';

@Injectable()
export class UsersService {
  constructor(
    @InjectModel(User.name)
    private readonly userModel: Model<UserDocument>,
    @InjectModel(TenantMembership.name)
    private readonly membershipModel: Model<TenantMembershipDocument>,
    @InjectModel(Tenant.name)
    private readonly tenantModel: Model<TenantDocument>,
    private readonly storageService: StorageService,
    @InjectModel(Department.name)
    private readonly departmentModel: Model<DepartmentDocument>,
  ) {}

  async searchGlobalUsers(query: string, currentTenantId: string, offset = 0) {
    const trimmed = (query || '').trim().replace(/^@/, '');
    const escaped = trimmed.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    const regex = new RegExp(escaped, 'i');

    return this.userModel.aggregate([
      {
        $match: {
          account_status: UserAccountStatus.ACTIVE,
          ...(trimmed && {
            $or: [
              { user_name: regex },
              { email_address: regex },
              { full_name: regex },
            ],
          }),
        },
      },
      {
        $lookup: {
          from: this.membershipModel.collection.name,
          localField: 'user_id',
          foreignField: 'user_id',
          pipeline: [
            {
              $match: {
                is_active: true,
                $or: [
                  { tenant_id: { $ne: currentTenantId } },
                  { 'department_ids.0': { $exists: true } },
                ],
              },
            },
            { $limit: 1 },
          ],
          as: 'active_memberships',
        },
      },
      {
        $lookup: {
          from: this.tenantModel.collection.name,
          localField: 'user_id',
          foreignField: 'admin_user_id',
          pipeline: [{ $match: { is_active: true } }, { $limit: 1 }],
          as: 'owned_tenants',
        },
      },
      { $match: { active_memberships: { $size: 0 }, owned_tenants: { $size: 0 } } },
      { $sort: { user_name: 1, user_id: 1 } },
      ...(offset > 0 ? [{ $skip: offset }] : []),
      { $limit: 20 },
      {
        $project: {
          _id: 0,
          user_id: 1,
          user_name: 1,
          full_name: 1,
          email_address: 1,
          avatar_url: 1,
          phone_number: 1,
          is_available: { $literal: true },
          is_in_current_tenant: { $literal: false },
          is_in_other_tenant: { $literal: false },
          other_tenant_name: { $literal: null },
        },
      },
    ]);
  }

  async findAllInTenant(tenantId: string) {
    const [tenant, memberships, administrator] = await Promise.all([
      this.tenantModel.findOne({ tenant_id: tenantId, is_active: true }),
      this.membershipModel.find({ tenant_id: tenantId, is_active: true }),
      this.departmentModel.findOne({
        department_name: 'Administrator',
        is_active: true,
      }),
    ]);

    const membershipsByUser = new Map(memberships.map((m) => [m.user_id, m]));
    const userIds = new Set(membershipsByUser.keys());
    if (tenant?.admin_user_id) userIds.add(tenant.admin_user_id);
    const users = await this.userModel.find({ user_id: { $in: [...userIds] } });

    return users.map((u) => {
      const isOwner = u.user_id === tenant?.admin_user_id;
      return {
        user_id: u.user_id,
        user_name: u.user_name,
        full_name: u.full_name,
        email_address: u.email_address,
        avatar_url: u.avatar_url || null,
        department_ids: isOwner
          ? (administrator ? [administrator.department_id] : [])
          : (membershipsByUser.get(u.user_id)?.department_ids || []),
        is_organization_owner: isOwner,
        account_status: u.account_status,
      };
    });
  }

  async findOne(userId: string) {
    const user = await this.userModel.findOne({ user_id: userId });
    if (!user) {
      throw new NotFoundException('User not found');
    }
    return user;
  }

  async updateAvatar(userId: string, avatarUrl: string | null) {
    const user = await this.userModel.findOne({ user_id: userId });
    if (!user) {
      throw new NotFoundException('User not found');
    }

    // Delete old avatar from S3 if replacing with a new one or removing
    if (user.avatar_url && user.avatar_url !== avatarUrl) {
      await this.storageService.deleteFile(user.avatar_url);
    }

    user.avatar_url = avatarUrl;
    await user.save();

    return {
      user_id: user.user_id,
      full_name: user.full_name,
      email_address: user.email_address,
      avatar_url: user.avatar_url,
    };
  }

  async removeAvatar(userId: string) {
    return this.updateAvatar(userId, null);
  }

  async updateProfile(
    userId: string,
    data: { full_name?: string; phone_number?: string },
  ) {
    const user = await this.userModel.findOne({ user_id: userId });
    if (!user) {
      throw new NotFoundException('User not found');
    }

    if (data.full_name !== undefined && data.full_name.trim().length > 0) {
      user.full_name = data.full_name.trim();
    }
    if (data.phone_number !== undefined) {
      user.phone_number = data.phone_number ? data.phone_number.trim() : null;
    }

    await user.save();

    return {
      user_id: user.user_id,
      full_name: user.full_name,
      email_address: user.email_address,
      avatar_url: user.avatar_url || null,
      phone_number: user.phone_number || null,
      department_id: user.department_id,
      account_status: user.account_status,
    };
  }
}

