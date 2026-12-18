import { mkdir, readFile, rename, writeFile } from 'node:fs/promises';
import path from 'node:path';

const MAX_DAYS = 3650;

/**
 * Daily price history per asset, kept on disk so it survives restarts and
 * grows from the day the server starts. Each day holds the last buy/sell/ref
 * seen that day.
 */
export class HistoryStore {
  constructor({ file = null, now = () => new Date(), log = () => {} } = {}) {
    this.file = file;
    this.now = now;
    this.log = log;
    this.days = {}; // assetId -> { 'YYYY-MM-DD': { buy, sell, ref } }
    this.dirty = false;
    this.timer = null;
  }

  async load() {
    if (!this.file) return;
    try {
      const data = JSON.parse(await readFile(this.file, 'utf8'));
      if (data && typeof data === 'object') this.days = data;
    } catch (e) {
      if (e.code !== 'ENOENT') this.log(`history load failed: ${e.message}`);
    }
  }

  /** Writes to disk at most once per [intervalMs] while there are changes. */
  startAutoSave(intervalMs = 60_000) {
    this.timer = setInterval(() => this.save(), intervalMs);
    this.timer.unref?.();
  }

  async stop() {
    clearInterval(this.timer);
    await this.save();
  }

  async save() {
    if (!this.file || !this.dirty) return;
    this.dirty = false;
    try {
      await mkdir(path.dirname(this.file), { recursive: true });
      const tmp = `${this.file}.tmp`;
      await writeFile(tmp, JSON.stringify(this.days));
      await rename(tmp, this.file);
    } catch (e) {
      this.dirty = true;
      this.log(`history save failed: ${e.message}`);
    }
  }

  /** Merges points from an upstream series (Daleelak's 30 days). */
  addPoints(assetId, points) {
    const days = (this.days[assetId] ??= {});
    for (const p of points) {
      if (!/^\d{4}-\d{2}-\d{2}$/.test(p.date ?? '')) continue;
      const prev = days[p.date] ?? {};
      days[p.date] = {
        buy: p.buy ?? prev.buy ?? null,
        sell: p.sell ?? prev.sell ?? null,
        ref: p.ref ?? prev.ref ?? null,
      };
    }
    this.trim(assetId);
    this.dirty = true;
  }

  /** Stores the latest prices as today's point for every asset. */
  recordToday(assets) {
    const today = this.now().toISOString().slice(0, 10);
    for (const [id, q] of Object.entries(assets)) {
      this.addPoints(id, [{ date: today, ...q }]);
    }
  }

  /** The last [days] daily points for an asset, oldest first. */
  points(assetId, days = 30) {
    const all = this.days[assetId] ?? {};
    return Object.keys(all)
      .sort()
      .slice(-days)
      .map((date) => ({ date, ...all[date] }));
  }

  /**
   * The asset's value on the last recorded day before today: what the
   * market closed at yesterday. Null when there is no earlier day.
   */
  previousClose(assetId) {
    const today = this.now().toISOString().slice(0, 10);
    const all = this.days[assetId] ?? {};
    const before = Object.keys(all).filter((d) => d < today).sort();
    for (let i = before.length - 1; i >= 0; i--) {
      const v = dayValue(all[before[i]]);
      if (v != null) return v;
    }
    return null;
  }

  /** The value of every asset for each of the last [days] days, oldest first. */
  spark(assetIds, days = 30) {
    const out = {};
    for (const id of assetIds) {
      out[id] = this.points(id, days)
        .map((p) => dayValue(p))
        .filter((v) => v != null);
    }
    return out;
  }

  trim(assetId) {
    const days = this.days[assetId];
    const keys = Object.keys(days).sort();
    for (const k of keys.slice(0, Math.max(0, keys.length - MAX_DAYS))) {
      delete days[k];
    }
  }
}

/** What one unit was worth that day: the dealer's price, else the reference. */
function dayValue(p) {
  return p?.sell ?? p?.ref ?? null;
}
