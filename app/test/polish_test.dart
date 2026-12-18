import 'package:dahaby/data/history_point.dart';
import 'package:dahaby/data/price_repository.dart';
import 'package:dahaby/logic/history_cubit.dart';
import 'package:dahaby/ui/l10n.dart';
import 'package:dahaby/ui/market_history.dart';
import 'package:dahaby/ui/theme.dart';
import 'package:dahaby/ui/user_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockRepository extends Mock implements PriceRepository {}

Widget _app(Locale locale, Widget child) => MaterialApp(
  locale: locale,
  supportedLocales: const [Locale('ar'), Locale('en')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  theme: dahabyTheme(Brightness.light),
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  testWidgets('strings follow the chosen language', (tester) async {
    String? seen;
    final probe = Builder(
      builder: (context) {
        seen = context.t('السوق', 'Market');
        return Text(context.assetName('gold21'));
      },
    );
    await tester.pumpWidget(_app(const Locale('ar'), probe));
    expect(seen, 'السوق');
    expect(find.text('ذهب عيار 21'), findsOneWidget);

    await tester.pumpWidget(_app(const Locale('en'), probe));
    await tester.pump();
    expect(seen, 'Market');
    expect(find.text('Gold 21K'), findsOneWidget);
  });

  testWidgets('the pound timeline compares 2016 with today', (tester) async {
    await tester.pumpWidget(
      _app(const Locale('en'), const PoundHistoryCard(today: 50)),
    );
    expect(find.text('The pound through the years'), findsOneWidget);
    expect(find.text('The March 2024 float'), findsOneWidget);
    // 1000 pounds bought 113 dollars before the first float, 20 at 50.
    expect(find.textContaining('113 dollars'), findsOneWidget);
    expect(find.textContaining('buys 20 today'), findsOneWidget);
    expect(poundEvents.last.changePct, closeTo(60.2, 0.1));
  });

  test('every user gets a stable cartoon', () {
    expect(defaultCartoon('user-1'), defaultCartoon('user-1'));
    for (final id in ['a', 'b', 'sara', '42', '']) {
      expect(defaultCartoon(id), inInclusiveRange(0, cartoonCount - 1));
    }
  });

  test('a new man or woman gets a face that fits', () {
    for (final id in ['a', 'b', 'sara', '42', '']) {
      expect(defaultCartoon(id, 'f'), 19);
      expect(defaultCartoon(id, 'm'), 18);
    }
    expect({...maleCartoons, ...femaleCartoons}.length, cartoonCount);
    expect(cartoonsFor('f').take(femaleCartoons.length), femaleCartoons);
  });

  testWidgets('all cartoons draw', (tester) async {
    await tester.pumpWidget(
      _app(
        const Locale('ar'),
        Wrap(
          children: [
            for (var i = 0; i < cartoonCount; i++)
              CartoonAvatar(index: i, size: 48),
          ],
        ),
      ),
    );
    expect(find.byType(CartoonAvatar), findsNWidgets(cartoonCount));
    expect(tester.takeException(), isNull);
  });

  test('long ranges come from the weekly series', () async {
    final repo = _MockRepository();
    final weeks = [
      for (var i = 0; i < 60; i++)
        HistoryPoint(
          date: DateTime.utc(2024, 3, 2).add(Duration(days: 7 * i)),
          ref: 49.0 + i / 10,
        ),
    ];
    when(() => repo.longHistory('USD')).thenAnswer((_) async => weeks);
    final cubit = HistoryCubit(repo, assetId: 'USD');
    addTearDown(cubit.close);

    await cubit.load(days: HistoryCubit.allTime);
    expect(cubit.state.points, weeks);

    await cubit.load(days: 90);
    // The last 90 days of weekly points: 13 weeks and the last one.
    expect(cubit.state.points.length, 13);
    expect(cubit.state.points.last, weeks.last);
    verifyNever(() => repo.history(any(), days: any(named: 'days')));
  });
}
