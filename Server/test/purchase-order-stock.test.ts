import * as assert from 'node:assert/strict';
import { test } from 'node:test';
import { BadRequestException, ConflictException } from '@nestjs/common';
import {
  productionCartonsForItem,
  PurchaseOrderStatus,
} from '../src/database/schemas/purchase-order.schema';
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
  );
  await assert.rejects(service.createAssignment('tenant', 'planner', {
    po_id: 'po',
    item_id: 'item',
    supervisor_user_id: 'supervisor',
    target_date: '2027-01-04',
    assigned_cartons: 9,
  }), (error) => error instanceof BadRequestException && /remaining balance \(8 ctns\)/.test(error.message));
});
