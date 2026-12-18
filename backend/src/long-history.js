import { readFile, writeFile, mkdir } from 'node:fs/promises';
import path from 'node:path';

import { ASSETS, metalReferencePrices, round2 } from './assets.js';

/** The first day the daily archive has. */
export const LONG_START = '2024-03-02';

const archiveUrl = (date) =>
  `https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@${date}/v1/currencies/usd.min.json`;

/**
 * Turns one day of the archive (rates against 1 USD) into official / world
 * EGP prices for every asset. Null for assets the day lacks.
 */
export function pricesFromUsdRates(rates) {
  const egp = rates?.egp;
  if (!egp) return {};
  const out = {};
  for (const a of ASSETS) {
    if (a.kind !== 'currency') continue;
    const r = rates[a.id.toLowerCase()];
    if (r) out[a.id] = round2(egp / r);
  }
  out.USD = round2(egp);
  const metals = metalReferencePrices({
    goldOunceUsd: rates.xau ? 1 / rates.xau : null,
    silverOunceUsd: rates.xag ? 1 / rates.xag : null,
    usdEgp: egp,
  });
  return { ...out, ...metals };
}

/** Every [stepDays]-th day from [from] to [to], plus [to] itself. */
export function sampleDates(from, to, stepDays = 7) {
  const out = [];
  const end = new Date(`${to}T00:00:00Z`);
  for (let d = new Date(`${from}T00:00:00Z`); d < end; d.setUTCDate(d.getUTCDate() + stepDays)) {
    out.push(d.toISOString().slice(0, 10));
  }
  out.push(to);
  return out;
}

/**
 * Weekly official and world prices since March 2024, from a public daily
 * archive. Past days never change, so they are kept on disk and fetched
 * once; only the latest day is fetched again.
 */
export class LongHistory {
  constructor({ file = null, fetch = globalThis.fetch, now = () => new Date(), log = () => {} } = {}) {
    this.file = file;
    this.fetch = fetch;
    this.now = now;
    this.log = log;
    /** date -> prices */
    this.days = new Map();
    this.loaded = false;
    this.pending = null;
  }

  async load() {
    if (this.loaded || !this.file) {
      this.loaded = true;
      return;
    }
    try {
      const saved = JSON.parse(await readFile(this.file, 'utf8'));
      for (const [date, prices] of Object.entries(saved)) this.days.set(date, prices);
    } catch {
      // First run.
    }
    this.loaded = true;
  }

  async save() {
    if (!this.file) return;
    await mkdir(path.dirname(this.file), { recursive: true });
    await writeFile(this.file, JSON.stringify(Object.fromEntries(this.days)));
  }

  /** Fetches the days still missing. Runs once at a time. */
  refresh() {
    this.pending ??= this.#refresh().finally(() => {
      this.pending = null;
    });
    return this.pending;
  }

  async #refresh() {
    await this.load();
    // The archive publishes a day after it ends.
    const yesterday = new Date(this.now().getTime() - 24 * 60 * 60_000).toISOString().slice(0, 10);
    const wanted = sampleDates(LONG_START, yesterday).filter(
      (d) => d === yesterday || !this.days.has(d),
    );
    let added = 0;
    for (let i = 0; i < wanted.length; i += 6) {
      const batch = wanted.slice(i, i + 6);
      const results = await Promise.all(batch.map((d) => this.#fetchDay(d)));
      batch.forEach((d, j) => {
        if (results[j]) {
          this.days.set(d, results[j]);
          added++;
        }
      });
    }
    if (added) await this.save();
    return added;
  }

  async #fetchDay(date) {
    try {
      const res = await this.fetch(archiveUrl(date), { signal: AbortSignal.timeout(15_000) });
      if (!res.ok) return null;
      const body = await res.json();
      const prices = pricesFromUsdRates(body?.usd);
      return Object.keys(prices).length ? prices : null;
    } catch (e) {
      this.log(`long history ${date}: ${e.message}`);
      return null;
    }
  }

  /** The series of one asset, oldest first. */
  series(assetId) {
    return [...this.days.entries()]
      .sort(([a], [b]) => a.localeCompare(b))
      .map(([date, prices]) => ({ date, value: prices[assetId] ?? null }))
      .filter((p) => p.value != null);
  }
}
