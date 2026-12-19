import 'package:flutter/widgets.dart';

import '../data/assets.dart';

extension Tr on BuildContext {
  bool get isEn => Localizations.maybeLocaleOf(this)?.languageCode == 'en';

  String t(String ar, String en) => isEn ? en : ar;

  String assetName(String id) {
    final a = assetById(id);
    if (a == null) return id;
    return isEn ? a.nameEn : a.nameAr;
  }

  String kindName(AssetKind kind) => switch (kind) {
    AssetKind.gold => t('ذهب', 'Gold'),
    AssetKind.silver => t('فضة', 'Silver'),
    AssetKind.currency => t('عملات', 'Currencies'),
  };

  String get pound => t('جنيه', 'EGP');
}

extension UnitName on BuildContext {
  String unitName(Asset asset) {
    if (asset.isCurrency) return asset.id;
    if (asset.unitAr == 'جنيه') return t('جنيه', 'coin');
    return t('جرام', 'g');
  }
}
