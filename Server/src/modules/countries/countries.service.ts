import { BadRequestException, Injectable, OnModuleInit } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model } from 'mongoose';
import { Country } from '../../database/schemas/country.schema';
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

  list() {
    return this.countries.find().select('code name -_id').sort({ name: 1 }).lean();
  }

  findByCode(code: string) {
    return this.countries.findOne({ code }).lean();
  }

  async validateCode(code?: string | null) {
    if (!code) return null;
    const country = await this.findByCode(code);
    if (!country) throw new BadRequestException('Select a valid country.');
    return country.code;
  }
}
