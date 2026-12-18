import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/price_repository.dart';

/// Daily values of every asset for the small charts in the market list.
/// Loads at start and again every [refresh]; on failure the last good
/// series stay on screen.
class SparkCubit extends Cubit<Map<String, List<double>>> {
  SparkCubit(this._repository, {this.refresh = const Duration(minutes: 30)})
    : super(const {});

  final PriceRepository _repository;
  final Duration refresh;
  Timer? _timer;

  Future<void> start() async {
    _timer?.cancel();
    _timer = Timer.periodic(refresh, (_) => load());
    await load();
  }

  Future<void> load() async {
    try {
      final series = await _repository.spark();
      if (!isClosed && series.isNotEmpty) emit(series);
    } catch (_) {
      // Keep what we have; the next tick tries again.
    }
  }

  @override
  Future<void> close() {
    _timer?.cancel();
    return super.close();
  }
}
