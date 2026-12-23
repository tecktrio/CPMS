import { BadRequestException, Injectable, NotFoundException } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model } from 'mongoose';
import { Item } from '../../database/schemas/item.schema';
import { RateChartEntry } from '../../database/schemas/ratechart.schema';
import { CountriesService } from '../countries/countries.service';
import { SaveRateChartEntryDto } from './dtos/save-ratechart-entry.dto';

@Injectable()
export class RateChartService {
  constructor(
    @InjectModel(RateChartEntry.name) private readonly rates: Model<RateChartEntry>,
    @InjectModel(Item.name) private readonly items: Model<Item>,
    private readonly countries: CountriesService,
  ) {}

  async list(tenantId: string) {
    const items = await this.items.find({ tenant_id: tenantId, is_active: { $ne: false } })
      .select('item_id item_name country_code -_id')
      .sort({ item_name: 1, item_id: 1 })
      .lean();
    const entries = await this.rates.find({
      tenant_id: tenantId,
      item_id: { $in: items.map((item) => item.item_id) },
    }).select('item_id country country_code price_inr -_id')
      .sort({ country_key: 1, item_id: 1 })
      .lean();
    return { entries, items };
  }

  async save(tenantId: string, entry: SaveRateChartEntryDto) {
    const { item_id, country, price_inr } = entry;
    if (!/^\d+(?:\.\d{1,2})?$/.test(String(price_inr))) {
      throw new BadRequestException('Price in INR must have at most two decimal places.');
    }
    const itemScope = { tenant_id: tenantId, item_id };
    const item = await this.items.exists({ ...itemScope, is_active: { $ne: false } });
    if (!item) throw new NotFoundException('Active item not found in this organization.');

    const countryInput = country.toLowerCase();
    const selected = (await this.countries.list()).find(({ code, name }) =>
      code.toLowerCase() === countryInput || name.toLowerCase() === countryInput,
    );
    const name = selected?.name ?? country;
    const key = { tenant_id: tenantId, item_id, country_key: name.toLowerCase() };
    const values = selected
      ? { country: name, country_code: selected.code, price_inr }
      : { price_inr };

    // Keep existing free-text rates editable during the transition to country codes.
    const result = await this.rates.updateOne(key, { $set: values }, { upsert: !!selected });
    if (!selected && !result.matchedCount) {
      throw new BadRequestException('Select a valid country.');
    }
    if (!await this.items.exists(itemScope)) {
      await this.rates.deleteOne(key);
      throw new NotFoundException('Item was deleted while saving its rate.');
    }
    return { item_id, country: name, price_inr, ...(selected && { country_code: selected.code }) };
  }
}
