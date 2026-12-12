import * as assert from 'node:assert/strict';
import { test } from 'node:test';
import { BadRequestException, ConflictException, ForbiddenException, NotFoundException } from '@nestjs/common';
import { PurchaseOrderStatus } from '../src/database/schemas/purchase-order.schema';
import { CreatePurchaseOrderDto } from '../src/modules/purchase-orders/dtos/purchase-order.dto';
import { PurchaseOrdersController } from '../src/modules/purchase-orders/purchase-orders.controller';
import { PurchaseOrdersService } from '../src/modules/purchase-orders/purchase-orders.service';
import { OrderWorkController } from '../src/modules/purchase-orders/order-work.controller';
import { ItemAssignmentStage, OrderWorkService } from '../src/modules/purchase-orders/order-work.service';
import { DepartmentsService } from '../src/modules/departments/departments.service';
import { AssignmentStaffService } from '../src/modules/production/assignment-staff.service';
import { ProductionService } from '../src/modules/production/production.service';
import { availablePackingPackets } from '../src/modules/production/production-completion';
import { StoreRoomsService } from '../src/modules/store-rooms/store-rooms.service';

function query<T>(data: T) {
  return {
    sort() { return this; },
    select() { return this; },
    lean: async () => data,
  };
}

const order = {
  po_id: 'po',
  po_number: 'PO-124',
  tenant_id: 'tenant',
  status: 'CONFIRMED',
  customer_name: 'Customer',
  customer_address: 'Private address',
  total_cartons: 10,
  items: [
    { item_id: 'first', item_name: 'First', qa_user_id: 'my-user', cartons: 5, completed_cartons: 5, packed_cartons: 3 },
    { item_id: 'second', item_name: 'Second', qa_user_id: 'other-user', cartons: 5, packed_cartons: 1 },
  ],
};

const assignment = {
  assignment_id: 'assignment',
  po_id: 'po',
  item_id: 'first',
  supervisor_user_id: 'my-user',
  assigned_cartons: 5,
  completed_cartons: 2,
};

function work(orders: object, assignments: object = {}) {
  return new OrderWorkService(orders as never, assignments as never, null, null, null, null);
}

test('supervisor records are filtered to the signed-in user and their assigned items', async () => {
  let orderFilter: any;
  let assignmentFilter: any;
  const service = work({
    find(filter: any) {
      orderFilter = filter;
      return query([order]);
    },
  }, {
    find(filter: any) {
      assignmentFilter = filter;
      return query([assignment]);
    },
  });
  const [result] = await service.list('tenant', 'my-user', 'SUPERVISOR');
  assert.equal(assignmentFilter.tenant_id, 'tenant');
  assert.equal(assignmentFilter.supervisor_user_id, 'my-user');
  assert.deepEqual(orderFilter.po_id, { $in: ['po'] });
  assert.equal(orderFilter.status.$in.includes('DRAFT'), false);
  assert.ok('items' in result);
  assert.deepEqual(result.items.map((item) => item.item_id), ['first']);
  assert.equal('customer_address' in result, false);
});

test('QA records contain only assigned lines and checks require matching tenant and owner', async () => {
  const service = work({
    find: () => query([order]),
    findOne(filter: any) {
      assert.equal(filter.tenant_id, 'tenant');
      assert.equal(filter.po_id, 'po');
      assert.deepEqual(filter.items.$elemMatch, {
        item_id: 'second', qa_user_id: 'my-user', qa_checked_at: null,
      });
      return query(null);
    },
    updateOne() { assert.fail('An unassigned item must not be changed'); },
  });
  const [result] = await service.list('tenant', 'my-user', 'QC');
  assert.ok('items' in result);
  assert.deepEqual(result.items.map((item) => item.item_id), ['first']);
  await assert.rejects(service.checkQuality('tenant', 'my-user', 'po', 'second'), NotFoundException);
});

test('production and QA receive packet counts on PO items', async () => {
  const item = { item_id: 'first', item_name: 'First', cartons: 5, packet_per_carton: 10 };
  const production = work({ find: () => query([{ ...order, items: [item] }]) }, {
    find: () => query([]),
  });
  const qa = work({
    find: () => query([{ ...order, items: [{ ...item, qa_user_id: 'my-user', total_packets: 52 }] }]),
  });

  for (const [service, role, packets] of [
    [production, 'PRODUCTION_MANAGER', 50],
    [qa, 'QC', 52],
  ] as const) {
    const [result] = await service.list('tenant', 'my-user', role);
    assert.ok('items' in result);
    assert.equal(result.items[0].total_packets, packets);
  }
});

