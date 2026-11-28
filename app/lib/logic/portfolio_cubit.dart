import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/assistant_repository.dart';
import '../data/portfolio.dart';

/// The user's holdings. Every change is saved on the device right away.
class PortfolioCubit extends Cubit<List<Holding>> {
  PortfolioCubit(this._store) : super(_store.read());

  final PortfolioStore _store;

  /// Loads the portfolio of the account that just signed in, or empties it
  /// on sign-out. Only does something with a [SyncedPortfolioStore].
  Future<void> useAccount(String? userId) async {
    final store = _store;
    if (store is! SyncedPortfolioStore) return;
    store.useAccount(userId);
    emit(store.read());
    if (userId == null) return;
    final synced = await store.sync();
    if (!isClosed) emit(synced);
  }

  Future<void> add(Holding holding) => _save([...state, holding]);

  Future<void> replace(Holding holding) =>
      _save([for (final h in state) h.id == holding.id ? holding : h]);

  Future<void> remove(String id) => _save([
    for (final h in state)
      if (h.id != id) h,
  ]);

  /// Applies a change the assistant proposed and the user confirmed.
  /// Returns false if it no longer applies (e.g. the holding was deleted).
  Future<bool> apply(Proposal p) async {
    switch (p.type) {
      case ProposalType.add:
        final h = p.holding;
        if (h == null) return false;
        await add(
          Holding(
            id: Holding.newId(),
            assetId: h.assetId,
            quantity: h.quantity,
            buyPriceEgp: h.buyPriceEgp,
            boughtOn: h.boughtOn,
            note: h.note,
          ),
        );
        return true;
      case ProposalType.update:
        final current = _find(p.holdingId);
        if (current == null) return false;
        final c = p.changes;
        final quantity = c['quantity'];
        final price = c['buyPriceEgp'];
        await replace(
          current.copyWith(
            quantity: quantity is num && quantity > 0
                ? quantity.toDouble()
                : null,
            buyPriceEgp: price is num ? () => price.toDouble() : null,
            boughtOn: c['boughtOn'] is String
                ? () => DateTime.tryParse(c['boughtOn'] as String)
                : null,
            note: c['note'] is String ? () => c['note'] as String : null,
          ),
        );
        return true;
      case ProposalType.remove:
        if (_find(p.holdingId) == null) return false;
        await remove(p.holdingId!);
        return true;
    }
  }

  Holding? _find(String? id) {
    for (final h in state) {
      if (h.id == id) return h;
    }
    return null;
  }

  Future<void> _save(List<Holding> holdings) async {
    emit(holdings);
    await _store.write(holdings);
  }
}
