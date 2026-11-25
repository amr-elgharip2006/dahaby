import { ASSET_BY_ID, round2, unitValue } from './assets.js';

export const MAX_HOLDINGS = 200;

export class PortfolioError extends Error {}

const finite = (v) => typeof v === 'number' && Number.isFinite(v);

/**
 * Checks the portfolio the app sent. It is the user's own data and lives only
 * on their phone; the server reads it for one request and never stores it.
 */
export function parsePortfolio(raw) {
  if (raw == null) return [];
  if (!Array.isArray(raw)) throw new PortfolioError('portfolio must be a list');
  if (raw.length > MAX_HOLDINGS) {
    throw new PortfolioError(`portfolio can have at most ${MAX_HOLDINGS} items`);
  }
  return raw.map((h, i) => {
    if (!h || typeof h !== 'object') {
      throw new PortfolioError(`portfolio item ${i} must be an object`);
    }
    const id = String(h.id ?? '').slice(0, 64);
    if (!id) throw new PortfolioError(`portfolio item ${i} has no id`);
    if (!ASSET_BY_ID.has(h.assetId)) {
      throw new PortfolioError(`portfolio item ${i} has an unknown assetId`);
    }
    if (!finite(h.quantity) || h.quantity <= 0) {
      throw new PortfolioError(`portfolio item ${i} needs a positive quantity`);
    }
    if (h.buyPriceEgp != null && (!finite(h.buyPriceEgp) || h.buyPriceEgp < 0)) {
      throw new PortfolioError(`portfolio item ${i} has an invalid buyPriceEgp`);
    }
    return {
      id,
      assetId: h.assetId,
      quantity: h.quantity,
      buyPriceEgp: h.buyPriceEgp ?? null,
      boughtOn: typeof h.boughtOn === 'string' ? h.boughtOn.slice(0, 10) : null,
      note: typeof h.note === 'string' ? h.note.slice(0, 200) : null,
    };
  });
}

/**
 * Values every holding at today's prices. Value uses what a dealer would pay
 * the owner today (the "sell" side), falling back to the reference price.
 */
export function valuePortfolio(holdings, quoteFor) {
  const items = holdings.map((h) => {
    const asset = ASSET_BY_ID.get(h.assetId);
    const unit = unitValue(quoteFor(h.assetId));
    const value = unit == null ? null : round2(unit * h.quantity);
    const cost = h.buyPriceEgp == null ? null : round2(h.buyPriceEgp * h.quantity);
    const profit = value != null && cost != null ? round2(value - cost) : null;
    return {
      id: h.id,
      assetId: h.assetId,
      name: asset.nameAr,
      kind: asset.kind,
      quantity: h.quantity,
      unit: asset.unit,
      unitValueEgp: unit,
      valueEgp: value,
      costEgp: cost,
      profitEgp: profit,
      profitPct: profit != null && cost ? round2((profit / cost) * 100) : null,
      boughtOn: h.boughtOn,
      note: h.note,
    };
  });

  const sum = (list, key) => round2(list.reduce((s, x) => s + (x[key] ?? 0), 0));
  const priced = items.filter((x) => x.valueEgp != null);
  const withCost = priced.filter((x) => x.costEgp != null);
  const byKind = {};
  for (const x of priced) byKind[x.kind] = round2((byKind[x.kind] ?? 0) + x.valueEgp);

  const cost = sum(withCost, 'costEgp');
  const profit = round2(sum(withCost, 'valueEgp') - cost);
  return {
    items,
    totalValueEgp: sum(priced, 'valueEgp'),
    valueByKind: byKind,
    // Profit only counts holdings with a known purchase price.
    totalCostEgp: withCost.length ? cost : null,
    totalProfitEgp: withCost.length ? profit : null,
    totalProfitPct: withCost.length && cost ? round2((profit / cost) * 100) : null,
    unpricedIds: items.filter((x) => x.valueEgp == null).map((x) => x.id),
  };
}