test('each operational department receives the same mixed carton breakdown', async () => {
  const split = [{ cartons: 2, packets_per_carton: 8 }, { cartons: 2, packets_per_carton: 12 }];
  const item = {
    ...order.items[0], cartons: 10, packet_per_carton: 10, carton_splits: split,
    packing_assignment: { user_id: 'my-user' },
  };
  const service = new OrderWorkService(
    { find: () => query([{ ...order, items: [item] }]) } as never,
    { find: () => query([assignment]) } as never,
    null,
    { find: () => query([]) } as never,
    null, null,
  );
  const groups = [...split, { cartons: 6, packets_per_carton: 10 }];
  for (const role of ['PRODUCTION_MANAGER', 'SUPERVISOR', 'QC', 'PACKER'] as const) {
    const [result] = await service.list('tenant', 'my-user', role);
    assert.ok('items' in result);
    assert.deepEqual(result.items[0].carton_groups, groups);
  }

  const [exportOrder] = await service.list('tenant', 'my-user', 'EXPORT');
  assert.ok('carton_breakdown' in exportOrder);
  assert.deepEqual(exportOrder.carton_breakdown, [{ item_name: 'First', carton_groups: groups }]);
});

test('export receives counts and basic order details without line or customer address data', async () => {
  const service = work({ find: () => query([order]) });
  const [result] = await service.list('tenant', 'my-user', 'EXPORT');
  assert.equal(result.po_number, 'PO-124');
  assert.equal('packed_cartons' in result && result.packed_cartons, 4);
  assert.equal('items' in result, false);
  assert.equal('customer_address' in result, false);
});

test('Export PO management preserves the order status workflow', async () => {
  const controller = new PurchaseOrdersController(new PurchaseOrdersService(
    null,
    { findOne: async () => ({ status: PurchaseOrderStatus.CONFIRMED }) } as never,
    null, null, null,
  ));
  const request = { department_codes: ['EXPORT'] };

  await assert.rejects(
    controller.createPO('tenant', { status: PurchaseOrderStatus.SHIPPED } as CreatePurchaseOrderDto,
      'exporter', request),
    /Export must create purchase orders as drafts/,
  );
  await assert.rejects(
    controller.updatePO('tenant', 'po', { status: PurchaseOrderStatus.SHIPPED },
      'exporter', request),
    /Export can only confirm a draft purchase order/,
  );
});

test('workflow selection cannot grant access to another department', () => {
  const controller = new OrderWorkController(null);
  assert.throws(
    () => controller.list('tenant', 'my-user', { department_codes: ['EXPORT'] }, 'ACCOUNTS'),
    ForbiddenException,
  );
});

test('production progress cannot change another supervisor’s assignment', async () => {
  const service = new ProductionService({
    findOne(filter: any) {
      assert.equal(filter.tenant_id, 'tenant');
      assert.equal(filter.assignment_id, 'assignment');
      assert.equal(filter.supervisor_user_id, 'other-user');
      return null;
    },
  } as never, null, null, null);
  await assert.rejects(
    service.updateProgress('tenant', 'assignment', 'other-user', { completed_cartons: 3 }),
    NotFoundException,
  );
});

test('an assigned QA check is rejected below 100% production', async () => {
  const service = work({
    findOne: () => query({ ...order, items: [{ ...order.items[0], completed_cartons: 4 }] }),
    updateOne() { assert.fail('An item below 100% production must not be checked'); },
  });
  await assert.rejects(
    service.checkQuality('tenant', 'my-user', 'po', 'first'),
    BadRequestException,
  );
});

test('an assigned QA check records an optional note and identifies the actor', async () => {
  let update: any;
  const service = work({
    findOne: () => query(order),
    updateOne(filter: any, operations: any) {
      assert.equal(filter.items.$elemMatch.qa_user_id, 'my-user');
      assert.deepEqual(filter.items.$elemMatch.completed_cartons, { $gte: 5 });
      update = operations[0].$set;
      return { matchedCount: 1 };
    },
  });
  assert.deepEqual(await service.checkQuality('tenant', 'my-user', 'po', 'first', ' Seal intact '), {
    success: true,
  });
  const [event] = update.activity.$concatArrays[1].$literal;
  assert.equal(event.user_id, 'my-user');
  assert.equal(event.action, 'Marked item checked');
  assert.equal(event.detail, 'First · Seal intact');
});

test('the QA picker and assignment validation resolve Quality Assurance members in the active tenant', async () => {
  const staff = new AssignmentStaffService({
    find(filter: any) {
      assert.ok(filter.department_name.test('Quality Assurance'));
      assert.ok(filter.department_name.test('QC'));
      assert.equal(filter.department_name.test('Sales'), false);
      assert.deepEqual(filter.$or, [{ tenant_id: 'tenant' }, { tenant_id: null }]);
      return [{ department_id: 'quality-id' }];
    },
  } as never, {
    find(filter: any) {
      assert.equal(filter.tenant_id, 'tenant');
      assert.equal(filter.is_active, true);
      assert.deepEqual(filter.department_ids, { $in: ['quality-id'] });
      return filter.user_id === 'outside-user' ? [] : [{ user_id: 'qa-user' }];
    },
  } as never, {
    find(filter: any) {
      assert.deepEqual(filter.account_status.$nin, ['INACTIVE', 'SUSPENDED']);
      return { select: async () => filter.user_id.$in.length
        ? [{
          user_id: 'qa-user', full_name: 'QA Staff', email_address: 'qa@example.com',
          phone_number: '+91 90000 00001', avatar_url: '/avatars/qa.png',
        }]
        : [] };
    },
  } as never);

  const expected = {
    user_id: 'qa-user', name: 'QA Staff', email_address: 'qa@example.com',
    phone_number: '+91 90000 00001', avatar_url: '/avatars/qa.png',
  };
  assert.deepEqual(await staff.list('tenant', 'QC'), [expected]);
  assert.deepEqual(await staff.requireMember('tenant', 'QC', 'qa-user'), expected);
  await assert.rejects(staff.requireMember('tenant', 'QC', 'outside-user'));
});

