import * as assert from 'node:assert/strict';
import { test } from 'node:test';
import { BadRequestException, ConflictException } from '@nestjs/common';
import {
  productionCartonsForItem,
  orderedCartonGroups,
  PurchaseOrderStatus,
} from '../src/database/schemas/purchase-order.schema';
import { assignMixedCartons, productionPacketTarget } from '../src/modules/production/production-completion';
import { ProductionService } from '../src/modules/production/production.service';
import { PurchaseOrdersService } from '../src/modules/purchase-orders/purchase-orders.service';

const ordered = {
  item_id: 'item',
  item_name: 'Packets',
  cartons: 10,
  packet_per_carton: 10,
  stock_allocations: [
    { store_room_id: 'dry', packets: 12 },
    { store_room_id: 'cold', packets: 8 },
  ],
};

function setupStockOrder() {
  const session = {};
  const rooms = new Map([
    ['dry', { room_name: 'Dry Store', is_active: true, item_ids: ['item'], items: [
      { item_id: 'item', quantity: 5 },
      { item_id: 'item', quantity: 10 },
    ] }],
    ['cold', { room_name: 'Cold Store', is_active: true, item_ids: ['item'], items: [
      { item_id: 'item', quantity: 20 },
    ] }],
  ]);
  const po = {
    po_id: 'po',
    status: PurchaseOrderStatus.DRAFT,
    items: [],
    activity: [],
    async save(options) {
      assert.equal(options.session, session);
    },
  };
  const service = new PurchaseOrdersService(null, {
    findOne: async () => po,
    db: {
      async transaction(work) {
        const saved = structuredClone([...rooms]);
        try {
          await work(session);
        } catch (error) {
          rooms.clear();
          saved.forEach(([id, room]) => rooms.set(id, room));
          throw error;
        }
      },
    },
  } as never, {
    findOne({ tenant_id, store_room_id }) {
      assert.equal(tenant_id, 'tenant');
      return {
        async session(activeSession) {
          assert.equal(activeSession, session);
          return {
            ...rooms.get(store_room_id),
            async save(options) { assert.equal(options.session, session); },
          };
        },
      };
    },
  } as never, null, null);
  return { service, rooms, po };
}

test('a saved PO reserves packets in each room while retaining its full order quantity', async () => {
  const { service, rooms } = setupStockOrder();
  const order = await service.updatePurchaseOrder('tenant', 'po', { items: [ordered] }, 'user');

  assert.equal(order.items[0].cartons, 10);
  assert.equal(order.items[0].total_packets, 100);
  assert.equal(productionCartonsForItem(order.items[0]), 8);
  assert.deepEqual(rooms.get('dry').items.map((item) => item.quantity), [0, 3]);
  assert.equal(rooms.get('cold').items[0].quantity, 12);

  await service.updatePurchaseOrder('tenant', 'po', {
    items: [{ ...ordered, stock_allocations: [] }],
  }, 'user');
  assert.equal(rooms.get('dry').items.reduce((sum, item) => sum + item.quantity, 0), 15);
  assert.equal(rooms.get('cold').items[0].quantity, 20);
});

test('stale stock in one room rolls back the other room allocation', async () => {
  const { service, rooms } = setupStockOrder();
  rooms.get('cold').items[0].quantity = 7;
  await assert.rejects(
    service.updatePurchaseOrder('tenant', 'po', { items: [ordered] }, 'user'),
    ConflictException,
  );
  assert.deepEqual(rooms.get('dry').items.map((item) => item.quantity), [5, 10]);
});

test('supervisor allocation cannot exceed the number of cartons that still need production', async () => {
  const service = new ProductionService(
    { find: async () => [] } as never,
    { findOne: async () => ({ po_id: 'po', items: [ordered] }) } as never,
    { requireMember: async () => ({ user_id: 'supervisor', name: 'Supervisor' }) } as never,
    null,
  );
  await assert.rejects(service.createAssignment('tenant', 'planner', {
    po_id: 'po',
    item_id: 'item',
    supervisor_user_id: 'supervisor',
    target_date: '2027-01-04',
    assigned_cartons: 9,
  }), (error) => error instanceof BadRequestException && /remaining balance \(8 ctns\)/.test(error.message));
});


