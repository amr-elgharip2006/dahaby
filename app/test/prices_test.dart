import 'package:flutter_localizations/flutter_localizations.dart';
import 'dart:async';
import 'dart:convert';

import 'package:bloc_test/bloc_test.dart';
import 'package:dio/dio.dart';
import 'package:dahaby/data/api.dart';
import 'package:dahaby/data/auth_repository.dart';
import 'package:dahaby/data/price_repository.dart';
import 'package:dahaby/data/price_snapshot.dart';
import 'package:dahaby/logic/auth_cubit.dart';
import 'package:dahaby/logic/prices_cubit.dart';
import 'package:dahaby/logic/spark_cubit.dart';
import 'package:dahaby/ui/market_screen.dart';
import 'package:dahaby/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockRepository extends Mock implements PriceRepository {}

class _MemoryCache implements SnapshotCache {
  String? value;
  @override
  String? read() => value;
  @override
  Future<void> write(String json) async => value = json;
}

Map<String, dynamic> _json({double gold21 = 5357.26}) => {
  'updatedAt': '2026-11-21T10:48:55.000Z',
  'usdEgp': 53.81,
  'world': {
    'goldOunceUsd': 3539.0,
    'silverOunceUsd': 41.08,
    'asOf': '2026-11-21T10:48:38.000Z',
  },
  'localAsOf': '2026-11-21T10:00:00.000Z',
  'assets': {
    'gold21': {'buy': 5450, 'sell': 5442.17, 'ref': gold21, 'prev': 5469.52},
    'goldPound': {'buy': 43600, 'sell': 43567, 'ref': 42858.08},
    'USD': {'buy': 54.1, 'sell': 53.6, 'ref': 53.81},
    'KWD': {'buy': 175, 'sell': 172, 'ref': null},
    'EUR': {'buy': null, 'sell': null, 'ref': null},
  },
};

PriceSnapshot _snap({double gold21 = 5357.26}) =>
    PriceSnapshot.fromJson(_json(gold21: gold21));