test('startup remaps legacy QA memberships without reactivating disabled memberships', async () => {
  const membership = {
    user_id: 'qa-user',
    department_ids: ['legacy-qa'],
    is_active: false,
    async save() {},
  };
  const service = new DepartmentsService({
    find(filter: any) {
      assert.deepEqual(filter.department_id, { $in: ['legacy-qa'] });
      assert.ok(filter.department_name.test('QA'));
      assert.deepEqual(filter.$or, [{ tenant_id: 'tenant' }, { tenant_id: null }]);
      return { select: async () => [{ department_id: 'legacy-qa' }] };
    },
  } as never, {
    find: async () => [{ tenant_id: 'tenant', company_name: 'Tenant' }],
  } as never, {
    find: async () => [membership],
  } as never, null);
  service.seedFixedDepartments = async () => [
    { department_id: 'canonical-qa', department_name: 'QC' },
  ] as never;

  await service.migrateAllTenantsToFixedDepartments();
  assert.deepEqual(membership.department_ids, ['canonical-qa']);
  assert.equal(membership.is_active, false);
});

test('progress history records each quantity change once on the assignment', async () => {
  let saves = 0;
  const history: { at: Date; user_id: string; previous_cartons: number; completed_cartons: number }[] = [];
  const record = {
    ...assignment, completed_cartons: 0, supervisor_name: 'Supervisor', progress_history: history,
    async save() { saves++; },
  };
  const service = new ProductionService(
    { findOne: async () => record } as never,
    { exists: async () => true, findOne: async () => null } as never,
    null,
    null,
  );
  await service.updateProgress('tenant', 'assignment', 'my-user', { completed_cartons: 2 });
  await service.updateProgress('tenant', 'assignment', 'my-user', { completed_cartons: 2 });
  await service.updateProgress('tenant', 'assignment', 'my-user', { completed_cartons: 5 });
  assert.equal(saves, 2);
  assert.deepEqual(
    record.progress_history.map(({ previous_cartons, completed_cartons }) => [previous_cartons, completed_cartons]),
    [[0, 2], [2, 5]],
  );
  assert.ok(record.progress_history.every(({ at, user_id }) => at instanceof Date && user_id === 'my-user'));
});

test('supervisor progress records individual packets and completes a partial carton target', async () => {
  const item = {
    ...order.items[0],
    cartons: 2,
    packet_per_carton: 10,
    stock_allocations: [{ store_room_id: 'room', packets: 1 }],
  };
  const record = {
    ...assignment, assigned_cartons: 2, completed_cartons: 0, assigned_packets: 19,
    completed_packets: undefined, production_done: false, progress_history: [],
    async save() {},
  };
  const po = { ...order, items: [item], activity: [], markModified() {}, async save() {} };
  const service = new ProductionService({
    findOne: async () => record,
    find: async () => [record],
  } as never, { findOne: async () => po } as never, null, null);

  await assert.rejects(service.updateProgress('tenant', 'assignment', 'my-user', {
    remaining_packets: 20,
  }), BadRequestException);
  await service.updateProgress('tenant', 'assignment', 'my-user', { remaining_packets: 18 });
  assert.equal(record.completed_packets, 1);
  assert.equal(record.completed_cartons, 0);
  assert.equal(po.status, 'IN_PRODUCTION');
  await assert.rejects(service.updateProgress('tenant', 'assignment', 'my-user', {
    remaining_packets: 1, mark_done: true,
  }), BadRequestException);

  await service.updateProgress('tenant', 'assignment', 'my-user', {
    remaining_packets: 0, mark_done: true,
  });
  assert.equal(record.completed_packets, 19);
  assert.equal(record.completed_cartons, 2);
  assert.equal(record.production_done, true);
  assert.deepEqual(record.progress_history.map((entry) => entry.completed_packets), [1, 19]);
});

