// Everything a user can hold in their portfolio: gold, silver and foreign
// currencies. Each asset has one price per unit in EGP.

/** Grams in one troy ounce. */
export const GRAMS_PER_OUNCE = 31.1035;

/** An Egyptian gold pound is 8 grams of 21K gold. */
export const GOLD_POUND_GRAMS = 8;

const gold = (id, nameAr, nameEn, karat, daleelak) => ({
  id, kind: 'gold', nameAr, nameEn, unit: 'g', karat, daleelak,
});
const silver = (id, nameAr, nameEn, purity, daleelak) => ({
  id, kind: 'silver', nameAr, nameEn, unit: 'g', purity, daleelak,
});
const currency = (code, nameAr, nameEn) => ({
  id: code, kind: 'currency', nameAr, nameEn, unit: code, daleelak: `${code}-EGP`,
});

export const ASSETS = [
  gold('gold24', 'ذهب عيار 24', 'Gold 24K', 24, 'GOLD24K-EGP'),
  gold('gold21', 'ذهب عيار 21', 'Gold 21K', 21, 'GOLD21K-EGP'),
  gold('gold18', 'ذهب عيار 18', 'Gold 18K', 18, 'GOLD18K-EGP'),
  {
    id: 'goldPound', kind: 'gold', nameAr: 'جنيه ذهب', nameEn: 'Gold pound',
    unit: 'piece', karat: 21, daleelak: 'GOLDPOUND-EGP',
  },
  silver('silver999', 'فضة 999', 'Silver 999', 0.999, 'SILVER999-EGP'),
  silver('silver925', 'فضة 925', 'Silver 925', 0.925, 'SILVER925-EGP'),
  currency('USD', 'دولار أمريكي', 'US dollar'),
  currency('EUR', 'يورو', 'Euro'),
  currency('GBP', 'جنيه إسترليني', 'British pound'),
  currency('SAR', 'ريال سعودي', 'Saudi riyal'),
  currency('AED', 'درهم إماراتي', 'UAE dirham'),
  currency('KWD', 'دينار كويتي', 'Kuwaiti dinar'),
  currency('QAR', 'ريال قطري', 'Qatari riyal'),
  currency('OMR', 'ريال عماني', 'Omani rial'),
  currency('BHD', 'دينار بحريني', 'Bahraini dinar'),
  currency('JOD', 'دينار أردني', 'Jordanian dinar'),
  currency('CAD', 'دولار كندي', 'Canadian dollar'),
  currency('AUD', 'دولار أسترالي', 'Australian dollar'),
  currency('CNY', 'يوان صيني', 'Chinese yuan'),
];

export const ASSET_BY_ID = new Map(ASSETS.map((a) => [a.id, a]));
export const ASSET_IDS = ASSETS.map((a) => a.id);

/** Rounds to two decimals so float noise never counts as a price change. */
export const round2 = (v) => Math.round(v * 100) / 100;

/**
 * Reference ("world") prices in EGP per unit for metals, from the ounce prices
 * in USD and the official USD/EGP rate.
 */
export function metalReferencePrices({ goldOunceUsd, silverOunceUsd, usdEgp }) {
  const out = {};
  if (goldOunceUsd && usdEgp) {
    const gram24 = (goldOunceUsd / GRAMS_PER_OUNCE) * usdEgp;
    for (const a of ASSETS) {
      if (a.kind !== 'gold') continue;
      const gram = (gram24 * a.karat) / 24;
      out[a.id] = round2(a.unit === 'piece' ? gram * GOLD_POUND_GRAMS : gram);
    }
  }
  if (silverOunceUsd && usdEgp) {
    const pure = (silverOunceUsd / GRAMS_PER_OUNCE) * usdEgp;
    for (const a of ASSETS) {
      if (a.kind === 'silver') out[a.id] = round2(pure * a.purity);
    }
  }
  return out;
}

/**
 * What one unit is worth if the owner sells it today: the best price a dealer
 * pays, or the reference price when no dealer quote is known.
 */
export function unitValue(quote) {
  if (!quote) return null;
  return quote.sell ?? quote.ref ?? null;
}