void main() {
  group('PriceSnapshot', () {
    test('parses the backend message', () {
      final s = _snap();
      expect(s.usdEgp, 53.81);
      expect(s.world!.goldOunceUsd, 3539.0);
      expect(
        s.quote('gold21'),
        const Quote(buy: 5450, sell: 5442.17, ref: 5357.26, prev: 5469.52),
      );
      expect(s.quote('KWD')!.value, 172);
      expect(s.quote('gold24'), isNull);
      // An asset with no number at all is dropped.
      expect(s.quote('EUR'), isNull);
      expect(s.localAsOf, DateTime.utc(2026, 11, 21, 10));
    });

    test('a quote is worth the sell price, else the reference', () {
      expect(const Quote(buy: 2, sell: 1, ref: 3).value, 1);
      expect(const Quote(ref: 3).value, 3);
    });

    test('today\'s change is measured against yesterday\'s close', () {
      const q = Quote(sell: 102, prev: 100);
      expect(q.change, 2);
      expect(q.changePct, 2);
      expect(const Quote(sell: 102).change, isNull);
      expect(const Quote(ref: 50, prev: 0).changePct, isNull);
    });

    test('tolerates missing blocks and old cached snapshots', () {
      final s = PriceSnapshot.fromJson({
        'updatedAt': '2026-11-21T10:48:55.000Z',
        'global': {'gold21': 1},
      });
      expect(s.world, isNull);
      expect(s.assets, isEmpty);
    });

    test('rejects a message without a timestamp', () {
      expect(
        () => PriceSnapshot.fromJson({'usdEgp': 1}),
        throwsFormatException,
      );
    });
  });

  group('PriceRepository cache', () {
    test('returns null for an empty or corrupt cache', () {
      final cache = _MemoryCache();
      final repo = PriceRepository(cache: cache);
      expect(repo.cached(), isNull);
      cache.value = 'not json';
      expect(repo.cached(), isNull);
    });

    test('reads back a saved snapshot', () {
      final cache = _MemoryCache()..value = jsonEncode(_json());
      expect(PriceRepository(cache: cache).cached(), _snap());
    });
  });

  group('PricesCubit', () {
    late _MockRepository repo;
    setUp(() => repo = _MockRepository());

    blocTest<PricesCubit, PricesState>(
      'shows the cache first, then goes live',
      build: () {
        when(() => repo.cached()).thenReturn(_snap(gold21: 5000));
        when(() => repo.live()).thenAnswer((_) => Stream.value(_snap()));
        when(() => repo.fetch()).thenAnswer((_) async => _snap());
        return PricesCubit(repo, minRetry: const Duration(hours: 1));
      },
      act: (cubit) => cubit.start(),
      wait: const Duration(milliseconds: 20),
      expect: () => [
        PricesState(snapshot: _snap(gold21: 5000)),
        PricesState(snapshot: _snap(), connection: Connection.live),
        // The stream ended, so the cubit reports offline and keeps the data.
        PricesState(snapshot: _snap(), connection: Connection.offline),
      ],
    );

    blocTest<PricesCubit, PricesState>(
      'keeps cached prices and marks them stale when the server is down',
      build: () {
        when(() => repo.cached()).thenReturn(_snap());
        when(
          () => repo.live(),
        ).thenAnswer((_) => Stream.error(Exception('down')));
        when(() => repo.fetch()).thenThrow(Exception('down'));
        return PricesCubit(repo, minRetry: const Duration(hours: 1));
      },
      act: (cubit) => cubit.start(),
      wait: const Duration(milliseconds: 20),
      verify: (cubit) {
        expect(cubit.state.connection, Connection.offline);
        expect(cubit.state.snapshot, _snap());
        expect(cubit.state.isStale, isTrue);
      },
    );

    blocTest<PricesCubit, PricesState>(
      'falls back to HTTP when the socket fails',
      build: () {
        when(() => repo.cached()).thenReturn(null);
        when(
          () => repo.live(),
        ).thenAnswer((_) => Stream.error(Exception('ws')));
        when(() => repo.fetch()).thenAnswer((_) async => _snap());
        return PricesCubit(repo, minRetry: const Duration(hours: 1));
      },
      act: (cubit) => cubit.start(),
      wait: const Duration(milliseconds: 20),
      verify: (cubit) {
        expect(cubit.state.snapshot, _snap());
        expect(cubit.state.connection, Connection.offline);
      },
    );

    test('reconnects by itself after the connection drops', () async {
      var calls = 0;
      when(() => repo.cached()).thenReturn(null);
      when(() => repo.fetch()).thenThrow(Exception('down'));
      when(() => repo.live()).thenAnswer((_) {
        calls++;
        if (calls == 1) return Stream.error(Exception('dropped'));
        final controller = StreamController<PriceSnapshot>()..add(_snap());
        return controller.stream; // stays open
      });

      final cubit = PricesCubit(
        repo,
        minRetry: const Duration(milliseconds: 10),
      );
      cubit.start();
      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(calls, 2);
      expect(cubit.state.connection, Connection.live);
      await cubit.close();
    });
  });

  group('MarketScreen', () {
    Future<void> pump(WidgetTester tester, PricesState state) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final repo = _MockRepository();
      when(() => repo.spark()).thenAnswer(
        (_) async => {
          'gold21': [5300.0, 5350.0, 5442.17],
        },
      );
      final cubit = PricesCubit(repo)..emit(state);
      final spark = SparkCubit(repo);
      addTearDown(cubit.close);
      addTearDown(spark.close);
      final auth = AuthCubit(AuthRepository(Dio(), MemoryTokenStore()))
        ..emit(
          const AuthState(
            status: AuthStatus.signedIn,
            user: User(id: 'u', email: 'amr@example.com', name: 'عمرو'),
          ),
        );
      addTearDown(auth.close);
      await spark.load();
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: dahabyTheme(Brightness.light),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: MultiBlocProvider(
              providers: [
                BlocProvider.value(value: cubit),
                BlocProvider.value(value: spark),
                BlocProvider.value(value: auth),
              ],
              child: const MarketScreen(),
            ),
          ),
        ),
      );
    }

    testWidgets('shows the board with live prices and moves', (tester) async {
      await pump(
        tester,
        PricesState(snapshot: _snap(), connection: Connection.live),
      );
      expect(find.text('مباشر'), findsOneWidget);
      // 21K sells for 5,442 on the hero card, the ticker and its row.
      expect(find.text('5,442'), findsWidgets);
      expect(find.text('-0.50%'), findsWidgets); // vs yesterday's 5,469.52
      expect(find.text('43,567'), findsWidgets); // gold pound
      expect(find.text('53.60'), findsWidgets); // the dollar
      expect(find.text('دينار كويتي'), findsOneWidget);
      expect(find.text('يورو'), findsNothing);
      expect(find.textContaining('آخر أسعار وصلت'), findsNothing);
      await tester.scrollUntilVisible(
        find.textContaining('Daleelak'),
        200,
        scrollable: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ),
      );
      expect(find.textContaining('Daleelak'), findsOneWidget);
    });

    testWidgets('filters by kind', (tester) async {
      await pump(
        tester,
        PricesState(snapshot: _snap(), connection: Connection.live),
      );
      await tester.tap(find.text('عملات'));
      await tester.pump();
      expect(find.text('دينار كويتي'), findsOneWidget);
      expect(find.text('ذهب عيار 21'), findsNothing);
    });

    testWidgets('marks cached prices as stale', (tester) async {
      await pump(
        tester,
        PricesState(snapshot: _snap(), connection: Connection.offline),
      );
      expect(find.text('مفيش نت'), findsOneWidget);
      expect(find.textContaining('آخر أسعار وصلت'), findsOneWidget);
    });

    testWidgets('shows a retry screen with no data', (tester) async {
      await pump(tester, const PricesState(connection: Connection.offline));
      expect(find.text('حاول تاني'), findsOneWidget);
    });
  });
}
