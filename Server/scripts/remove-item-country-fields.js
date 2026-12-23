const mongoose = require('mongoose');

async function main() {
  const uri = process.env.MONGODB_URI;
  if (!uri) throw new Error('MONGODB_URI is required.');

  await mongoose.connect(uri);
  try {
    const items = mongoose.connection.db.collection('items');
    const filter = {
      $or: [
        { country_code: { $exists: true } },
        { country_codes: { $exists: true } },
      ],
    };

    if (!process.argv.includes('--apply')) {
      console.log(`Items with legacy country fields: ${await items.countDocuments(filter)}`);
      return;
    }

    const result = await items.updateMany(filter, {
      $unset: { country_code: '', country_codes: '' },
    });
    console.log(`Removed legacy country fields from ${result.modifiedCount} items.`);
  } finally {
    await mongoose.disconnect();
  }
}

main().catch((error) => {
  console.error(error.message);
  process.exitCode = 1;
});
