import * as assert from 'node:assert/strict';
import { test } from 'node:test';
import { BadRequestException, NotFoundException } from '@nestjs/common';
import { RateChartService } from '../src/modules/qc/ratechart.service';

test('rates use the tenant, item and case-insensitive country as the upsert key', async () => {
  const service = new RateChartService({
    async updateOne(filter, update, options) {
      assert.deepEqual(filter, {
        tenant_id: 'tenant-1', item_id: 'item-1', country_key: 'united kingdom',
      });
      assert.deepEqual(update, { $set: { country: 'United Kingdom', price_inr: 100.25 } });
      assert.deepEqual(options, { upsert: true });
    },
  } as never, {
    async exists(filter) {
      assert.deepEqual(filter, {
        tenant_id: 'tenant-1', item_id: 'item-1', is_active: { $ne: false },
      });
      return { _id: 'item' };
    },
  } as never);

  const entry = { item_id: 'item-1', country: 'United Kingdom', price_inr: 100.25 };
  assert.deepEqual(await service.save('tenant-1', entry), entry);
});

test('invalid fractional prices and items unavailable to the tenant are rejected', async () => {
  const service = new RateChartService({
    updateOne() { assert.fail('Rejected rates must never be written'); },
  } as never, { exists: async () => null } as never);

  const entry = { item_id: 'item-1', country: 'India', price_inr: 0.001 };
  await assert.rejects(service.save('tenant-2', entry), BadRequestException);
  await assert.rejects(service.save('tenant-2', { ...entry, price_inr: 10 }), NotFoundException);
});
