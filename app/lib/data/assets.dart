/// Everything a user can hold: gold, silver and foreign currencies.
/// Mirrors backend/src/assets.js; the ids must match.
library;

enum AssetKind { gold, silver, currency }

class Asset {
  const Asset(this.id, this.kind, this.nameAr, this.unitAr, this.nameEn);

  final String id;
  final AssetKind kind;
  final String nameAr;
  final String nameEn;

  /// What one unit is called: جرام, جنيه, or the currency code.
  final String unitAr;

  bool get isCurrency => kind == AssetKind.currency;
}

const List<Asset> assets = [
  Asset('gold24', AssetKind.gold, 'ذهب عيار 24', 'جرام', 'Gold 24K'),
  Asset('gold21', AssetKind.gold, 'ذهب عيار 21', 'جرام', 'Gold 21K'),
  Asset('gold18', AssetKind.gold, 'ذهب عيار 18', 'جرام', 'Gold 18K'),
  Asset('goldPound', AssetKind.gold, 'جنيه ذهب', 'جنيه', 'Gold pound'),
  Asset('silver999', AssetKind.silver, 'فضة 999', 'جرام', 'Silver 999'),
  Asset('silver925', AssetKind.silver, 'فضة 925', 'جرام', 'Silver 925'),
  Asset('USD', AssetKind.currency, 'دولار أمريكي', 'USD', 'US dollar'),
  Asset('EUR', AssetKind.currency, 'يورو', 'EUR', 'Euro'),
  Asset('GBP', AssetKind.currency, 'جنيه إسترليني', 'GBP', 'British pound'),
  Asset('SAR', AssetKind.currency, 'ريال سعودي', 'SAR', 'Saudi riyal'),
  Asset('AED', AssetKind.currency, 'درهم إماراتي', 'AED', 'UAE dirham'),
  Asset('KWD', AssetKind.currency, 'دينار كويتي', 'KWD', 'Kuwaiti dinar'),
  Asset('QAR', AssetKind.currency, 'ريال قطري', 'QAR', 'Qatari riyal'),
  Asset('OMR', AssetKind.currency, 'ريال عماني', 'OMR', 'Omani rial'),
  Asset('BHD', AssetKind.currency, 'دينار بحريني', 'BHD', 'Bahraini dinar'),
  Asset('JOD', AssetKind.currency, 'دينار أردني', 'JOD', 'Jordanian dinar'),
  Asset('CAD', AssetKind.currency, 'دولار كندي', 'CAD', 'Canadian dollar'),
  Asset('AUD', AssetKind.currency, 'دولار أسترالي', 'AUD', 'Australian dollar'),
  Asset('CNY', AssetKind.currency, 'يوان صيني', 'CNY', 'Chinese yuan'),
];

final Map<String, Asset> _byId = {for (final a in assets) a.id: a};

Asset? assetById(String id) => _byId[id];

String kindNameAr(AssetKind kind) => switch (kind) {
  AssetKind.gold => 'ذهب',
  AssetKind.silver => 'فضة',
  AssetKind.currency => 'عملات',
};
