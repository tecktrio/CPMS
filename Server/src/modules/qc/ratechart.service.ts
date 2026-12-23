import { BadRequestException, ConflictException, Injectable, NotFoundException } from '@nestjs/common';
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
      .select('item_id item_name -_id')
      .sort({ item_name: 1, item_id: 1 })
      .lean();
    const entries = await this.rates.find({
      tenant_id: tenantId,
      item_id: { $in: items.map((item) => item.item_id) },
    }).select('item_id country country_code price currency_code price_inr -_id')
      .sort({ country_key: 1, item_id: 1 })
      .lean();
    return {
      items,
      entries: entries.map(({ price_inr, price, currency_code, ...entry }) => ({
        ...entry,
        price: price ?? price_inr,
        currency_code: currency_code ?? 'INR',
      })),
    };
  }

  async save(tenantId: string, entry: SaveRateChartEntryDto) {
    const { item_id, country, price, create_only } = entry;
    const itemScope = { tenant_id: tenantId, item_id };
    const item = await this.items.exists({ ...itemScope, is_active: { $ne: false } });
    if (!item) throw new NotFoundException('Active item not found in this organization.');

    const countryInput = country.toLowerCase();
    const selected = (await this.countries.list()).find(({ code, name }) =>
      code.toLowerCase() === countryInput || name.toLowerCase() === countryInput,
    );
    if (!selected?.currency_code || selected.currency_decimals === undefined) {
      throw new BadRequestException('Select a country with a supported currency.');
    }

    const [integer, fraction = ''] = String(price).split('.');
    if (!/^\d+$/.test(integer) || !/^\d*$/.test(fraction) ||
        fraction.length > selected.currency_decimals) {
      throw new BadRequestException(
        `Enter a valid ${selected.currency_code} price with up to ${selected.currency_decimals} decimal places.`,
      );
    }

    const countryKey = selected.name.toLowerCase();
    const existing = await this.rates.findOne({
      ...itemScope,
      $or: [
        { country_code: selected.code },
        { country_key: { $in: [countryKey, selected.code.toLowerCase()] } },
      ],
    }).select('country_key').lean();

    if (create_only && existing) throw new ConflictException('A price already exists for this country.');
    const filter = { ...itemScope, country_key: existing?.country_key ?? countryKey };
    const values = {
      country: selected.name,
      country_code: selected.code,
      currency_code: selected.currency_code,
      price,
    };
    if (create_only) {
      try {
        await this.rates.create({ ...filter, ...values });
      } catch (error) {
        if (error?.code === 11000) throw new ConflictException('A price already exists for this country.');
        throw error;
      }
    } else {
      const result = await this.rates.updateOne(filter, { $set: values, $unset: { price_inr: '' } });
      if (!result.matchedCount) throw new NotFoundException('Rate not found. Add a country price first.');
    }

    if (!await this.items.exists(itemScope)) {
      await this.rates.deleteOne(filter);
      throw new NotFoundException('Item was deleted while saving its rate.');
    }
    return { item_id, ...values };
  }
}
