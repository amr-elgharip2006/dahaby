import 'package:equatable/equatable.dart';

double? _d(Object? v) => v is num ? v.toDouble() : null;

/// Prices for one asset in EGP per unit.
///
/// [buy] is what you pay a dealer or bank, [sell] is what they pay you,
/// and [ref] is the world (metals) or official (currencies) price.
/// [prev] is what one unit was worth at yesterday's close.
class Quote extends Equatable {
  const Quote({this.buy, this.sell, this.ref, this.prev});

  final double? buy;
  final double? sell;
  final double? ref;
  final double? prev;

  /// What one unit is worth if you sell it today.
  double? get value => sell ?? ref;

  /// Today's move against yesterday's close, in EGP.
  double? get change {
    final v = value;
    return v == null || prev == null ? null : v - prev!;
  }

  /// Today's move in percent.
  double? get changePct {
    final c = change;
    return c == null || prev == null || prev == 0 ? null : c / prev! * 100;
  }

  static Quote? fromJson(Object? json) {
    if (json is! Map) return null;
    final q = Quote(
      buy: _d(json['buy']),
      sell: _d(json['sell']),
      ref: _d(json['ref']),
      prev: _d(json['prev']),
    );
    return q.buy == null && q.sell == null && q.ref == null ? null : q;
  }

  @override
  List<Object?> get props => [buy, sell, ref, prev];
}

/// World ounce prices in USD. Update every few seconds.
class WorldPrices extends Equatable {
  const WorldPrices({
    required this.goldOunceUsd,
    required this.silverOunceUsd,
    this.asOf,
  });

  final double goldOunceUsd;
  final double silverOunceUsd;
  final DateTime? asOf;

  static WorldPrices? fromJson(Object? json) {
    if (json is! Map) return null;
    final gold = _d(json['goldOunceUsd']);
    final silver = _d(json['silverOunceUsd']);
    if (gold == null || silver == null) return null;
    return WorldPrices(
      goldOunceUsd: gold,
      silverOunceUsd: silver,
      asOf: DateTime.tryParse('${json['asOf']}'),
    );
  }

  @override
  List<Object?> get props => [goldOunceUsd, silverOunceUsd, asOf];
}

/// One message from the backend: every price the app shows.
class PriceSnapshot extends Equatable {
  const PriceSnapshot({
    required this.updatedAt,
    this.usdEgp,
    this.world,
    this.localAsOf,
    this.assets = const {},
  });

  final DateTime updatedAt;
  final double? usdEgp;
  final WorldPrices? world;

  /// When the Egyptian market (dealer) prices were last read.
  final DateTime? localAsOf;

  /// Asset id -> prices. See data/assets.dart for the ids.
  final Map<String, Quote> assets;

  Quote? quote(String assetId) => assets[assetId];

  factory PriceSnapshot.fromJson(Map<String, dynamic> json) {
    final updatedAt = DateTime.tryParse('${json['updatedAt']}');
    if (updatedAt == null) {
      throw const FormatException('snapshot has no updatedAt');
    }
    final raw = json['assets'];
    final quotes = <String, Quote>{};
    if (raw is Map) {
      for (final entry in raw.entries) {
        final q = Quote.fromJson(entry.value);
        if (q != null) quotes['${entry.key}'] = q;
      }
    }
    return PriceSnapshot(
      updatedAt: updatedAt,
      usdEgp: _d(json['usdEgp']),
      world: WorldPrices.fromJson(json['world']),
      localAsOf: DateTime.tryParse('${json['localAsOf']}'),
      assets: quotes,
    );
  }

  @override
  List<Object?> get props => [updatedAt, usdEgp, world, localAsOf, assets];
}
