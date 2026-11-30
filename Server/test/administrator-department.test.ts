import * as assert from 'node:assert/strict';
import { test } from 'node:test';
import { ConflictException, ForbiddenException, NotFoundException } from '@nestjs/common';
import { PermissionsGuard } from '../src/common/guards/permissions.guard';
import { PERMISSIONS_KEY } from '../src/common/decorators/require-permissions.decorator';
import { DepartmentsService } from '../src/modules/departments/departments.service';
import { TenantsService } from '../src/modules/tenants/tenants.service';
import { UsersService } from '../src/modules/users/users.service';

const administrator = {
  department_id: 'admin',
  department_name: 'Administrator',
  permission_ids: ['permission.user.read'],
};
const sales = {
  department_id: 'sales',
  department_name: 'Sales',
  permission_ids: ['permission.po.read'],
};
const tenant = { tenant_id: 'tenant', admin_user_id: 'owner' };

test('existing owner and Administrator memberships are limited to Administrator', async () => {
  const staff = {
    user_id: 'staff',
    department_ids: ['admin', 'sales'],
    is_active: false,
    async save() {},
  };
  let ownerDepartmentIds: string[] = [];
  const service = new DepartmentsService(null, {
    find: async () => [tenant],
  } as never, {
    find: async () => [{ user_id: 'owner', department_ids: ['admin', 'sales'] }, staff],
    async updateOne(filter, update) {
      assert.deepEqual(filter, { tenant_id: 'tenant', user_id: 'owner' });
      ownerDepartmentIds = update.$set.department_ids;
    },
  } as never, null);
  service.seedFixedDepartments = async () => [administrator, sales] as never;

  await service.migrateAllTenantsToFixedDepartments();

  assert.deepEqual(ownerDepartmentIds, ['admin']);
  assert.deepEqual(staff.department_ids, ['admin']);
  assert.equal(staff.is_active, false);
});

test('tenant access only reports the Administrator department for owners and Administrator staff', async () => {
  const service = new TenantsService(
    { findOne: async () => tenant } as never,
    { findOne: async () => ({ department_ids: ['admin'] }) } as never,
    null, null, null, null, null, null, null, null,
    {
      findAll: async () => [administrator, sales],
      findByIds: async () => [administrator],
    } as never,
  );

  for (const userId of ['owner', 'staff']) {
    const access = await service.getMyPermissions('tenant', userId);
    assert.deepEqual(access.department_ids, ['admin']);
    assert.equal(access.has_all_departments_access, false);
    assert.equal(access.is_admin, userId === 'owner');
  }
});

test('Administrator staff must have the permission required by a guarded operation', async () => {
  const guard = new PermissionsGuard(
    {
      getAllAndOverride: (key) =>
        key === PERMISSIONS_KEY ? ['permission.po.read'] : undefined,
    } as never,
    { findOne: async () => tenant } as never,
    null,
    { find: async () => [administrator] } as never,
  );

  await assert.rejects(guard.canActivate({
    getHandler: () => null,
    getClass: () => null,
    switchToHttp: () => ({
      getRequest: () => ({
        tenant_id: 'tenant',
        user: { user_id: 'staff' },
        tenant_membership: { department_ids: ['admin'] },
      }),
    }),
  } as never), ForbiddenException);
});


test('tenant roster reports the owner only in Administrator despite legacy assignments', async () => {
  const service = new UsersService(
    { find: async () => [{ user_id: 'owner' }, { user_id: 'staff' }] } as never,
    { find: async () => [
      { user_id: 'owner', department_ids: ['admin', 'sales'] },
      { user_id: 'staff', department_ids: ['sales'] },
    ] } as never,
    { findOne: async () => tenant } as never,
    null,
    { findOne: async () => administrator } as never,
  );

  const users = await service.findAllInTenant('tenant');
  assert.deepEqual(users.map(({ user_id, department_ids, is_organization_owner }) => ({
    user_id, department_ids, is_organization_owner,
  })), [
    { user_id: 'owner', department_ids: ['admin'], is_organization_owner: true },
    { user_id: 'staff', department_ids: ['sales'], is_organization_owner: false },
  ]);
});

