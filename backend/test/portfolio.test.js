import assert from 'node:assert/strict';
import { test } from 'node:test';

import { PortfolioError, parsePortfolio, valuePortfolio } from '../src/portfolio.js';
import { fakePrices } from './helpers.js';

test('values gold and currencies, with profit only where cost is known', () => {
  const prices = fakePrices();
  const holdings = parsePortfolio([
    { id: 'a', assetId: 'gold21', quantity: 10, buyPriceEgp: 4500 },
    { id: 'b', assetId: 'USD', quantity: 100 },
    { id: 'c', assetId: 'EUR', quantity: 10, buyPriceEgp: 60 },
    { id: 'd', assetId: 'KWD', quantity: 1 },
  ]);
  const v = valuePortfolio(holdings, prices.quote);
  assert.equal(v.items[0].valueEgp, 50000);
  assert.equal(v.items[0].profitEgp, 5000);
  assert.equal(v.items[0].profitPct, 11.11);
  assert.equal(v.items[1].valueEgp, 4950);
  assert.equal(v.items[1].profitEgp, null);
  assert.equal(v.items[2].valueEgp, 550); // no dealer quote, reference price
  assert.equal(v.totalValueEgp, 55500);
  assert.deepEqual(v.valueByKind, { gold: 50000, currency: 5500 });
  assert.equal(v.totalCostEgp, 45600);
  assert.equal(v.totalProfitEgp, 4950);
  assert.deepEqual(v.unpricedIds, ['d']);
});

test('rejects malformed portfolios', () => {
  assert.deepEqual(parsePortfolio(undefined), []);
  for (const bad of [
    'x',
    [{ id: 'a', assetId: 'bitcoin', quantity: 1 }],
    [{ id: 'a', assetId: 'USD', quantity: 0 }],
    [{ id: 'a', assetId: 'USD', quantity: 1, buyPriceEgp: 'x' }],
    [{ assetId: 'USD', quantity: 1 }],
  ]) {
    assert.throws(() => parsePortfolio(bad), PortfolioError);
  }
});
