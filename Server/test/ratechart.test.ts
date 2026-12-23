import * as assert from 'node:assert/strict';
import { test } from 'node:test';
import { BadRequestException, ConflictException, NotFoundException } from '@nestjs/common';
import { PERMISSIONS_KEY, REQUIRE_ANY_KEY } from '../src/common/decorators/require-permissions.decorator';
import { QcController } from '../src/modules/qc/qc.controller';
import { RateChartService } from '../src/modules/qc/ratechart.service';

function selection<T>(result: T) {
  return {
    select() { return this; },
    sort() { return this; },
    lean: async () => result,
  };
}

const countryCatalog = {
  list: async () => [
    { code: 'GB', name: 'United Kingdom', currency_code: 'GBP', currency_decimals: 2 },
    { code: 'JP', name: 'Japan', currency_code: 'JPY', currency_decimals: 0 },
  ],
} as never;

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

test('adding a country price uses its currency and scopes the price to the tenant and item', async () => {
  const service = new RateChartService({
    findOne: () => selection(null),
    async create(values) {
      assert.deepEqual(values, {
        tenant_id: 'tenant', item_id: 'peas', country_key: 'united kingdom',
        country: 'United Kingdom', country_code: 'GB', currency_code: 'GBP', price: 100.25,
      });
    },
  } as never, {
    async exists(filter) {
      assert.equal(filter.tenant_id, 'tenant');
      assert.equal(filter.item_id, 'peas');
      return { _id: 'peas' };
    },
  } as never, countryCatalog);

  assert.deepEqual(
    await service.save('tenant', { item_id: 'peas', country: 'GB', price: 100.25, create_only: true }),
    { item_id: 'peas', country: 'United Kingdom', country_code: 'GB', currency_code: 'GBP', price: 100.25 },
  );
});

test('duplicate country prices, invalid minor units, and unavailable items are rejected', async () => {
  const service = new RateChartService({
    findOne: () => selection({ country_key: 'united kingdom' }),
    create() { assert.fail('Rejected rates must never be written'); },
  } as never, { exists: async ({ item_id }) => item_id === 'peas' } as never, countryCatalog);
  const entry = { item_id: 'peas', country: 'GB', price: 10, create_only: true };
  await assert.rejects(service.save('tenant', entry), ConflictException);
  await assert.rejects(service.save('tenant', { ...entry, country: 'JP', price: 0.5 }), BadRequestException);
  await assert.rejects(service.save('tenant', { ...entry, item_id: 'missing' }), NotFoundException);
});

test('editing an existing legacy rate replaces the amount with an explicitly entered local price', async () => {
  const service = new RateChartService({
    findOne: () => selection({ country_key: 'united kingdom' }),
    async updateOne(filter, update) {
      assert.deepEqual(filter, { tenant_id: 'tenant', item_id: 'peas', country_key: 'united kingdom' });
      assert.deepEqual(update, {
        $set: { country: 'United Kingdom', country_code: 'GB', currency_code: 'GBP', price: 25 },
        $unset: { price_inr: '' },
      });
      return { matchedCount: 1 };
    },
  } as never, { exists: async () => ({ _id: 'peas' }) } as never, countryCatalog);
  const saved = await service.save('tenant', { item_id: 'peas', country: 'GB', price: 25 });
  assert.equal(saved.currency_code, 'GBP');
});

test('items without prices are listed and legacy INR values retain their currency', async () => {
  const items = [
    { item_id: 'unrated', item_name: 'Carrots' },
    { item_id: 'rated', item_name: 'Peas' },
  ];
  const service = new RateChartService({
    find(filter) {
      assert.deepEqual(filter, { tenant_id: 'tenant', item_id: { $in: ['unrated', 'rated'] } });
      return selection([{ item_id: 'rated', country: 'United Kingdom', price_inr: 125 }]);
    },
  } as never, {
    find(filter) {
      assert.deepEqual(filter, { tenant_id: 'tenant', is_active: { $ne: false } });
      return selection(items);
    },
  } as never, countryCatalog);
  assert.deepEqual(await service.list('tenant'), {
    items,
    entries: [{ item_id: 'rated', country: 'United Kingdom', price: 125, currency_code: 'INR' }],
  });
});
