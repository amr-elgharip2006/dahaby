import assert from 'node:assert/strict';
import { mkdtemp, rm } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { test } from 'node:test';

import { HistoryStore } from '../src/history.js';

test('keeps the latest point per day and survives a restart', async () => {
  const dir = await mkdtemp(path.join(os.tmpdir(), 'dahaby-'));
  try {
    const file = path.join(dir, 'sub', 'history.json');
    const a = new HistoryStore({ file, now: () => new Date('2026-12-18T08:00:00Z') });
    a.addPoints('USD', [{ date: '2026-12-17', buy: 50, sell: 49, ref: 49.5 }, { date: 'bad' }]);
    a.recordToday({ USD: { buy: 51, sell: 50, ref: null } });
    a.recordToday({ USD: { buy: 52, sell: 51, ref: 51.5 } });
    await a.save();

    const b = new HistoryStore({ file });
    await b.load();
    assert.deepEqual(b.points('USD', 30), [
      { date: '2026-12-17', buy: 50, sell: 49, ref: 49.5 },
      { date: '2026-12-18', buy: 52, sell: 51, ref: 51.5 },
    ]);
    assert.deepEqual(b.points('USD', 1).map((p) => p.date), ['2026-12-18']);
    assert.deepEqual(b.points('EUR', 30), []);
  } finally {
    await rm(dir, { recursive: true, force: true });
  }
});

test('previous close skips today and empty days; spark lists daily values', () => {
  const h = new HistoryStore({ now: () => new Date('2026-12-18T08:00:00Z') });
  h.addPoints('gold21', [
    { date: '2026-12-15', buy: 5100, sell: 5000, ref: 4400 },
    { date: '2026-12-16', buy: null, sell: null, ref: 4420 },
    { date: '2026-12-17', buy: null, sell: null, ref: null },
    { date: '2026-12-18', buy: 5200, sell: 5100, ref: 4450 },
  ]);
  assert.equal(h.previousClose('gold21'), 4420);
  assert.equal(h.previousClose('EUR'), null);
  assert.deepEqual(h.spark(['gold21', 'EUR'], 30), { gold21: [5000, 4420, 5100], EUR: [] });
});
