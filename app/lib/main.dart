import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'data/assistant_repository.dart';
import 'data/portfolio.dart';
import 'data/price_repository.dart';
import 'logic/assistant_cubit.dart';
import 'logic/portfolio_cubit.dart';
import 'logic/prices_cubit.dart';
import 'ui/home_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  final prices = await Hive.openBox<String>(HiveSnapshotCache.boxName);
  final portfolio = await Hive.openBox<String>(HivePortfolioStore.boxName);
  runApp(
    DahabyApp(
      repository: PriceRepository(cache: HiveSnapshotCache(prices)),
      portfolioStore: HivePortfolioStore(portfolio),
      assistant: AssistantRepository(),
    ),
  );
}

class DahabyApp extends StatelessWidget {
  const DahabyApp({
    super.key,
    required this.repository,
    required this.portfolioStore,
    required this.assistant,
  });

  final PriceRepository repository;
  final PortfolioStore portfolioStore;
  final AssistantRepository assistant;

  static const _gold = Color(0xFFB8860B);

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => PricesCubit(repository)..start()),
        BlocProvider(create: (_) => PortfolioCubit(portfolioStore)),
        BlocProvider(
          create: (context) =>
              AssistantCubit(assistant, context.read<PortfolioCubit>()),
        ),
      ],
      child: MaterialApp(
        title: 'دهبي',
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: _gold),
          cardTheme: const CardThemeData(margin: EdgeInsets.zero),
        ),
        darkTheme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: _gold,
            brightness: Brightness.dark,
          ),
          cardTheme: const CardThemeData(margin: EdgeInsets.zero),
        ),
        home: const HomeShell(),
      ),
    );
  }
}
