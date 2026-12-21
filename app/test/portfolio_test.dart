import 'package:dahaby/data/history_point.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:dahaby/data/assets.dart';
import 'package:dahaby/data/assistant_repository.dart';
import 'package:dahaby/data/portfolio.dart';
import 'package:dahaby/data/price_snapshot.dart';
import 'package:dahaby/logic/portfolio_cubit.dart';
import 'package:dahaby/ui/portfolio_screen.dart';
import 'package:dahaby/logic/prices_cubit.dart';
import 'package:dahaby/data/price_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MemoryStore implements PortfolioStore {
  _MemoryStore([this.saved = const []]);
  List<Holding> saved;
  @override
  List<Holding> read() => saved;
  @override
  Future<void> write(List<Holding> holdings) async => saved = holdings;
}

class _MockRepository extends Mock implements PriceRepository {}

final _snapshot = PriceSnapshot(
  updatedAt: DateTime.utc(2026, 12, 18),
  assets: const {
    'gold21': Quote(buy: 5100, sell: 5000, ref: 4375),
    'USD': Quote(buy: 50.5, sell: 49.5, ref: 50),
    'EUR': Quote(ref: 55),
  },
);

const _gold = Holding(
  id: 'g',
  assetId: 'gold21',
  quantity: 10,
  buyPriceEgp: 4500,
);
const _usd = Holding(id: 'u', assetId: 'USD', quantity: 100);

void main() {
  group('Holding', () {
    test('round-trips through JSON and rejects unknown assets', () {
      final h = Holding(
        id: 'x',
        assetId: 'KWD',
        quantity: 2.5,
        buyPriceEgp: 170,
        boughtOn: DateTime(2026, 3, 9),
        note: 'هدية',
      );
      expect(h.toJson()['boughtOn'], '2026-03-09');
      expect(Holding.fromJson(h.toJson()), h);
      expect(
        Holding.fromJson({'id': 'x', 'assetId': 'BTC', 'quantity': 1}),
        isNull,
      );
      expect(
        Holding.fromJson({'id': 'x', 'assetId': 'USD', 'quantity': 0}),
        isNull,
      );
    });
  });

  group('PortfolioValuation', () {
    test('values gold and currencies; profit only where cost is known', () {
      final v = PortfolioValuation([
        _gold,
        _usd,
        const Holding(id: 'e', assetId: 'EUR', quantity: 10, buyPriceEgp: 60),
      ], _snapshot);
      expect(v.items[0].value, 50000);
      expect(v.items[0].profit, 5000);
      expect(v.items[0].profitPct, closeTo(11.11, 0.01));
      expect(v.items[1].profit, isNull);
      expect(v.items[2].value, 550);
      expect(v.totalValue, 55500);
      expect(v.totalCost, 45600);
      expect(v.totalProfit, 4950);
      expect(v.valueByKind, {AssetKind.gold: 50000, AssetKind.currency: 5500});
      expect(v.hasUnpriced, isFalse);
    });

    test('holdings with no price are left out of the total', () {
      final v = PortfolioValuation([
        _gold,
        const Holding(id: 'k', assetId: 'KWD', quantity: 1),
      ], _snapshot);
      expect(v.totalValue, 50000);
      expect(v.hasUnpriced, isTrue);
      expect(PortfolioValuation([_gold], null).totalValue, 0);
    });
  });

  group('PortfolioCubit', () {
    test('adds, edits and removes, saving every change', () async {
      final store = _MemoryStore();
      final cubit = PortfolioCubit(store);
      await cubit.add(_gold);
      await cubit.replace(_gold.copyWith(quantity: 12));
      expect(store.saved.single.quantity, 12);
      await cubit.remove('g');
      expect(store.saved, isEmpty);
    });

    test('applies confirmed proposals from the assistant', () async {
      final cubit = PortfolioCubit(_MemoryStore([_gold, _usd]));
      final add = Proposal.fromJson({
        'id': 'p1',
        'type': 'add',
        'holding': {
          'assetId': 'SAR',
          'quantity': 500,
          'buyPriceEgp': 14.2,
          'boughtOn': null,
        },
      })!;
      final update = Proposal.fromJson({
        'id': 'p2',
        'type': 'update',
        'holdingId': 'u',
        'changes': {'quantity': 50, 'buyPriceEgp': 48},
      })!;
      final remove = Proposal.fromJson({
        'id': 'p3',
        'type': 'remove',
        'holdingId': 'g',
      })!;

      expect(await cubit.apply(add), isTrue);
      expect(await cubit.apply(update), isTrue);
      expect(await cubit.apply(remove), isTrue);
      expect(cubit.state.map((h) => h.assetId), ['USD', 'SAR']);
      expect(cubit.state.first.quantity, 50);
      expect(cubit.state.first.buyPriceEgp, 48);
      expect(cubit.state.last.id, isNot('new'));
      expect(await cubit.apply(remove), isFalse);
    });
  });

  testWidgets('PortfolioScreen shows the total and each holding', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final prices = PricesCubit(_MockRepository())
      ..emit(PricesState(snapshot: _snapshot));
    final portfolio = PortfolioCubit(_MemoryStore([_gold, _usd]));
    addTearDown(prices.close);
    addTearDown(portfolio.close);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: MultiBlocProvider(
            providers: [
              BlocProvider.value(value: prices),
              BlocProvider.value(value: portfolio),
            ],
            child: const PortfolioScreen(),
          ),
        ),
      ),
    );
    expect(find.text('54,950'), findsOneWidget);
    expect(find.text('مكسبك من الأول'), findsOneWidget);
    expect(find.text('+5,000  +11.11%'), findsOneWidget);
    expect(find.text('ذهب عيار 21'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('دولار أمريكي'), 200);
    expect(find.text('دولار أمريكي'), findsOneWidget);
    expect(find.textContaining('فوق سعر شرائك'), findsWidgets);

    await tester.tap(find.byKey(const Key('add-holding')));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'الكمية'), '3');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(portfolio.state.length, 3);
    expect(portfolio.state.last.assetId, 'gold21');
    expect(portfolio.state.last.quantity, 3);
  });

  testWidgets('the total you paid is split per unit before saving', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final prices = PricesCubit(_MockRepository())
      ..emit(PricesState(snapshot: _snapshot));
    final portfolio = PortfolioCubit(_MemoryStore(const []));
    addTearDown(prices.close);
    addTearDown(portfolio.close);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: MultiBlocProvider(
            providers: [
              BlocProvider.value(value: prices),
              BlocProvider.value(value: portfolio),
            ],
            child: const PortfolioScreen(),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('add-holding')).first);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'الكمية'), '100');
    await tester.enterText(find.byKey(const Key('buy-price')), '1000');
    await tester.pump();
    expect(find.byKey(const Key('cost-preview')), findsOneWidget);
    expect(find.textContaining('الإجمالي 1,000'), findsOneWidget);
    await tester.ensureVisible(find.text('حفظ'));
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(portfolio.state.single.quantity, 100);
    expect(portfolio.state.single.buyPriceEgp, 10);
  });

  test('closestPoint picks the nearest saved price to the day', () {
    final points = [
      HistoryPoint(date: DateTime(2026, 12, 1), buy: 55),
      HistoryPoint(date: DateTime(2026, 12, 8), buy: 57),
      HistoryPoint(date: DateTime(2026, 12, 15), ref: 58),
    ];
    expect(closestPoint(points, DateTime(2026, 12, 7))?.buy, 57);
    expect(closestPoint(points, DateTime(2026, 12, 14))?.value, 58);
    expect(closestPoint(points, DateTime(2025, 1, 1)), isNull);
  });
}
