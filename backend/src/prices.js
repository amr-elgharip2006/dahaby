import { EventEmitter } from 'node:events';

import { ASSETS, metalReferencePrices, round2 } from './assets.js';

const GOLD_URL = 'https://api.gold-api.com/price/XAU';
const SILVER_URL = 'https://api.gold-api.com/price/XAG';
const DALEELAK_URL =
  'https://getdaleelak.com/api/v1/feed.json?category=currencies,metals';
const FX_URL = 'https://open.er-api.com/v6/latest/USD';

const HEADERS = { 'user-agent': 'dahaby-backend/0.2' };

const num = (v) => (typeof v === 'number' && Number.isFinite(v) ? v : null);

export class PriceService extends EventEmitter {
  constructor({
    fetchImpl = fetch,
    history = null,
    globalIntervalMs = 15_000,
    localIntervalMs = 5 * 60_000,
    fxIntervalMs = 6 * 60 * 60_000,
    log = () => {},
  } = {}) {
    super();
    this.fetch = fetchImpl;
    this.history = history;
    this.globalIntervalMs = globalIntervalMs;
    this.localIntervalMs = localIntervalMs;
    this.fxIntervalMs = fxIntervalMs;
    this.log = log;

    this.goldOunceUsd = null;
    this.silverOunceUsd = null;
    this.globalAsOf = null;
    this.official = {};
    this.local = {};
    this.localAsOf = null;
    this.daleelakEtag = null;
    this.timers = [];
    this.fingerprint = null;
    this.snapshot = null;
  }

  async start() {
    await Promise.all([this.refreshFx(), this.refreshLocal()]);
    await this.refreshGlobal();
    this.timers.push(
      setInterval(() => this.refreshGlobal(), this.globalIntervalMs),
      setInterval(() => this.refreshLocal(), this.localIntervalMs),
      setInterval(() => this.refreshFx(), this.fxIntervalMs),
    );
  }

  stop() {
    for (const t of this.timers) clearInterval(t);
    this.timers = [];
  }

  async refreshGlobal() {
    try {
      const [gold, silver] = await Promise.all([
        this.getJson(GOLD_URL),
        this.getJson(SILVER_URL),
      ]);
      this.goldOunceUsd = num(gold.price);
      this.silverOunceUsd = num(silver.price);
      this.globalAsOf = gold.updatedAt ?? new Date().toISOString();
      this.publish();
    } catch (e) {
      this.log(`global refresh failed: ${e.message}`);
    }
  }

  async refreshFx() {
    try {
      const body = await this.getJson(FX_URL);
      const rates = body.rates ?? {};
      const egp = num(rates.EGP);
      if (!egp) throw new Error('no EGP rate');
      const official = {};
      for (const a of ASSETS) {
        if (a.kind !== 'currency') continue;
        const r = num(rates[a.id]);
        if (r) official[a.id] = round2(egp / r);
      }
      this.official = { ...this.official, ...official };
      this.publish();
    } catch (e) {
      this.log(`fx refresh failed: ${e.message}`);
    }
  }

  async refreshLocal() {
    try {
      const res = await this.fetch(DALEELAK_URL, {
        headers: {
          ...HEADERS,
          ...(this.daleelakEtag ? { 'if-none-match': this.daleelakEtag } : {}),
        },
        signal: AbortSignal.timeout(20_000),
      });
      if (res.status === 304) return;
      if (!res.ok) throw new Error(`Daleelak HTTP ${res.status}`);
      this.daleelakEtag = res.headers.get('etag');
      this.applyDaleelak(await res.json());
      this.publish();
    } catch (e) {
      this.log(`local refresh failed: ${e.message}`);
    }
  }

  applyDaleelak(feed) {
    const byId = new Map((feed.assets ?? []).map((a) => [a.id, a]));
    const best = (entry, side) => num(entry?.directions?.[side]?.best?.value);

    const local = {};
    for (const asset of ASSETS) {
      const entry = byId.get(asset.daleelak);
      if (!entry) continue;
      const bench = asset.kind === 'currency' ? entry.benchmark : null;
      const benchPay = num(bench?.sell);
      const benchGet = num(bench?.buy);
      const useBench = benchPay !== null && benchGet !== null && benchPay >= benchGet;
      const buy = useBench ? benchPay : best(entry, 'buy');
      const sell = useBench ? benchGet : best(entry, 'sell');
      if (buy !== null || sell !== null) local[asset.id] = { buy, sell };

      const official = num(entry.global?.value);
      if (asset.kind === 'currency' && official && !this.official[asset.id]) {
        this.official[asset.id] = official;
      }

      if (this.history && Array.isArray(entry.series)) {
        this.history.addPoints(
          asset.id,
          entry.series.map((p) => {
            const pay = num(p.benchSell);
            const get = num(p.benchBuy);
            const bench = asset.kind === 'currency' && pay !== null && get !== null && pay >= get;
            return {
              date: p.date,
              buy: bench ? pay : num(p.sellLo),
              sell: bench ? get : num(p.buyHi),
              ref: num(p.global),
            };
          }),
        );
      }
    }
    if (Object.keys(local).length > 0) {
      this.local = local;
      this.localAsOf =
        byId.get('GOLD21K-EGP')?.observedAt ?? feed.generatedAt ?? null;
    }
  }

  publish() {
    const usdEgp = this.official.USD ?? null;
    const metals = metalReferencePrices({
      goldOunceUsd: this.goldOunceUsd,
      silverOunceUsd: this.silverOunceUsd,
      usdEgp,
    });

    const assets = {};
    for (const a of ASSETS) {
      const ref = a.kind === 'currency' ? this.official[a.id] : metals[a.id];
      const quote = this.local[a.id] ?? {};
      const entry = { buy: quote.buy ?? null, sell: quote.sell ?? null, ref: ref ?? null };
      if (entry.buy !== null || entry.sell !== null || entry.ref !== null) {
        entry.prev = this.history?.previousClose(a.id) ?? null;
        assets[a.id] = entry;
      }
    }
    if (Object.keys(assets).length === 0) return;

    const world =
      this.goldOunceUsd && this.silverOunceUsd
        ? { goldOunceUsd: this.goldOunceUsd, silverOunceUsd: this.silverOunceUsd }
        : null;

    const fingerprint = JSON.stringify({ usdEgp, world, assets });
    if (fingerprint === this.fingerprint) return;
    this.fingerprint = fingerprint;

    this.snapshot = {
      updatedAt: new Date().toISOString(),
      usdEgp,
      world: world && { ...world, asOf: this.globalAsOf },
      localAsOf: this.localAsOf,
      assets,
    };
    this.history?.recordToday(
      Object.fromEntries(
        Object.entries(assets).map(([id, { buy, sell, ref }]) => [id, { buy, sell, ref }]),
      ),
    );
    this.emit('change', this.snapshot);
  }

  quote(assetId) {
    return this.snapshot?.assets?.[assetId] ?? null;
  }

  async getJson(url) {
    const res = await this.fetch(url, {
      headers: HEADERS,
      signal: AbortSignal.timeout(15_000),
    });
    if (!res.ok) throw new Error(`HTTP ${res.status} from ${url}`);
    return res.json();
  }
}
