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
