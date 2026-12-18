import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/history_point.dart';
import '../data/price_repository.dart';

enum HistoryStatus { loading, ready, failed }

class HistoryState extends Equatable {
  const HistoryState({
    this.assetId = 'gold21',
    this.days = 30,
    this.status = HistoryStatus.loading,
    this.points = const [],
  });

  final String assetId;
  final int days;
  final HistoryStatus status;
  final List<HistoryPoint> points;

  @override
  List<Object?> get props => [assetId, days, status, points];
}

/// Loads the daily history for the chart, one asset and range at a time.
class HistoryCubit extends Cubit<HistoryState> {
  HistoryCubit(this._repository, {String assetId = 'gold21'})
    : super(HistoryState(assetId: assetId));

  final PriceRepository _repository;
  final _cache = <String, List<HistoryPoint>>{};

  Future<void> load({String? assetId, int? days}) async {
    final id = assetId ?? state.assetId;
    final range = days ?? state.days;
    final key = '$id/$range';
    final cached = _cache[key];
    if (cached != null) {
      emit(
        HistoryState(
          assetId: id,
          days: range,
          status: HistoryStatus.ready,
          points: cached,
        ),
      );
      return;
    }
    emit(HistoryState(assetId: id, days: range));
    try {
      final points = await _repository.history(id, days: range);
      if (isClosed || state.assetId != id || state.days != range) return;
      if (points.isNotEmpty) _cache[key] = points;
      emit(
        HistoryState(
          assetId: id,
          days: range,
          status: HistoryStatus.ready,
          points: points,
        ),
      );
    } catch (_) {
      if (isClosed || state.assetId != id || state.days != range) return;
      emit(
        HistoryState(assetId: id, days: range, status: HistoryStatus.failed),
      );
    }
  }
}
