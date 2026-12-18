import 'dart:convert';

import 'package:dahaby/data/api.dart';
import 'package:dahaby/data/auth_repository.dart';
import 'package:dahaby/data/price_snapshot.dart';
import 'package:dahaby/logic/auth_cubit.dart';
import 'package:dahaby/ui/converter_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers Dio requests from a function, recording what was sent.
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.answer);
  final ResponseBody Function(RequestOptions) answer;
  final sent = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? body,
    Future<void>? cancel,
  ) async {
    sent.add(options);
    return answer(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object body, [int status = 200]) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: ['application/json; charset=utf-8'],
  },
);

const _user = {'id': 'u1', 'email': 'amr@example.com', 'name': 'عمرو'};

void main() {
  group('auth', () {
    test('signs in, keeps the token and sends it with every call', () async {
      final tokens = MemoryTokenStore();
      final dio = apiDio(tokens);
      final adapter = _FakeAdapter(
        (o) => switch (o.path) {
          '/auth/login' => _json({'token': 'secret-token', 'user': _user}),
          '/me' => _json({'user': _user}),
          _ => _json({}, 404),
        },
      );
      dio.httpClientAdapter = adapter;
      final cubit = AuthCubit(AuthRepository(dio, tokens));
      addTearDown(cubit.close);

      await cubit.start();
      expect(cubit.state.status, AuthStatus.signedOut);

      await cubit.login('amr@example.com', 'gold-2026');
      expect(cubit.state.status, AuthStatus.signedIn);
      expect(cubit.state.user?.name, 'عمرو');
      expect(tokens.token, 'secret-token');

      // A fresh start uses the saved token.
      final again = AuthCubit(AuthRepository(dio, tokens));
      addTearDown(again.close);
      await again.start();
      expect(again.state.user?.email, 'amr@example.com');
      expect(adapter.sent.last.headers['authorization'], 'Bearer secret-token');
    });

    test('shows the server reason in Arabic, and drops a dead token', () async {
      final tokens = MemoryTokenStore()..token = 'old';
      final dio = apiDio(tokens)
        ..httpClientAdapter = _FakeAdapter(
          (o) => switch (o.path) {
            '/me' => _json({'error': 'sign in first'}, 401),
            _ => _json({'error': 'x', 'code': 'bad_credentials'}, 401),
          },
        );
      final cubit = AuthCubit(AuthRepository(dio, tokens));
      addTearDown(cubit.close);

      await cubit.start();
      expect(cubit.state.status, AuthStatus.signedOut);
      expect(tokens.token, isNull);

      await cubit.login('amr@example.com', 'nope-nope');
      expect(cubit.state.error, 'الإيميل أو الباسورد غلط.');
      expect(cubit.state.busy, isFalse);
    });
  });

  group('converter', () {
    final snap = PriceSnapshot(
      updatedAt: DateTime.utc(2026, 12, 18),
      assets: const {
        'USD': Quote(buy: 50.5, sell: 49.5, ref: 50),
        'EUR': Quote(buy: 55, sell: 54, ref: 54.5),
      },
    );

    test('turns dollars into pounds at the bank and official rates', () {
      expect(
        convert(amount: 100, from: 'USD', to: 'EGP', snapshot: snap),
        4950,
      );
      expect(
        convert(
          amount: 100,
          from: 'USD',
          to: 'EGP',
          snapshot: snap,
          basis: RateBasis.official,
        ),
        5000,
      );
      expect(
        convert(amount: 5050, from: 'EGP', to: 'USD', snapshot: snap),
        100,
      );
    });

    test('crosses two currencies through the pound', () {
      final r = convert(amount: 100, from: 'EUR', to: 'USD', snapshot: snap)!;
      expect(r, closeTo(5400 / 50.5, 1e-9));
      expect(
        convert(amount: 1, from: 'USD', to: 'KWD', snapshot: snap),
        isNull,
      );
      expect(convert(amount: 7, from: 'USD', to: 'USD', snapshot: null), 7);
    });

    test('offers the pound and every currency', () {
      expect(converterCodes.first, 'EGP');
      expect(converterCodes, containsAll(['USD', 'EUR', 'SAR', 'KWD']));
    });
  });
}