test('the owner cannot be assigned through add, update, or department removal', async () => {
  const service = new TenantsService(
    { findOne: async () => tenant } as never,
    null,
    { findOne: async () => ({ user_id: 'owner' }) } as never,
    null, null, null, null, null, null, null,
    { validateDepartmentsExist: async () => {} } as never,
  );

  await assert.rejects(service.addUserToTenant('tenant', 'owner', {
    user_name: 'owner',
    department_ids: ['sales'],
  }), ForbiddenException);
  await assert.rejects(service.updateTenantUser('tenant', 'owner', 'owner', {
    department_ids: ['sales'],
  }), ForbiddenException);
  await assert.rejects(service.removeUserFromDepartment('tenant', 'owner', 'owner', 'admin'),
    ForbiddenException);
});


test('adding staff rejects an unknown email and a pending account', async () => {
  const service = new TenantsService(
    { findOne: async () => tenant } as never,
    null,
    {
      find: () => ({ limit: async () => [] }),
      findOne: async () => ({ user_id: 'pending', account_status: 'PENDING_ACTIVATION' }),
    } as never,
    null, null, null, null, null, null, null,
    { validateDepartmentsExist: async () => {} } as never,
  );

  for (const lookup of [{ email_address: 'missing@example.com' }, { user_id: 'pending' }]) {
    await assert.rejects(service.addUserToTenant('tenant', 'owner', {
      ...lookup,
      department_ids: ['sales'],
    }), NotFoundException);
  }
});

test('adding staff assigns the selected registered account and rejects an occupied membership', async () => {
  let assigned = false;
  const service = new TenantsService(
    { findOne: async (filter) => filter.tenant_id ? tenant : null } as never,
    {
      async findOneAndUpdate(filter, update) {
        assert.equal(filter.user_id, 'staff');
        assert.deepEqual(update.$set, {
          tenant_id: 'tenant', department_ids: ['sales'], is_active: true,
        });
        if (assigned) throw Object.assign(new Error('Duplicate membership'), { code: 11000 });
        assigned = true;
        return { user_id: 'staff', ...update.$set };
      },
    } as never,
    {
      findOne: async (filter) => {
        assert.deepEqual(filter, { user_id: 'staff' });
        return { user_id: 'staff', account_status: 'ACTIVE' };
      },
    } as never,
    null, null, null, null, null, null, null,
    { validateDepartmentsExist: async () => {} } as never,
  );

  const selection = { user_id: 'staff', department_ids: ['sales'] };
  const result = await service.addUserToTenant('tenant', 'owner', selection);
  assert.equal(result.membership.user_id, 'staff');
  await assert.rejects(service.addUserToTenant('tenant', 'owner', selection), ConflictException);
});

test('Production Managers receive PO creation permission from a pre-upgrade department record', async () => {
  const department = {
    department_id: 'legacy-planning',
    department_name: 'Production Manager',
    permission_ids: ['permission.po.read', 'permission.production.read'],
  };
  const service = new TenantsService(
    { findOne: async () => tenant } as never,
    { findOne: async () => ({ department_ids: [department.department_id] }) } as never,
    null, null, null, null, null, null, null, null,
    { findByIds: async () => [department] } as never,
  );

  const access = await service.getMyPermissions('tenant', 'planner');
  assert.ok(access.permissions.includes('permission.po.create'));

  const guard = new PermissionsGuard(
    { getAllAndOverride: (key) => key === PERMISSIONS_KEY ? ['permission.po.create'] : undefined } as never,
    { findOne: async () => tenant } as never,
    null,
    { find: async () => [department] } as never,
  );
  assert.equal(await guard.canActivate({
    getHandler: () => null,
    getClass: () => null,
    switchToHttp: () => ({
      getRequest: () => ({
        tenant_id: 'tenant',
        user: { user_id: 'planner' },
        tenant_membership: { department_ids: [department.department_id] },
      }),
    }),
  } as never), true);
});
