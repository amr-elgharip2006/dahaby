import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:dahaby/data/assistant_repository.dart';
import 'package:dahaby/data/history_point.dart';
import 'package:dahaby/data/portfolio.dart';
import 'package:dahaby/data/price_repository.dart';
import 'package:dahaby/data/price_snapshot.dart';
import 'package:dahaby/logic/assistant_cubit.dart';
import 'package:dahaby/logic/history_cubit.dart';
import 'package:dahaby/logic/portfolio_cubit.dart';
import 'package:dahaby/logic/prices_cubit.dart';
import 'package:dahaby/logic/spark_cubit.dart';
import 'package:dahaby/router.dart';
import 'package:dahaby/ui/asset_screen.dart';
import 'package:dahaby/ui/assistant_panel.dart';
import 'package:dahaby/ui/calculator_screen.dart';
import 'package:dahaby/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

class _MockRepository extends Mock implements PriceRepository {}

class _MemoryStore implements PortfolioStore {
  List<Holding> saved = [];
  @override
  List<Holding> read() => saved;
  @override
  Future<void> write(List<Holding> holdings) async => saved = holdings;
}

final _snapshot = PriceSnapshot(
  updatedAt: DateTime.utc(2026, 12, 18),
  assets: const {
    'gold21': Quote(buy: 5100, sell: 5000, ref: 4375, prev: 4950),
    'USD': Quote(buy: 50.5, sell: 49.5, ref: 50, prev: 49.5),
  },
);

/// Market boards animate forever; tests ask for no animations.
void _noAnimations(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

void main() {
  group('calculator', () {
    test('reads Arabic digits and commas', () {
      expect(parseNumber('١٢٫٥'), 12.5);
      expect(parseNumber('1,250'), 1250);
      expect(parseNumber('abc'), isNull);
    });

    test('values a quantity at sell, buy plus fee, and reference', () {
      final r = CalcResult.compute(
        mode: CalcMode.quantity,
        input: 2,
        quote: _snapshot.quote('gold21'),
        fee: 100,
      );
      expect(r.sellTotal, 10000);
      expect(r.buyTotal, 10400);
      expect(r.refTotal, 8750);
    });

    test('turns money into units at the buy price plus fee', () {
      final r = CalcResult.compute(
        mode: CalcMode.money,
        input: 10400,
        quote: _snapshot.quote('gold21'),
        fee: 100,
      );
      expect(r.units, 2);
      expect(
        CalcResult.compute(mode: CalcMode.money, input: 1, quote: null).units,
        isNull,
      );
    });

    testWidgets('updates the totals as the user types', (tester) async {
      final prices = PricesCubit(_MockRepository())
        ..emit(PricesState(snapshot: _snapshot));
      addTearDown(prices.close);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: dahabyTheme(Brightness.light),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: BlocProvider.value(
              value: prices,
              child: const CalculatorScreen(),
            ),
          ),
        ),
      );
      expect(find.text('5,000.00'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'الكمية'), '3');
      await tester.pump();
      expect(find.text('15,000.00'), findsOneWidget);
      expect(find.text('15,300.00'), findsOneWidget);
    });
  });

  group('SparkCubit', () {
    test('keeps the last series when a refresh fails', () async {
      final repo = _MockRepository();
      final cubit = SparkCubit(repo);
      addTearDown(cubit.close);
      when(() => repo.spark()).thenAnswer(
        (_) async => {
          'USD': [49.0, 49.5],
        },
      );
      await cubit.load();
      when(() => repo.spark()).thenThrow(Exception('down'));
      await cubit.load();
      expect(cubit.state['USD'], [49.0, 49.5]);
    });
  });

  testWidgets('an asset page shows bid, ask and the chart', (tester) async {
    _noAnimations(tester);
    final repo = _MockRepository();
    when(() => repo.history('gold21', days: 30)).thenAnswer(
      (_) async => [
        HistoryPoint(date: DateTime.utc(2026, 12, 16), sell: 4900),
        HistoryPoint(date: DateTime.utc(2026, 12, 17), sell: 4950),
        HistoryPoint(date: DateTime.utc(2026, 12, 18), sell: 5000),
      ],
    );
    final prices = PricesCubit(repo)..emit(PricesState(snapshot: _snapshot));
    addTearDown(prices.close);
    await tester.pumpWidget(
      RepositoryProvider<PriceRepository>.value(
        value: repo,
        child: BlocProvider.value(
          value: prices,
          child: MaterialApp.router(
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: dahabyTheme(Brightness.light),
            routerConfig: GoRouter(
              routes: [
                GoRoute(
                  path: '/',
                  builder: (context, state) => Scaffold(
                    body: TextButton(
                      onPressed: () => openAsset(context, 'gold21'),
                      child: const Text('افتح'),
                    ),
                  ),
                ),
                assetRoute(),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();
    expect(find.text('5,100'), findsOneWidget); // you pay
    expect(find.text('100.00'), findsOneWidget); // spread
    expect(find.text('أعلى سعر'), findsOneWidget);
    // Over the period: 4,900 -> 5,000.
    expect(find.textContaining('+2.04%'), findsOneWidget);
  });

  testWidgets('the floating assistant opens the chat from any page', (
    tester,
  ) async {
    _noAnimations(tester);
    final portfolio = PortfolioCubit(_MemoryStore());
    final assistant = AssistantCubit(AssistantRepository(), portfolio);
    final history = HistoryCubit(_MockRepository());
    addTearDown(portfolio.close);
    addTearDown(assistant.close);
    addTearDown(history.close);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider.value(value: portfolio),
          BlocProvider.value(value: assistant),
        ],
        child: MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: dahabyTheme(Brightness.light),
          navigatorKey: appNavigatorKey,
          navigatorObservers: [PopupObserver()],
          builder: (context, child) =>
              Stack(children: [child!, const AssistantBubble()]),
          home: const Scaffold(body: Text('صفحة')),
        ),
      ),
    );
    expect(find.byKey(const Key('assistant-bubble')), findsOneWidget);
    await tester.tap(find.byKey(const Key('assistant-bubble')));
    await tester.pumpAndSettle();
    expect(find.textContaining('أنا ليلى'), findsOneWidget);
    expect(AssistantLauncher.isOpen.value, isTrue);

    // The button steps aside while a sheet is open.
    final scale = find.ancestor(
      of: find.byKey(const Key('assistant-bubble')),
      matching: find.byType(AnimatedScale),
    );
    expect(tester.widget<AnimatedScale>(scale).scale, 0);

    await tester.tap(find.byTooltip('اقفل'));
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedScale>(scale).scale, 1);
    expect(find.textContaining('أنا ليلى'), findsNothing);
    expect(AssistantLauncher.isOpen.value, isFalse);
  });
}
