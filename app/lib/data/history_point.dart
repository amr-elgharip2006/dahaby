import 'package:equatable/equatable.dart';

double? _d(Object? v) => v is num ? v.toDouble() : null;

class HistoryPoint extends Equatable {
  const HistoryPoint({required this.date, this.buy, this.sell, this.ref});

  final DateTime date;

  final double? buy;
  final double? sell;

  final double? ref;

  double? get value => sell ?? ref;

  static HistoryPoint? fromJson(Object? json) {
    if (json is! Map) return null;
    final date = DateTime.tryParse('${json['date']}');
    if (date == null) return null;
    return HistoryPoint(
      date: date,
      buy: _d(json['buy']),
      sell: _d(json['sell']),
      ref: _d(json['ref']),
    );
  }

  @override
  List<Object?> get props => [date, buy, sell, ref];
}
