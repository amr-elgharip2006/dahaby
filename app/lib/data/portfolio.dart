import 'dart:convert';
import 'dart:math';

import 'package:equatable/equatable.dart';
import 'package:hive/hive.dart';

import 'assets.dart';
import 'price_snapshot.dart';

/// Something the user owns: grams of gold or silver, gold pounds, or an
/// amount of a foreign currency. Stays on the phone only.
class Holding extends Equatable {
  const Holding({
    required this.id,
    required this.assetId,
    required this.quantity,
    this.buyPriceEgp,
    this.boughtOn,
    this.note,
  });

  final String id;
  final String assetId;
  final double quantity;

  /// Price paid per unit in EGP, if the user knows it.
  final double? buyPriceEgp;
  final DateTime? boughtOn;
  final String? note;

  Asset? get asset => assetById(assetId);

  static String newId() =>
      '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
      '${Random().nextInt(1 << 20).toRadixString(36)}';

  Holding copyWith({
    String? assetId,
    double? quantity,
    double? Function()? buyPriceEgp,
    DateTime? Function()? boughtOn,
    String? Function()? note,
  }) {
    return Holding(
      id: id,
      assetId: assetId ?? this.assetId,
      quantity: quantity ?? this.quantity,
      buyPriceEgp: buyPriceEgp != null ? buyPriceEgp() : this.buyPriceEgp,
      boughtOn: boughtOn != null ? boughtOn() : this.boughtOn,
      note: note != null ? note() : this.note,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'assetId': assetId,
    'quantity': quantity,
    if (buyPriceEgp != null) 'buyPriceEgp': buyPriceEgp,
    if (boughtOn != null) 'boughtOn': _date(boughtOn!),
    if (note != null && note!.isNotEmpty) 'note': note,
  };

  static Holding? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final assetId = json['assetId'];
    final quantity = json['quantity'];
    if (id is! String || assetId is! String || quantity is! num) return null;
    if (assetById(assetId) == null || quantity <= 0) return null;
    final price = json['buyPriceEgp'];
    return Holding(
      id: id,
      assetId: assetId,
      quantity: quantity.toDouble(),
      buyPriceEgp: price is num ? price.toDouble() : null,
      boughtOn: DateTime.tryParse('${json['boughtOn']}'),
      note: json['note'] is String ? json['note'] as String : null,
    );
  }

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  @override
  List<Object?> get props => [
    id,
    assetId,
    quantity,
    buyPriceEgp,
    boughtOn,
    note,
  ];
}

/// Where the holdings are saved on the device.
abstract class PortfolioStore {
  List<Holding> read();
  Future<void> write(List<Holding> holdings);
}

class HivePortfolioStore implements PortfolioStore {
  HivePortfolioStore(this._box);

  static const boxName = 'portfolio';
  static const _key = 'holdings';
  final Box<String> _box;

  @override
  List<Holding> read() {
    final raw = _box.get(_key);
    if (raw == null) return const [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      return [for (final h in list.map(Holding.fromJson)) ?h];
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> write(List<Holding> holdings) =>
      _box.put(_key, jsonEncode([for (final h in holdings) h.toJson()]));
}

/// One holding valued at today's prices.
class HoldingValue {
  const HoldingValue(this.holding, this.unitValue);

  final Holding holding;

  /// What one unit is worth today, or null when there is no price.
  final double? unitValue;

  double? get value => unitValue == null ? null : unitValue! * holding.quantity;
  double? get cost => holding.buyPriceEgp == null
      ? null
      : holding.buyPriceEgp! * holding.quantity;
  double? get profit => value == null || cost == null ? null : value! - cost!;
  double? get profitPct => profit == null || cost == null || cost == 0
      ? null
      : profit! / cost! * 100;
}

/// The whole portfolio valued at today's prices. Value is what a dealer or
/// bank would pay today; profit only counts holdings with a purchase price.
class PortfolioValuation {
  PortfolioValuation(List<Holding> holdings, PriceSnapshot? snapshot)
    : items = [
        for (final h in holdings)
          HoldingValue(h, snapshot?.quote(h.assetId)?.value),
      ];

  final List<HoldingValue> items;

  double get totalValue => items.fold(0, (sum, x) => sum + (x.value ?? 0));

  Iterable<HoldingValue> get _withCost =>
      items.where((x) => x.value != null && x.cost != null);

  double? get totalCost => _withCost.isEmpty
      ? null
      : _withCost.fold<double>(0, (s, x) => s + x.cost!);

  double? get totalProfit => _withCost.isEmpty
      ? null
      : _withCost.fold<double>(0, (s, x) => s + x.profit!);

  double? get totalProfitPct {
    final cost = totalCost;
    final profit = totalProfit;
    return cost == null || profit == null || cost == 0
        ? null
        : profit / cost * 100;
  }

  Map<AssetKind, double> get valueByKind {
    final out = <AssetKind, double>{};
    for (final x in items) {
      final kind = x.holding.asset?.kind;
      if (kind == null || x.value == null) continue;
      out[kind] = (out[kind] ?? 0) + x.value!;
    }
    return out;
  }

  bool get hasUnpriced => items.any((x) => x.value == null);
}
