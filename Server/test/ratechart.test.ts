import * as assert from 'node:assert/strict';
import { test } from 'node:test';
import { BadRequestException, NotFoundException } from '@nestjs/common';
import { PERMISSIONS_KEY, REQUIRE_ANY_KEY } from '../src/common/decorators/require-permissions.decorator';
import { QcController } from '../src/modules/qc/qc.controller';
import { RateChartService } from '../src/modules/qc/ratechart.service';

test('Rate Chart reads and writes use Export permissions', () => {
  assert.deepEqual(
    Reflect.getMetadata(REQUIRE_ANY_KEY, QcController.prototype.getRateChart),
    ['permission.export.read', 'permission.export.update'],
  );
  assert.deepEqual(
    Reflect.getMetadata(PERMISSIONS_KEY, QcController.prototype.saveRateChartEntry),
    ['permission.export.update'],
  );
});

test('rates use the tenant, item and case-insensitive country as the upsert key', async () => {
  const service = new RateChartService({
    async updateOne(filter, update, options) {
      assert.deepEqual(filter, {
        tenant_id: 'tenant-1', item_id: 'item-1', country_key: 'united kingdom',
      });
      assert.deepEqual(update, { $set: { country: 'United Kingdom', country_code: 'GB', price_inr: 100.25 } });
      assert.deepEqual(options, { upsert: true });
    },
  } as never, {
    async exists(filter) {
      assert.deepEqual(filter, {
        tenant_id: 'tenant-1', item_id: 'item-1',
        ...('is_active' in filter && { is_active: { $ne: false } }),
      });
      return { _id: 'item' };
    },
  } as never, { list: async () => [{ code: 'GB', name: 'United Kingdom' }] } as never);

  const entry = { item_id: 'item-1', country: 'United Kingdom', price_inr: 100.25 };
  assert.deepEqual(await service.save('tenant-1', { ...entry, country: 'GB' }), { ...entry, country_code: 'GB' });
});

test('invalid fractional prices and items unavailable to the tenant are rejected', async () => {
  const service = new RateChartService({
    updateOne() { assert.fail('Rejected rates must never be written'); },
  } as never, { exists: async () => null } as never, {} as never);

  const entry = { item_id: 'item-1', country: 'India', price_inr: 0.001 };
  await assert.rejects(service.save('tenant-2', entry), BadRequestException);
  await assert.rejects(service.save('tenant-2', { ...entry, price_inr: 10 }), NotFoundException);
});

test('the catalog includes unrated active items and limits rates to that catalog', async () => {
  const items = [
    { item_id: 'unrated', item_name: 'Carrots' },
    { item_id: 'rated', item_name: 'Peas' },
  ];
  const entries = [{ item_id: 'rated', country: 'India', price_inr: 125 }];
  const query = (rows: unknown[]) => ({
    select() { return this; },
    sort() { return this; },
    lean: async () => rows,
  });

  const service = new RateChartService({
    find(filter) {
      assert.deepEqual(filter, {
        tenant_id: 'tenant-1', item_id: { $in: ['unrated', 'rated'] },
      });
      return query(entries);
    },
  } as never, {
    find(filter) {
      assert.deepEqual(filter, { tenant_id: 'tenant-1', is_active: { $ne: false } });
      return query(items);
    },
  } as never, {} as never);

  assert.deepEqual(await service.list('tenant-1'), { items, entries });
});
