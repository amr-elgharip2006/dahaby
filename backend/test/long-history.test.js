import assert from 'node:assert/strict';
import { test } from 'node:test';

import { LongHistory, pricesFromUsdRates, sampleDates } from '../src/long-history.js';

test('turns USD rates into EGP prices for currencies and metals', () => {
  const p = pricesFromUsdRates({ egp: 50, eur: 0.9, sar: 3.75, xau: 1 / 3110.35, xag: 1 / 31.1035 });
  assert.equal(p.USD, 50);
  assert.equal(p.EUR, 55.56);
  assert.equal(p.SAR, 13.33);
  assert.equal(p.gold24, 5000);
  assert.equal(p.gold21, 4375);
  assert.equal(p.goldPound, 35000);
  assert.equal(p.silver999, 49.95);
  assert.deepEqual(pricesFromUsdRates({}), {});
});

test('samples weekly and always ends on the last day', () => {
  assert.deepEqual(sampleDates('2024-03-02', '2024-03-20'), ['2024-03-02', '2024-03-09', '2024-03-16', '2024-03-20']);
});

test('fetches missing weeks once and serves a series', async () => {
  const asked = [];
  const fetch = async (url) => {
    const date = url.match(/@([\d-]+)\//)[1];
    asked.push(date);
    const egp = date < '2024-03-10' ? 30 : 49;
    return { ok: true, json: async () => ({ date, usd: { egp, eur: 0.9 } }) };
  };
  const long = new LongHistory({ fetch, now: () => new Date('2024-03-17T12:00:00Z') });
  await long.refresh();
  assert.deepEqual(asked, ['2024-03-02', '2024-03-09', '2024-03-16']);
  assert.deepEqual(long.series('USD').map((p) => p.value), [30, 30, 49]);

  asked.length = 0;
  await long.refresh();
  assert.deepEqual(asked, ['2024-03-16']); // only the latest again
});
