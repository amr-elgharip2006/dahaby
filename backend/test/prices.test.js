import assert from 'node:assert/strict';
import { test } from 'node:test';

import { HistoryStore } from '../src/history.js';
import { PriceService } from '../src/prices.js';

const feed = {
  generatedAt: '2026-12-18T10:00:00.000Z',
  assets: [
    {
      id: 'GOLD21K-EGP',
      observedAt: '2026-12-18T09:57:00.000Z',
      directions: { buy: { best: { value: 5100 } }, sell: { best: { value: 5000 } } },
      global: { value: 4400 },
      series: [{ date: '2026-12-17', buyLo: 4900, buyHi: 4990, sellLo: 5090, sellHi: 5200, global: 4380 }],
    },
    {
      id: 'KWD-EGP',
      directions: { buy: { best: { value: 175 } }, sell: { best: { value: 172 } } },
      global: { value: 173 },
      series: [],
    },
    {
      // One stale bank makes the "best" quotes cross (pay 53.9 < get 54.12);
      // the benchmark (bank's side: buy = bank pays you) does not.
      id: 'USD-EGP',
      directions: { buy: { best: { value: 53.9 } }, sell: { best: { value: 54.12 } } },
      benchmark: { buy: 54.02, sell: 54.16 },
      global: { value: 54.15 },
      series: [{ date: '2026-12-17', buyLo: 53.8, buyHi: 54.33, sellLo: 53.9, sellHi: 54.43, benchBuy: 54.08, benchSell: 54.22, global: 54.16 }],
    },
  ],
};

const json = (body) => new Response(JSON.stringify(body), { status: 200 });

test('builds one snapshot from all three sources', async () => {
  const history = new HistoryStore({ now: () => new Date('2026-12-18T12:00:00Z') });
  const fetchImpl = async (url) => {
    url = String(url);
    if (url.includes('XAU')) return json({ price: 3110.35, updatedAt: '2026-12-18T10:00:00Z' });
    if (url.includes('XAG')) return json({ price: 31.1035 });
    if (url.includes('er-api')) return json({ rates: { EGP: 50, USD: 1, EUR: 0.5 } });
    return json(feed);
  };
  const prices = new PriceService({ fetchImpl, history });
  const changes = [];
  prices.on('change', (s) => changes.push(s));
  await prices.refreshFx();
  await prices.refreshLocal();
  await prices.refreshGlobal();

  const s = prices.snapshot;
  assert.equal(s.usdEgp, 50);
  assert.deepEqual(s.assets.gold21, { buy: 5100, sell: 5000, ref: 4375, prev: 4990 });
  assert.equal(s.assets.EUR.ref, 100);
  // KWD is missing from er-api here, so Daleelak's official rate fills in.
  assert.deepEqual(s.assets.KWD, { buy: 175, sell: 172, ref: 173, prev: null });
  assert.equal(s.world.goldOunceUsd, 3110.35);
  // Currencies: what you pay is above what you get, from the benchmark.
  assert.equal(s.assets.USD.buy, 54.16);
  assert.equal(s.assets.USD.sell, 54.02);
  assert.deepEqual(history.points('USD', 5)[0], { date: '2026-12-17', buy: 54.22, sell: 54.08, ref: 54.16 });

  // Daleelak's series is kept: buy = dealers' lowest ask, sell = highest bid.
  assert.deepEqual(history.points('gold21', 5)[0], { date: '2026-12-17', buy: 5090, sell: 4990, ref: 4380 });
  assert.equal(history.points('gold21', 5).at(-1).date, '2026-12-18');

  // Re-publishing the same numbers emits nothing new.
  const count = changes.length;
  await prices.refreshGlobal();
  assert.equal(changes.length, count);
});

test('a failing source is logged and does not throw', async () => {
  const logs = [];
  const prices = new PriceService({
    fetchImpl: async () => new Response('down', { status: 500 }),
    log: (m) => logs.push(m),
  });
  await prices.refreshGlobal();
  await prices.refreshLocal();
  await prices.refreshFx();
  assert.equal(prices.snapshot, null);
  assert.equal(logs.length, 3);
});