test('surplus becomes available as room stock once, while the PO keeps its assigned quantity', async () => {
  const session = {};
  const scoped = <T>(value: T) => ({
    session(activeSession: unknown) {
      assert.equal(activeSession, session);
      return Promise.resolve(value);
    },
    then(resolve: (result: T) => unknown) {
      return Promise.resolve(value).then(resolve);
    },
  });
  const item = { ...order.items[0], cartons: 2, packet_per_carton: 10, completed_cartons: 0 };
  const record = {
    ...assignment, assigned_cartons: 2, assigned_packets: 20, completed_packets: 0,
    completed_cartons: 0, production_done: false, progress_history: [],
    surplus_packets: 0, surplus_store_room_id: undefined,
    async save(options?: { session: unknown }) {
      if (this.production_done) assert.equal(options?.session, session);
    },
  };
  const po = {
    ...order, items: [item], activity: [], markModified() {},
    async save(options?: { session: unknown }) {
      if (record.production_done) assert.equal(options?.session, session);
    },
  };
  const room = {
    store_room_id: 'cold-room', room_name: 'Cold Room', divisions: [],
    items: [{ item_id: item.item_id, quantity: 3, division: '' }], item_ids: [item.item_id],
    async save(options: { session: unknown }) { assert.equal(options.session, session); },
  };
  const rooms = new StoreRoomsService({
    findOne(filter) {
      assert.equal(filter.tenant_id, 'tenant');
      assert.deepEqual(filter.is_active, { $ne: false });
      return scoped(filter.store_room_id === room.store_room_id ? room : null);
    },
  } as never, null);
  const service = new ProductionService({
    findOne: () => scoped(record),
    find: () => scoped([record]),
  } as never, {
    findOne: () => scoped(po),
    db: { transaction: (callback) => callback(session) },
  } as never, null, rooms);

  const progress = { remaining_packets: 0, surplus_packets: 5, expected_assigned_packets: 20 };
  await service.updateProgress('tenant', 'assignment', 'my-user', progress);
  assert.equal(record.completed_packets, 20);
  assert.equal(record.surplus_packets, 5);
  assert.equal(record.production_done, false);
  assert.equal(room.items[0].quantity, 3);

  const complete = { ...progress, mark_done: true };
  await assert.rejects(service.updateProgress('tenant', 'assignment', 'my-user', complete), BadRequestException);
  await assert.rejects(service.updateProgress('tenant', 'assignment', 'my-user', {
    ...complete, surplus_store_room_id: 'unavailable',
  }), NotFoundException);
  assert.equal(record.production_done, false);
  assert.equal(room.items[0].quantity, 3);

  const deposit = { ...complete, surplus_store_room_id: 'cold-room' };
  await service.updateProgress('tenant', 'assignment', 'my-user', deposit);
  await service.updateProgress('tenant', 'assignment', 'my-user', deposit);
  assert.equal(record.production_done, true);
  assert.equal(record.surplus_store_room_id, room.store_room_id);
  assert.equal(room.items[0].quantity, 8);
  assert.equal(record.completed_packets, 20);
  assert.equal(record.progress_history[0].completed_packets, 20);
  assert.equal(item.completed_cartons, 2);
  assert.equal(availablePackingPackets(item as never, [record as never]), 20);
  assert.equal(po.activity.filter((entry) => entry.action === 'Marked production done').length, 1);
});

test('QA history is written in the same update as the completion timestamp', async () => {
  const service = work({
    findOne: () => query(order),
    async updateOne(_filter: unknown, pipeline: any[]) {
      const update = pipeline[0].$set.items.$map.in.$cond[1].$mergeObjects[1];
      const [entry] = update.qa_completion_history.$concatArrays[1].$literal;
      assert.equal(entry.at, update.qa_checked_at);
      assert.equal(entry.user_id, 'my-user');
      assert.equal(entry.note, 'Passed');
      return { matchedCount: 1 };
    },
  });
  await service.checkQuality('tenant', 'my-user', 'po', 'first', ' Passed ');
});

