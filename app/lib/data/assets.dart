/// Everything a user can hold: gold, silver and foreign currencies.
/// Mirrors backend/src/assets.js; the ids must match.
library;

enum AssetKind { gold, silver, currency }

class Asset {
  const Asset(this.id, this.kind, this.nameAr, this.unitAr);

  final String id;
  final AssetKind kind;
  final String nameAr;

  /// What one unit is called: جرام, جنيه, or the currency code.
  final String unitAr;

  bool get isCurrency => kind == AssetKind.currency;
}

const List<Asset> assets = [
  Asset('gold24', AssetKind.gold, 'ذهب عيار 24', 'جرام'),
  Asset('gold21', AssetKind.gold, 'ذهب عيار 21', 'جرام'),
  Asset('gold18', AssetKind.gold, 'ذهب عيار 18', 'جرام'),
  Asset('goldPound', AssetKind.gold, 'جنيه ذهب', 'جنيه'),
  Asset('silver999', AssetKind.silver, 'فضة 999', 'جرام'),
  Asset('silver925', AssetKind.silver, 'فضة 925', 'جرام'),
  Asset('USD', AssetKind.currency, 'دولار أمريكي', 'USD'),
  Asset('EUR', AssetKind.currency, 'يورو', 'EUR'),
  Asset('GBP', AssetKind.currency, 'جنيه إسترليني', 'GBP'),
  Asset('SAR', AssetKind.currency, 'ريال سعودي', 'SAR'),
  Asset('AED', AssetKind.currency, 'درهم إماراتي', 'AED'),
  Asset('KWD', AssetKind.currency, 'دينار كويتي', 'KWD'),
  Asset('QAR', AssetKind.currency, 'ريال قطري', 'QAR'),
  Asset('OMR', AssetKind.currency, 'ريال عماني', 'OMR'),
  Asset('BHD', AssetKind.currency, 'دينار بحريني', 'BHD'),
  Asset('JOD', AssetKind.currency, 'دينار أردني', 'JOD'),
  Asset('CAD', AssetKind.currency, 'دولار كندي', 'CAD'),
  Asset('AUD', AssetKind.currency, 'دولار أسترالي', 'AUD'),
  Asset('CNY', AssetKind.currency, 'يوان صيني', 'CNY'),
];

final Map<String, Asset> _byId = {for (final a in assets) a.id: a};

Asset? assetById(String id) => _byId[id];

String kindNameAr(AssetKind kind) => switch (kind) {
  AssetKind.gold => 'ذهب',
  AssetKind.silver => 'فضة',
  AssetKind.currency => 'عملات',
};
