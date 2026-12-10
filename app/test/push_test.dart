import 'dart:async';

import 'package:dahaby/data/push_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeChannel implements PushChannel {
  FakeChannel(this.reg);

  final Map<String, Object?>? reg;
  final refreshController = StreamController<Map<String, Object?>>.broadcast();

  @override
  Future<Map<String, Object?>?> register() async => reg;
  @override
  Stream<Map<String, Object?>> get refreshes => refreshController.stream;
  @override
  Stream<PushNote> get opened => const Stream.empty();
  @override
  Stream<PushNote> get received => const Stream.empty();
  @override
  Future<PushNote?> initial() async => null;
}

/// A Dio that answers from [reply] and records each request.
Dio fakeDio(List<RequestOptions> seen, Object? Function(RequestOptions) reply) {
  final dio = Dio(BaseOptions(baseUrl: 'http://test'));
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (o, h) {
        seen.add(o);
        h.resolve(Response(requestOptions: o, statusCode: 200, data: reply(o)));
      },
    ),
  );
  return dio;
}

void main() {
  test(
    'registers the phone after sign-in, follows token refreshes, forgets it on sign-out',
    () async {
      final seen = <RequestOptions>[];
      final channel = FakeChannel({'provider': 'fcm', 'token': 'tok-1'});
      final repo = PushRepository(fakeDio(seen, (_) => null), channel);

      expect(await repo.enable('en'), isTrue);
      expect(seen.single.method, 'PUT');
      expect(seen.single.path, '/me/devices');
      expect(seen.single.data, {
        'provider': 'fcm',
        'token': 'tok-1',
        'lang': 'en',
      });

      channel.refreshController.add({'provider': 'fcm', 'token': 'tok-2'});
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(seen.last.data['token'], 'tok-2');

      await repo.disable();
      expect(seen.last.method, 'DELETE');
      expect(seen.last.data, {'token': 'tok-2'});
    },
  );

  test('no push channel, or none on this device: nothing is sent', () async {
    final seen = <RequestOptions>[];
    expect(
      await PushRepository(fakeDio(seen, (_) => null), null).enable('ar'),
      isFalse,
    );
    expect(
      await PushRepository(
        fakeDio(seen, (_) => null),
        FakeChannel(null),
      ).enable('ar'),
      isFalse,
    );
    expect(seen, isEmpty);
  });

  test('reads and adds price alerts', () async {
    final seen = <RequestOptions>[];
    final repo = PushRepository(
      fakeDio(
        seen,
        (o) => o.method == 'GET'
            ? {
                'alerts': [
                  {
                    'id': 'a1',
                    'asset': 'gold21',
                    'op': 'below',
                    'price': 5000,
                    'firedAt': '2026-12-20T10:00:00Z',
                  },
                  {'bad': true},
                ],
              }
            : {
                'alert': {
                  'id': 'a2',
                  'asset': 'USD',
                  'op': 'above',
                  'price': 55.5,
                  'firedAt': null,
                },
              },
      ),
      null,
    );
    final alerts = await repo.alerts();
    expect(alerts, hasLength(1));
    expect(alerts.single.above, isFalse);
    expect(alerts.single.firedAt, isNotNull);

    final added = await repo.addAlert('USD', above: true, price: 55.5);
    expect(added.price, 55.5);
    expect(seen.last.data, {'asset': 'USD', 'op': 'above', 'price': 55.5});
  });
}