test('packing and export assignments require matching department staff and current ownership', async () => {
  const staffChecks: unknown[][] = [];
  const writes: { filter: any; update: any }[] = [];
  const service = new OrderWorkService({
    async updateOne(filter, update) {
      writes.push({ filter, update });
      return { matchedCount: filter.items.$elemMatch['packing_assignment.user_id'] === 'stale' ? 0 : 1 };
    },
  } as never, null, null, null, {
    async requireMember(...args) {
      staffChecks.push(args);
      if (args[2] === 'wrong-user') throw new ForbiddenException();
      return { user_id: args[2], name: 'Assigned worker' };
    },
  } as never, null);

  const dueDate = '2026-12-10T00:00:00.000Z';
  await assert.rejects(
    service.setItemAssignment('tenant', 'manager', 'po', 'first', ItemAssignmentStage.Packing, 'packer', null),
    BadRequestException,
  );
  await assert.rejects(
    service.assignQuality('tenant', 'manager', 'po', 'first', 'qa', undefined),
    BadRequestException,
  );
  await service.setItemAssignment('tenant', 'manager', 'po', 'first', ItemAssignmentStage.Packing, 'packer', null, dueDate);
  await service.setItemAssignment('tenant', 'manager', 'po', 'first', ItemAssignmentStage.Export, 'exporter', null, dueDate);
  await service.setItemAssignment('tenant', 'manager', 'po', 'first', ItemAssignmentStage.Export, null, 'exporter');
  await assert.rejects(
    service.setItemAssignment('tenant', 'manager', 'po', 'first', ItemAssignmentStage.Packing, null, 'stale'),
    ConflictException,
  );
  await assert.rejects(
    service.setItemAssignment('tenant', 'manager', 'po', 'first', ItemAssignmentStage.Export, 'wrong-user', null, dueDate),
    ForbiddenException,
  );
  assert.deepEqual(staffChecks, [
    ['tenant', 'Packer', 'packer'],
    ['tenant', 'Export', 'exporter'],
    ['tenant', 'Export', 'wrong-user'],
  ]);
  assert.equal(writes.length, 4);
  assert.equal(writes[0].filter.tenant_id, 'tenant');
  assert.deepEqual(writes[0].filter.items.$elemMatch, { item_id: 'first', 'packing_assignment.user_id': null });
  assert.equal(writes[0].update.$set['items.$.packing_assignment'].user_id, 'packer');
  assert.equal(writes[0].update.$set['items.$.packing_assignment'].target_date.toISOString(), dueDate);
  assert.equal(writes[1].update.$set['items.$.export_assignment'].user_id, 'exporter');
  assert.equal(writes[2].filter.items.$elemMatch['export_assignment.user_id'], 'exporter');
  assert.equal(writes[2].update.$set['items.$.export_assignment'], null);
});

test('packers receive only their assigned orders and lines and exporters see their assignments', async () => {
  const assignedOrder = {
    ...order,
    items: [
      { ...order.items[0], qa_checked_at: new Date('2026-11-28'), packing_assignment: { user_id: 'packer' }, export_assignment: { user_id: 'exporter' } },
      { ...order.items[1], packing_assignment: { user_id: 'different-packer' }, export_assignment: { user_id: 'different-exporter' } },
      { item_id: 'unassigned', item_name: 'Unassigned', cartons: 1 },
    ],
  };
  const otherOrder = { ...order, po_id: 'other-order' };
  const service = work({
    find(filter: any) {
      if (filter.status.$in.includes('SHIPPED')) return query([assignedOrder]);
      assert.equal(filter.tenant_id, 'tenant');
      const userId = filter['items.packing_assignment.user_id'];
      assert.ok(userId);
      return query([assignedOrder, otherOrder].filter((record) =>
        record.items.some((item) => 'packing_assignment' in item && item.packing_assignment?.user_id === userId),
      ));
    },
  });
  const [packing] = await service.list('tenant', 'packer', 'PACKER');
  const [shipping] = await service.list('tenant', 'exporter', 'EXPORT');
  assert.ok('items' in packing);
  assert.ok('assigned_items' in shipping);
  assert.deepEqual(packing.items.map((item) => item.item_id), ['first']);
  assert.deepEqual('checked_at' in packing.items[0] && packing.items[0].checked_at, new Date('2026-11-28'));
  assert.deepEqual(await service.list('tenant', 'unassigned-packer', 'PACKER'), []);
  assert.deepEqual(shipping.assigned_items.map((item) => item.item_id), ['first']);
});

test('the packing picker and assignment validation recognize active Packing department members', async () => {
  const staff = new AssignmentStaffService({
    find(filter: any) {
      assert.equal(filter.is_active, true);
      assert.ok(filter.department_name.test('Packing'));
      assert.ok(filter.department_name.test('Packers'));
      assert.ok(filter.department_name.test('Packer'));
      assert.equal(filter.department_name.test('Export'), false);
      return [{ department_id: 'packing-id' }];
    },
  } as never, {
    find(filter: any) {
      assert.equal(filter.tenant_id, 'tenant');
      assert.equal(filter.is_active, true);
      assert.deepEqual(filter.department_ids, { $in: ['packing-id'] });
      return filter.user_id && filter.user_id !== 'packer-user' ? [] : [{ user_id: 'packer-user' }];
    },
  } as never, {
    find(filter: any) {
      return { select: async () => filter.user_id.$in.map((user_id) => ({ user_id, full_name: 'Packer' })) };
    },
  } as never);

  assert.deepEqual((await staff.list('tenant', 'Packer')).map(({ user_id }) => user_id), ['packer-user']);
  assert.equal((await staff.requireMember('tenant', 'Packer', 'packer-user')).user_id, 'packer-user');
  await assert.rejects(staff.requireMember('tenant', 'Packer', 'outside-user'));
});

