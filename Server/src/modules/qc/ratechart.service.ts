import { BadRequestException, Injectable, NotFoundException } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model } from 'mongoose';
import { Item } from '../../database/schemas/item.schema';
import { RateChartEntry } from '../../database/schemas/ratechart.schema';
import { SaveRateChartEntryDto } from './dtos/save-ratechart-entry.dto';

@Injectable()
export class RateChartService {
  constructor(
    @InjectModel(RateChartEntry.name) private readonly rates: Model<RateChartEntry>,
    @InjectModel(Item.name) private readonly items: Model<Item>,
  ) {}

  async list(tenantId: string) {
    const [entries, items] = await Promise.all([
      this.rates.find({ tenant_id: tenantId })
        .select('item_id country price_inr -_id')
        .sort({ country_key: 1, item_id: 1 })
        .lean(),
      this.items.find({ tenant_id: tenantId })
        .select('item_id item_name is_active -_id')
        .sort({ item_name: 1, item_id: 1 })
        .lean(),
    ]);
    return { entries, items };
  }

  async save(tenantId: string, entry: SaveRateChartEntryDto) {
    const { item_id, country, price_inr } = entry;
    if (!/^\d+(?:\.\d{1,2})?$/.test(String(price_inr))) {
      throw new BadRequestException('Price in INR must have at most two decimal places.');
    }
    const key = { tenant_id: tenantId, item_id, country_key: country.toLowerCase() };
    const item = await this.items.exists({ tenant_id: tenantId, item_id, is_active: { $ne: false } });
    if (!item) throw new NotFoundException('Active item not found in this organization.');

    await this.rates.updateOne(key, { $set: { country, price_inr } }, { upsert: true });
    return { item_id, country, price_inr };
  }
}
