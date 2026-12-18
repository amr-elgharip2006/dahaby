import 'package:flutter/widgets.dart';

import '../data/assets.dart';

/// Arabic and English. Every string is written in both, side by side, at the
/// place it is used: `context.t('السوق', 'Market')`.
extension Tr on BuildContext {
  bool get isEn => Localizations.maybeLocaleOf(this)?.languageCode == 'en';

  String t(String ar, String en) => isEn ? en : ar;

  /// An asset's full name in the app's language.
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

  /// "جنيه" / "EGP" after amounts.
  String get pound => t('جنيه', 'EGP');
}

extension UnitName on BuildContext {
  /// What one unit of an asset is called: جرام / gram, the currency code...
  String unitName(Asset asset) {
    if (asset.isCurrency) return asset.id;
    if (asset.unitAr == 'جنيه') return t('جنيه', 'coin');
    return t('جرام', 'g');
  }
}