test('startup preserves Packing membership when switching to the fixed Packer department', async () => {
  const membership = {
    user_id: 'packer-user',
    department_ids: ['legacy-packing', 'canonical-export'],
    is_active: true,
    async save() {},
  };
  const service = new DepartmentsService({
    find(filter: any) {
      assert.deepEqual(filter.department_id, { $in: ['legacy-packing'] });
      assert.ok(filter.department_name.test('Packing'));
      assert.deepEqual(filter.$or, [{ tenant_id: 'tenant' }, { tenant_id: null }]);
      return { select: async () => [{ department_id: 'legacy-packing' }] };
    },
  } as never, {
    find: async () => [{ tenant_id: 'tenant', company_name: 'Tenant' }],
  } as never, {
    find: async () => [membership],
  } as never, null);
  service.seedFixedDepartments = async () => [
    { department_id: 'canonical-packer', department_name: 'Packer' },
    { department_id: 'canonical-export', department_name: 'Export' },
  ] as never;

  await service.migrateAllTenantsToFixedDepartments();
  assert.deepEqual(membership.department_ids, ['canonical-packer', 'canonical-export']);
  assert.equal(membership.is_active, true);
});

test('a packer can update only their own assigned item', async () => {
  const item = {
    ...order.items[0],
    shipped_cartons: 0,
    item_status: 'PRODUCED',
    production_done: true,
    qa_checked_at: null as Date | null,
    packing_assignment: { user_id: 'packer' },
  };
  let saves = 0;
  const record = { ...order, items: [item], activity: [], async save() { saves++; } };
  const service = new PurchaseOrdersService(null, null, null, null, null);
  service.findOnePurchaseOrder = async () => record as never;

  await assert.rejects(service.updateItemPacking('tenant', 'po', 'first', 5, 'other-packer'), ForbiddenException);
  assert.equal(saves, 0);
  await assert.rejects(service.updateItemPacking('tenant', 'po', 'first', 5, 'packer'), BadRequestException);
  assert.equal(saves, 0);
  item.qa_checked_at = new Date();
  await assert.rejects(
    service.updateItemPacking('tenant', 'po', 'first', 4, 'packer', false, true),
    BadRequestException,
  );
  await service.updateItemPacking('tenant', 'po', 'first', 5, 'packer', false, false);
  assert.equal(item.item_status, 'PACKING');
  await service.updateItemPacking('tenant', 'po', 'first', 5, 'packer', false, true);
  assert.equal(saves, 2);
  assert.equal(item.packed_cartons, 5);
  assert.equal(item.item_status, 'PACKED');
});

test('exporters can ship their own packed item and the final shipment closes the order', async () => {
  const item = {
    ...order.items[0], shipped_cartons: 0, item_status: 'PACKING',
    export_assignment: { user_id: 'exporter' },
  };
  let saves = 0;
  const record = { ...order, items: [item], activity: [], total_shipped_cartons: 0, async save() { saves++; } };
  const service = new PurchaseOrdersService(null, null, null, null, null);
  service.findOnePurchaseOrder = async () => record as never;

  await assert.rejects(service.updateItemShipping('tenant', 'po', 'first', 5, 'SHIPPED', 'another-exporter'), ForbiddenException);
  await assert.rejects(service.updateItemShipping('tenant', 'po', 'first', 5, 'SHIPPED', 'exporter'), BadRequestException);
  assert.equal(saves, 0);
  item.packed_cartons = 5;
  await assert.rejects(service.updateItemShipping('tenant', 'po', 'first', 5, 'SHIPPED', 'exporter'), BadRequestException);
  item.item_status = 'PACKED';
  await service.updateItemShipping('tenant', 'po', 'first', 5, 'SHIPPED', 'exporter');
  await service.updateItemShipping('tenant', 'po', 'first', 5, 'SHIPPED', 'exporter');
  assert.equal(saves, 1);
  assert.equal(item.item_status, 'SHIPPED');
  assert.equal(record.total_shipped_cartons, 5);
  assert.equal(record.status, 'SHIPPED');
});

test('production is marked done only after every assigned carton is confirmed', async () => {
  const first = {
    ...assignment, assigned_cartons: 3, completed_cartons: 3, production_done: false,
    progress_history: [], async save() {},
  };
  const second = {
    ...first, assignment_id: 'second-assignment', assigned_cartons: 2, completed_cartons: 2,
  };
  const item = { ...order.items[0], cartons: 10, item_status: 'IN_PRODUCTION', production_done: false };
  const po = { ...order, items: [item], activity: [], markModified() {}, async save() {} };
  const service = new ProductionService({
    findOne: async (filter) => filter.assignment_id === first.assignment_id ? first : second,
    find: async () => [first, second],
  } as never, { exists: async () => true, findOne: async () => po } as never, null, null);

  await assert.rejects(service.updateProgress('tenant', 'assignment', 'my-user', {
    completed_cartons: 2, mark_done: true,
  }), BadRequestException);
  await service.updateProgress('tenant', 'assignment', 'my-user', { completed_cartons: 3 });
  assert.equal(item.production_done, false);
  await service.updateProgress('tenant', 'assignment', 'my-user', { completed_cartons: 3, mark_done: true });
  assert.equal(first.production_done, true);
  assert.equal(item.production_done, false);
  await assert.rejects(service.updateProgress('tenant', 'assignment', 'my-user', {
    completed_cartons: 2,
  }), BadRequestException);
  await service.updateProgress('tenant', 'second-assignment', 'my-user', { completed_cartons: 2, mark_done: true });
  assert.equal(item.production_done, true);
  assert.equal(item.item_status, 'PRODUCED');
});

