import assert from 'node:assert/strict';
import { asc } from './asc.mjs';

// Fill absent UPFRONT prices for the first Club submission. Does not change
// the USA anchor, any existing price, or where the subscription is for sale.
const subscription = '6824264029';
const productID = 'com.mixandmatch.preferans.club.monthly';
const path = `/v1/subscriptions/${subscription}`;
const apply = process.argv.includes('--apply');
const count = Number(process.argv.find(arg => arg.startsWith('--limit='))?.split('=')[1] ?? 175);
assert(Number.isInteger(count) && count > 0 && count <= 175, 'Invalid --limit');

async function page(path) {
  const data = [], included = [];
  while (path) {
    const r = await asc(path);
    data.push(...r.data);
    included.push(...(r.included ?? []));
    if (!r.links?.next) break;
    const next = new URL(r.links.next);
    assert.equal(next.origin, 'https://api.appstoreconnect.apple.com');
    path = next.pathname + next.search;
  }
  return { data, included };
}
const territory = item => item.relationships?.territory?.data?.id;
async function verifyAvailability() {
  const r = await asc(`${path}/subscriptionAvailability?include=availableTerritories&limit[availableTerritories]=50`);
  assert.deepEqual(r.data.relationships.availableTerritories.data.map(t => t.id), ['USA'], 'Unexpected Club availability');
}
const { data: item } = await asc(path);
assert.equal(item.attributes.productId, productID);
assert.equal(item.attributes.subscriptionPeriod, 'ONE_MONTH');
assert(['MISSING_METADATA', 'READY_TO_SUBMIT'].includes(item.attributes.state), 'Never reprice an approved or pending product');
await verifyAvailability();
const prices = await page(`${path}/prices?include=territory,subscriptionPricePoint&limit=200`);
const usa = prices.data.find(x => territory(x) === 'USA' && x.attributes.planType === 'UPFRONT' && !x.attributes.startDate);
const anchor = prices.included.find(x => x.type === 'subscriptionPricePoints' && x.id === usa?.relationships.subscriptionPricePoint.data.id);
assert.equal(anchor?.attributes.customerPrice, '4.99', 'Expected the existing US $4.99 price');
const equalized = await page(`/v1/subscriptionPricePoints/${encodeURIComponent(anchor.id)}/equalizations?include=territory&limit=200`);
assert.equal(new Set(equalized.data.map(territory)).size, 174, 'Unexpected Apple equalization coverage');
const existing = new Set(prices.data.filter(x => x.attributes.planType === 'UPFRONT').map(territory));
const missing = equalized.data.filter(x => territory(x) !== 'USA' && !existing.has(territory(x)));
const selected = missing.slice(0, count);
assert(selected.every(x => territory(x) && Number(x.attributes.customerPrice) > 0));
console.log(JSON.stringify({ productID, anchor: '4.99 USD', availability: ['USA'], existing: existing.size, missing: missing.length, applying: apply ? selected.length : 0 }));
if (apply) {
  for (let offset = 0; offset < selected.length; offset += 5) {
    await Promise.all(selected.slice(offset, offset + 5).map(async price => {
      try {
        await asc('/v1/subscriptionPrices', { method: 'POST', body: { data: {
          type: 'subscriptionPrices', attributes: { startDate: null, planType: 'UPFRONT' },
          relationships: {
            subscription: { data: { type: 'subscriptions', id: subscription } },
            subscriptionPricePoint: { data: { type: 'subscriptionPricePoints', id: price.id } },
          },
        } } });
      } catch (error) {
        throw new Error(`Could not fill ${territory(price)}: ${error.message}`);
      }
    }));
    if ((offset + 5) % 25 === 0 || offset + 5 >= selected.length) {
      await verifyAvailability();
      console.log(JSON.stringify({ pricesAdded: Math.min(offset + 5, selected.length) }));
    }
  }
}
