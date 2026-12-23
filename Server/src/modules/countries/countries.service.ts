import { Injectable, OnModuleInit } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model } from 'mongoose';
import { Country } from '../../database/schemas/country.schema';
import { currencyByCountry } from './country-currencies';
import { COUNTRY_CODES } from './country-codes';

@Injectable()
export class CountriesService implements OnModuleInit {
  constructor(@InjectModel(Country.name) private readonly countries: Model<Country>) {}

  async onModuleInit() {
    await this.countries.init();
    const names = new Intl.DisplayNames(['en'], { type: 'region' });
    await this.countries.bulkWrite(COUNTRY_CODES.map((code) => ({
      updateOne: {
        filter: { code },
        update: { $setOnInsert: { name: names.of(code) ?? code } },
        upsert: true,
      },
    })), { ordered: false });
  }

  async list() {
    const countries = await this.countries.find().select('code name -_id').sort({ name: 1 }).lean();
    return countries.map(({ code, name }) => {
      const currencyCode = currencyByCountry.get(code);
      const currencyDecimals = currencyCode
        ? new Intl.NumberFormat('en', { style: 'currency', currency: currencyCode })
          .resolvedOptions().maximumFractionDigits
        : undefined;
      return { code, name, currency_code: currencyCode, currency_decimals: currencyDecimals };
    });
  }
}