test('Sales can confirm drafts and move orders back to draft', async () => {
  let saves = 0;
  const po = {
    ...order,
    status: PurchaseOrderStatus.DRAFT,
    activity: [],
    async save() { saves++; },
  };
  const service = new PurchaseOrdersService(null, null, null, null, null);
  service.findOnePurchaseOrder = async () => po as never;
  await assert.rejects(
    service.createPurchaseOrder('tenant', { status: PurchaseOrderStatus.CONFIRMED } as CreatePurchaseOrderDto, 'sales', true),
    BadRequestException,
  );
  await assert.rejects(
    service.updatePurchaseOrder('tenant', 'po', { status: PurchaseOrderStatus.SHIPPED }, 'sales', true),
    BadRequestException,
  );
  await service.updatePurchaseOrder('tenant', 'po', { status: PurchaseOrderStatus.CONFIRMED }, 'sales', true);
  assert.equal(po.status, PurchaseOrderStatus.CONFIRMED);
  await service.updatePurchaseOrder('tenant', 'po', { status: PurchaseOrderStatus.DRAFT }, 'sales', true);
  assert.equal(po.status, PurchaseOrderStatus.DRAFT);
  assert.equal(po.activity.at(-1).action, 'Moved to draft');
  await service.updatePurchaseOrder('tenant', 'po', { notes: 'Updated Sales notes' }, 'sales', true);
  assert.equal(po.status, PurchaseOrderStatus.DRAFT);
  assert.equal(saves, 3);
  await service.updatePurchaseOrder('tenant', 'po', { status: PurchaseOrderStatus.SHIPPED }, 'admin');
  assert.equal(po.status, PurchaseOrderStatus.SHIPPED);
});

test('Accounts can monitor purchase orders from the draft stage', async () => {
  const draft = { ...order, status: 'DRAFT' };
  const service = new OrderWorkService({
    find(filter) {
      assert.deepEqual(filter, { tenant_id: 'tenant', $or: [
        { status: { $ne: 'DRAFT' } },
        { 'activity.action': { $ne: 'Moved to draft' } },
      ] });
      return query([draft]);
    },
  } as never, { find: () => query([]) } as never, { find: () => query([]) } as never, {
    find: () => query([]),
  } as never, null, {
    async findOnePurchaseOrder(tenantId, poId, confirmedOnly) {
      assert.equal(tenantId, 'tenant');
      assert.equal(poId, 'po');
      assert.notEqual(confirmedOnly, true);
      return { ...draft, activity: [] };
    },
  } as never);
  const [visible] = await service.list('tenant', 'accounts', 'ACCOUNTS');
  assert.equal(visible.status, 'DRAFT');
  assert.equal((await service.accountDetail('tenant', 'po')).order.status, 'DRAFT');
});


test('all non-draft PO statuses can return to draft before deletion', async () => {
  for (const status of Object.values(PurchaseOrderStatus).filter((value) => value !== PurchaseOrderStatus.DRAFT)) {
    const deletions: string[] = [];
    const session = {};
    const deleteRelated = (name: string) => ({
      async deleteMany(filter, options) {
        assert.deepEqual(filter, { tenant_id: 'tenant', po_id: 'po' });
        assert.equal(options.session, session);
        deletions.push(name);
      },
    }) as never;
    const item = {
      ...order.items[0],
      packed_cartons: 1,
      stock_allocations: [{ store_room_id: 'room', packets: 10 }],
    };
    const po = { ...order, status, items: [item], activity: [], get: () => 2, async save() {} };
    const service = new PurchaseOrdersService(null, {
      findOne: async () => po,
      db: { transaction: async (work) => work(session) },
      async deleteOne(filter, options) {
        assert.deepEqual(filter, { tenant_id: 'tenant', po_id: 'po', status: 'DRAFT', __v: 2 });
        assert.equal(options.session, session);
        deletions.push('purchase order');
        return { deletedCount: 1 };
      },
    } as never, null, deleteRelated('assignments'), deleteRelated('QA reports'));

    await assert.rejects(service.removePurchaseOrder('tenant', 'po'), ConflictException);
    assert.deepEqual(deletions, []);
    await service.updatePurchaseOrder('tenant', 'po', { status: PurchaseOrderStatus.DRAFT }, 'exporter', true, 'Export');
    assert.equal(po.status, 'DRAFT');
    assert.equal(po.activity[0].action, 'Moved to draft');
    await service.removePurchaseOrder('tenant', 'po');
    assert.deepEqual(deletions, ['purchase order', 'assignments', 'QA reports']);
  }
});

