import assert from 'node:assert/strict';
import { test } from 'node:test';

import { metalReferencePrices, unitValue } from '../src/assets.js';

test('reference prices follow the ounce price, karat and USD rate', () => {
  // 3110.35 USD per ounce is exactly 100 USD per gram of 24K.
  const p = metalReferencePrices({ goldOunceUsd: 3110.35, silverOunceUsd: 31.1035, usdEgp: 50 });
  assert.equal(p.gold24, 5000);
  assert.equal(p.gold21, 4375);
  assert.equal(p.gold18, 3750);
  assert.equal(p.goldPound, 35000); // 8 g of 21K
  assert.equal(p.silver999, 49.95);
  assert.equal(p.silver925, 46.25);
});

test('no reference prices without a USD rate', () => {
  assert.deepEqual(metalReferencePrices({ goldOunceUsd: 3000, silverOunceUsd: 30, usdEgp: null }), {});
});

test('a unit is worth the dealer sell price, else the reference price', () => {
  assert.equal(unitValue({ buy: 10, sell: 9, ref: 8 }), 9);
  assert.equal(unitValue({ buy: 10, sell: null, ref: 8 }), 8);
  assert.equal(unitValue(null), null);
});
