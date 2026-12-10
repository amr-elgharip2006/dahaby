import 'dart:async';

import 'package:dio/dio.dart';
import 'package:equatable/equatable.dart';
import 'package:wasla/wasla.dart';

/// A notification as the app sees it.
class PushNote {
  const PushNote({this.title, this.body, this.data = const {}});

  final String? title;
  final String? body;
  final Map<String, String> data;

  /// The asset a price alert was about, if any.
  String? get asset => data['asset'];
}

/// Where push tokens and notifications come from. [WaslaChannel] on phones;
/// tests use a fake.
abstract class PushChannel {
  /// Asks for permission and returns `{provider, token, env?}`, or null when
  /// this device has no push channel.
  Future<Map<String, Object?>?> register();
  Stream<Map<String, Object?>> get refreshes;
  Stream<PushNote> get opened;

  /// Notifications that arrive while the app is open. Android does not show
  /// these itself, so the app does.
  Stream<PushNote> get received;
  Future<PushNote?> initial();
}

class WaslaChannel implements PushChannel {
  @override
  Future<Map<String, Object?>?> register() async =>
      (await Wasla.init())?.toJson();

  @override
  Stream<Map<String, Object?>> get refreshes =>
      Wasla.onTokenRefresh.map((r) => r.toJson());

  @override
  Stream<PushNote> get opened => Wasla.onOpened.map(_note);

  @override
  Stream<PushNote> get received => Wasla.onMessage.map(_note);

  @override
  Future<PushNote?> initial() async {
    final m = await Wasla.getInitialMessage();
    return m == null ? null : _note(m);
  }

  static PushNote _note(WaslaMessage m) =>
      PushNote(title: m.title, body: m.body, data: m.data);
}

/// "Tell me when gold 21 goes above 6,000".
class PriceAlert extends Equatable {
  const PriceAlert({
    required this.id,
    required this.asset,
    required this.above,
    required this.price,
    this.firedAt,
  });

  final String id;
  final String asset;

  /// True for "goes above", false for "goes below".
  final bool above;
  final double price;

  /// When it was sent. An alert fires once.
  final DateTime? firedAt;

  static PriceAlert? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'], asset = json['asset'], price = json['price'];
    if (id is! String || asset is! String || price is! num) return null;
    final fired = json['firedAt'];
    return PriceAlert(
      id: id,
      asset: asset,
      above: json['op'] != 'below',
      price: price.toDouble(),
      firedAt: fired is String ? DateTime.tryParse(fired) : null,
    );
  }

  @override
  List<Object?> get props => [id, asset, above, price, firedAt];
}

class PushException implements Exception {
  const PushException(this.message);
  final String message;
}

/// Registers this phone for notifications with the backend, and keeps the
/// user's price alerts there.
class PushRepository {
  PushRepository(this._dio, this._channel);

  final Dio _dio;
  final PushChannel? _channel;
  Map<String, Object?>? _registration;
  StreamSubscription<Map<String, Object?>>? _refresh;
  String _lang = 'ar';

  /// Whether this device can get notifications at all.
  bool get supported => _channel != null;

  /// Taps on notifications while the app runs.
  Stream<PushNote> get opened => _channel?.opened ?? const Stream.empty();

  /// Notifications that arrive while the app is open.
  Stream<PushNote> get received => _channel?.received ?? const Stream.empty();

  /// The notification that opened the app, if it was one.
  Future<PushNote?> initial() async {
    try {
      return await _channel?.initial();
    } catch (_) {
      return null;
    }
  }

  /// Call after sign-in. Returns false when this phone cannot get push
  /// (no Google services, permission refused) or the server is not reached.
  Future<bool> enable(String lang) async {
    final channel = _channel;
    if (channel == null) return false;
    _lang = lang;
    try {
      final reg = await channel.register();
      if (reg == null) return false;
      _registration = reg;
      await _send(reg);
      _refresh ??= channel.refreshes.listen((r) {
        _registration = r;
        _send(r).ignore();
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Call before sign-out, while the token still works, so this phone stops
  /// getting that account's notifications.
  Future<void> disable() async {
    final reg = _registration;
    await _refresh?.cancel();
    _refresh = null;
    _registration = null;
    if (reg == null) return;
    try {
      await _dio.delete<void>('/me/devices', data: {'token': reg['token']});
    } on DioException {
      // Offline: the server drops the token once Firebase says it is gone.
    }
  }

  Future<void> _send(Map<String, Object?> reg) =>
      _dio.put<void>('/me/devices', data: {...reg, 'lang': _lang});

  Future<List<PriceAlert>> alerts() async {
    final res = await _call(() => _dio.get<Map<String, dynamic>>('/alerts'));
    final list = res.data?['alerts'];
    return list is List
        ? list.map(PriceAlert.fromJson).whereType<PriceAlert>().toList()
        : const [];
  }

  Future<PriceAlert> addAlert(
    String asset, {
    required bool above,
    required double price,
  }) async {
    final res = await _call(
      () => _dio.post<Map<String, dynamic>>(
        '/alerts',
        data: {'asset': asset, 'op': above ? 'above' : 'below', 'price': price},
      ),
    );
    final alert = PriceAlert.fromJson(res.data?['alert']);
    if (alert == null) throw const PushException('bad reply');
    return alert;
  }

  Future<void> removeAlert(String id) =>
      _call(() => _dio.delete<void>('/alerts/$id'));

  Future<Response<T>> _call<T>(Future<Response<T>> Function() request) async {
    try {
      return await request();
    } on DioException catch (e) {
      final data = e.response?.data;
      final msg = data is Map && data['error'] is String
          ? data['error'] as String
          : null;
      throw PushException(msg ?? (e.response == null ? 'offline' : 'error'));
    }
  }
}