test('Accounts cannot open a PO that has been moved back to draft', async () => {
  const service = new OrderWorkService(null, null, null, null, null, {
    findOnePurchaseOrder: async () => ({
      ...order, status: 'DRAFT', activity: [{ action: 'Moved to draft' }],
    }),
  } as never);

  await assert.rejects(service.accountDetail('tenant', 'po'), NotFoundException);
});

test('Production Manager PO management includes drafts and uses the draft workflow', async () => {
  const draft = { ...order, status: PurchaseOrderStatus.DRAFT };
  const service = new PurchaseOrdersService(null, null, null, null, null);
  service.findAllPurchaseOrders = async (tenantId, confirmedOnly) => {
    assert.equal(tenantId, 'tenant');
    assert.equal(confirmedOnly, false);
    return [draft] as never;
  };
  const controller = new PurchaseOrdersController(service);
  const request = { department_codes: ['PRODUCTION_MANAGER'], confirmed_orders_only: true };
  assert.deepEqual(await controller.findAllPOs('tenant', request), [draft]);
  await assert.rejects(
    controller.createPO('tenant', { status: PurchaseOrderStatus.CONFIRMED } as CreatePurchaseOrderDto,
      'planner', request),
    /Production Manager must create purchase orders as drafts/,
  );
});

test('packet assignments share an item target and combine partial progress across supervisors', async () => {
  const item = {
    ...order.items[0], cartons: 2, packet_per_carton: 10,
    carton_splits: [{ cartons: 1, packets_per_carton: 8 }],
    stock_allocations: [{ store_room_id: 'room', packets: 1 }],
    completed_cartons: 0, production_done: false,
  };
  const po = { ...order, items: [item], activity: [], markModified() {}, async save() {} };
  const records: any[] = [];
  class AssignmentModel {
    constructor(data: any) { Object.assign(this, { progress_history: [] }, data); }
    async save() { if (!records.includes(this)) records.push(this); }
    static async find() { return records; }
    static async findOne(filter: any) {
      return records.find((entry) => entry.assignment_id === filter.assignment_id);
    }
  }
  const service = new ProductionService(AssignmentModel as never, {
    findOne: async () => po,
  } as never, {
    requireMember: async (_tenant: string, _role: string, user: string) => ({ user_id: user, name: user }),
  } as never, null);
  const input = { po_id: 'po', item_id: 'first', supervisor_user_id: 'my-user', target_date: '2026-12-10' };
  const first = await service.createAssignment('tenant', 'manager', { ...input, assigned_packets: 4 });
  await assert.rejects(
    service.createAssignment('tenant', 'manager', { ...input, assigned_packets: 14 }),
    BadRequestException,
  );
  const second = await service.createAssignment('tenant', 'manager', {
    ...input, supervisor_user_id: 'other-user', assigned_packets: 13,
  });
  await service.updateProgress('tenant', first.assignment_id, 'my-user', { remaining_packets: 0, mark_done: true });
  assert.equal(item.completed_cartons, 0);
  assert.equal(item.production_done, false);
  await service.updateProgress('tenant', second.assignment_id, 'other-user', { remaining_packets: 10 });
  assert.equal(item.completed_cartons, 1);
  await service.updateProgress('tenant', second.assignment_id, 'other-user', { remaining_packets: 0, mark_done: true });
  assert.equal(item.completed_cartons, 2);
  assert.equal(item.production_done, true);
});

test('split packing saves partial cartons before QA within the available packet budget', async () => {
  const item = {
    ...order.items[0], cartons: 2, packet_per_carton: 10,
    carton_splits: [{ cartons: 1, packets_per_carton: 8 }],
    stock_allocations: [{ store_room_id: 'room', packets: 1 }],
    completed_cartons: 0, packed_cartons: 0, shipped_cartons: 0,
    packed_packets_by_carton: undefined as number[] | undefined,
    item_status: 'IN_PRODUCTION',
    packing_assignment: { user_id: 'packer' },
  };
  const record = { ...order, items: [item], activity: [], async save() {} };
  const service = new PurchaseOrdersService(
    null, null, null,
    { find: () => query([{ ...assignment, assigned_cartons: 0, assigned_packets: 5, completed_packets: 3 }]) } as never,
    null,
  );
  service.findOnePurchaseOrder = async () => record as never;

  await assert.rejects(service.updateItemPacking('tenant', 'po', 'first', 0, 'packer', false, false, [2, 3]),
    BadRequestException);
  await service.updateItemPacking('tenant', 'po', 'first', 0, 'packer', false, false, [1, 3]);
  assert.deepEqual(item.packed_packets_by_carton, [1, 3]);
  assert.equal(item.packed_cartons, 0);
  assert.equal(item.item_status, 'IN_PRODUCTION');
});
