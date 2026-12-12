import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../config.dart';
import 'history_point.dart';
import 'price_snapshot.dart';

/// Keeps the last snapshot on the device so the app can open without internet.
abstract class SnapshotCache {
  String? read();
  Future<void> write(String json);
}

/// The last snapshot in shared_preferences, used by the web build (the
/// phone keeps it in SQLite).
class PrefsSnapshotCache implements SnapshotCache {
  PrefsSnapshotCache(this._prefs);

  static const _key = 'prices.lastSnapshot';
  final SharedPreferences _prefs;

  @override
  String? read() => _prefs.getString(_key);

  @override
  Future<void> write(String json) => _prefs.setString(_key, json);
}

/// Price history saved on the device, so the charts still show the last
/// days the app saw when there is no internet.
abstract class PriceArchive {
  /// [series] is 'daily' (Egyptian market) or 'long' (weekly world/official).
  Future<void> saveHistory(
    String assetId,
    String series,
    List<HistoryPoint> points,
  );

  /// Saved points from [from] on (all of them when null), oldest first.
  Future<List<HistoryPoint>> history(
    String assetId,
    String series, {
    DateTime? from,
  });

  Future<void> saveSpark(Map<String, List<double>> series);
  Future<Map<String, List<double>>> spark();
}

/// The app's only door to price data. It talks to the Dahaby backend and
/// nothing else.
class PriceRepository {
  PriceRepository({
    required SnapshotCache cache,
    this.archive,
    Dio? dio,
    WebSocketChannel Function(Uri uri)? connect,
  }) : _cache = cache,
       _dio =
           dio ??
           Dio(
             BaseOptions(
               baseUrl: backendUrl,
               connectTimeout: const Duration(seconds: 8),
               receiveTimeout: const Duration(seconds: 8),
             ),
           ),
       _connect = connect ?? WebSocketChannel.connect;

  final SnapshotCache _cache;

  /// The device copy of past prices; null keeps nothing (the web build).
  final PriceArchive? archive;
  final Dio _dio;
  final WebSocketChannel Function(Uri uri) _connect;

  /// The snapshot saved from the last session, if any.
  PriceSnapshot? cached() {
    final raw = _cache.read();
    if (raw == null) return null;
    try {
      return PriceSnapshot.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  /// One-off fetch, used when the socket is not available.
  Future<PriceSnapshot> fetch() async {
    final res = await _dio.get<Map<String, dynamic>>('/prices');
    return _accept(res.data!);
  }

  /// Daily values of every asset for the last [days] days, oldest first,
  /// for the small charts in the market list.
  Future<Map<String, List<double>>> spark({int days = 30}) => _orSaved(
    () async {
      final series = await _spark(days);
      if (series.isNotEmpty) await archive?.saveSpark(series);
      return series;
    },
    () async => await archive?.spark() ?? const {},
    (s) => s.isEmpty,
  );

  Future<Map<String, List<double>>> _spark(int days) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/spark',
      queryParameters: {'days': days},
    );
    final raw = res.data?['assets'];
    if (raw is! Map) return const {};
    return {
      for (final e in raw.entries)
        if (e.value is List)
          '${e.key}': [
            for (final v in e.value as List)
              if (v is num) v.toDouble(),
          ],
    };
  }

  /// Daily prices of one asset for the last [days] days, oldest first.
  Future<List<HistoryPoint>> history(String assetId, {int days = 30}) =>
      _orSaved(
        () async {
          final points = await _history(assetId, days);
          await archive?.saveHistory(assetId, 'daily', points);
          return points;
        },
        () async =>
            await archive?.history(
              assetId,
              'daily',
              from: DateTime.now().subtract(Duration(days: days)),
            ) ??
            const [],
        (p) => p.isEmpty,
      );

  Future<List<HistoryPoint>> _history(String assetId, int days) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/history',
      queryParameters: {'asset': assetId, 'days': days},
    );
    return [
      for (final p in (res.data?['points'] as List? ?? const []))
        ?HistoryPoint.fromJson(p),
    ];
  }

  /// Weekly official (currencies) or world (metals) prices since March 2024,
  /// oldest first, as points with only [HistoryPoint.ref] set.
  Future<List<HistoryPoint>> longHistory(String assetId) => _orSaved(
    () async {
      final points = await _longHistory(assetId);
      await archive?.saveHistory(assetId, 'long', points);
      return points;
    },
    () async => await archive?.history(assetId, 'long') ?? const [],
    (p) => p.isEmpty,
  );

  Future<List<HistoryPoint>> _longHistory(String assetId) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/history/long',
      queryParameters: {'asset': assetId},
    );
    return [
      for (final p in (res.data?['points'] as List? ?? const []))
        if (p is Map &&
            p['value'] is num &&
            DateTime.tryParse('${p['date']}') != null)
          HistoryPoint(
            date: DateTime.parse('${p['date']}'),
            ref: (p['value'] as num).toDouble(),
          ),
    ];
  }

  /// Asks the server; when that fails, answers from the device copy, or
  /// rethrows when there is no copy either.
  Future<T> _orSaved<T>(
    Future<T> Function() online,
    Future<T> Function() saved,
    bool Function(T) isEmpty,
  ) async {
    try {
      return await online();
    } catch (e, stack) {
      T? copy;
      try {
        copy = await saved();
      } catch (_) {
        copy = null;
      }
      if (copy == null || isEmpty(copy)) Error.throwWithStackTrace(e, stack);
      return copy;
    }
  }

  /// Live prices. The backend pushes a snapshot on connect and again every
  /// time a price moves. The stream ends or errors when the connection drops;
  /// the caller decides when to reconnect.
  Stream<PriceSnapshot> live() async* {
    final channel = _connect(pricesSocketUri);
    try {
      await channel.ready;
      await for (final message in channel.stream) {
        if (message is! String) continue;
        final PriceSnapshot snapshot;
        try {
          snapshot = _accept(jsonDecode(message) as Map<String, dynamic>);
        } catch (_) {
          continue; // skip a malformed message, keep the connection
        }
        yield snapshot;
      }
    } finally {
      await channel.sink.close();
    }
  }

  PriceSnapshot _accept(Map<String, dynamic> json) {
    final snapshot = PriceSnapshot.fromJson(json);
    _cache.write(jsonEncode(json));
    return snapshot;
  }
}
