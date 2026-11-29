import * as assert from 'node:assert/strict';
import { test } from 'node:test';
import { ConflictException } from '@nestjs/common';
import { ItemsService } from '../src/modules/items/items.service';

function setup(blockedBy?: string) {
  const writes: string[] = [];
  const checks = new Map<string, Record<string, unknown>>();
  const exists = (source: string) => async (filter: Record<string, unknown>) => {
    checks.set(source, filter);
    return source === blockedBy ? { _id: source } : null;
  };
  const item = { item_id: 'item', image_url: 'item.png' };
  const service = new ItemsService(
    {
      findOne: async () => item,
      find: async () => [item],
      exists: exists('other catalog items'),
      deleteOne: async () => {
        writes.push('item');
        return { deletedCount: 1 };
      },
      deleteMany: async () => writes.push('items'),
    } as never,
    {
      findOne: async () => ({ code: 'RAW_MATERIAL' }),
      deleteOne: async () => writes.push('category'),
    } as never,
    {
      findOne: async () => ({ material_id: 'material', name: 'Box' }),
      deleteOne: async () => writes.push('packaging material'),
    } as never,
    { exists: exists('store rooms') } as never,
    { exists: exists('stock batches') } as never,
    { deleteFile: async () => writes.push('image') } as never,
    { exists: exists('purchase orders') } as never,
    { exists: exists('production assignments') } as never,
    { exists: exists('quality reports') } as never,
  );
  return { service, checks, writes };
}

test('catalog deletion rejects each kind of existing reference before changing data', async () => {
  for (const source of [
    'purchase orders',
    'store rooms',
    'stock batches',
    'production assignments',
    'quality reports',
    'other catalog items',
  ]) {
    const { service, writes } = setup(source);
    await assert.rejects(service.remove('tenant', 'item'), (error) => {
      return error instanceof ConflictException && error.message.includes(source);
    });
    assert.deepEqual(writes, []);
  }
});

test('catalog deletion of an unused item checks historical and legacy references in its tenant', async () => {
  const { service, checks, writes } = setup();
  await service.remove('tenant', 'item');

  const ids = { $in: ['item'] };
  assert.deepEqual(Object.fromEntries(checks), {
    'purchase orders': { tenant_id: 'tenant', 'items.item_id': ids },
    'store rooms': {
      tenant_id: 'tenant',
      $or: [{ 'items.item_id': ids }, { item_ids: ids }],
    },
    'stock batches': { tenant_id: 'tenant', item_id: ids },
    'production assignments': { tenant_id: 'tenant', item_id: ids },
    'quality reports': { tenant_id: 'tenant', item_id: ids },
    'other catalog items': {
      tenant_id: 'tenant',
      $or: [{ 'ingredients.item_id': ids }, { ingredients: ids }, { packing_material: ids }],
    },
  });
  assert.deepEqual(writes, ['item', 'image']);
});

test('category and packaging material deletion cannot bypass catalog protection', async () => {
  const { service, writes } = setup('purchase orders');

  await assert.rejects(service.deleteCategory('tenant', 'RAW_MATERIAL'), ConflictException);
  await assert.rejects(service.deletePackagingMaterial('tenant', 'material'), ConflictException);
  assert.deepEqual(writes, []);
});