test('mixed cartons preserve their layout and calculate exact PO and supervisor packet totals', async () => {
  const { service } = setupStockOrder();
  const split = {
    ...ordered, cartons: 20,
    carton_splits: [{ cartons: 2, packets_per_carton: 8 }, { cartons: 2, packets_per_carton: 13 }],
    stock_allocations: [{ store_room_id: 'dry', packets: 12 }],
  };
  const po = await service.updatePurchaseOrder('tenant', 'po', { items: [split] }, 'user');
  const line = po.items[0];
  assert.equal(line.total_packets, 202);
  assert.deepEqual(orderedCartonGroups(line), [
    ...split.carton_splits, { cartons: 16, packets_per_carton: 10 },
  ]);
  assert.equal(productionCartonsForItem(line), 19);
  assert.equal(productionPacketTarget(line), 190);
  const first = assignMixedCartons(line, [], 2);
  assert.deepEqual(first, [
    { cartons: 1, packets_per_carton: 4 }, { cartons: 1, packets_per_carton: 13 },
  ]);
  assert.deepEqual(assignMixedCartons(line, [{ assigned_carton_groups: first } as never], 2), [
    { cartons: 1, packets_per_carton: 13 }, { cartons: 1, packets_per_carton: 10 },
  ]);
});

test('split groups cannot exceed the quantity of cartons ordered', async () => {
  const { service } = setupStockOrder();
  await assert.rejects(service.updatePurchaseOrder('tenant', 'po', {
    items: [{ ...ordered, carton_splits: [{ cartons: 11, packets_per_carton: 8 }] }],
  }, 'user'), BadRequestException);
});

test('editing split quantities keeps supervisors, progress, and department assignments', async () => {
  const original = {
    ...ordered, cartons: 2, stock_allocations: [],
    carton_splits: [{ cartons: 2, packets_per_carton: 10 }],
    qa_user_id: 'qa', packing_assignment: { user_id: 'packer' },
  };
  const po = {
    tenant_id: 'tenant', po_id: 'po',
    status: PurchaseOrderStatus.IN_PRODUCTION, items: [original], activity: [],
    markModified() {}, async save() {},
  };
  const session = {};
  const assigned = {
    assignment_id: 'assignment', supervisor_user_id: 'supervisor',
    assigned_cartons: 0, assigned_packets: 20, completed_packets: 7,
    completed_cartons: 0, status: 'IN_PROGRESS',
    async save(options) { assert.equal(options.session, session); },
  };
  const service = new PurchaseOrdersService(null, {
    findOne: async () => po,
    db: { transaction: (callback) => callback(session) },
  } as never, null, {
    find(filter) {
      assert.equal(filter.item_id, original.item_id);
      return { sort: () => ({ session: async () => [assigned] }) };
    },
  } as never, null);
  const revised = {
    ...original, cartons: 3, packet_per_carton: 12,
    carton_splits: [{ cartons: 3, packets_per_carton: 12 }],
  };
  const result = await service.updatePurchaseOrder('tenant', 'po', { items: [revised] }, 'user');
  assert.equal(result.items[0].total_packets, 36);
  assert.equal(result.items[0].qa_user_id, 'qa');
  assert.equal(result.items[0].packing_assignment.user_id, 'packer');
  assert.equal(assigned.supervisor_user_id, 'supervisor');
  assert.equal(assigned.assigned_packets, 36);
  assert.equal(assigned.completed_packets, 7);
  await assert.rejects(service.updatePurchaseOrder('tenant', 'po', {
    items: [{
      ...original, cartons: 1, packet_per_carton: 6,
      carton_splits: [{ cartons: 1, packets_per_carton: 6 }],
    }],
  }, 'user'), /Keep at least 7 production packets/);
  assert.equal(assigned.assigned_packets, 36);
});
