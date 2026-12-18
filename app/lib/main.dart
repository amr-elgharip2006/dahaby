import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:sqflite/sqflite.dart' as sqflite;

import 'data/api.dart';
import 'data/assistant_repository.dart';
import 'data/auth_repository.dart';
import 'data/lang.dart';
import 'data/local_db.dart';
import 'data/portfolio.dart';
import 'data/price_repository.dart';
import 'logic/assistant_cubit.dart';
import 'logic/auth_cubit.dart';
import 'logic/history_cubit.dart';
import 'logic/portfolio_cubit.dart';
import 'logic/prices_cubit.dart';
import 'logic/settings_cubit.dart';
import 'logic/spark_cubit.dart';
import 'ui/app_frame.dart';
import 'ui/assistant_panel.dart';
import 'ui/auth_screen.dart';
import 'ui/home_shell.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  // The sign-in token and the settings belong to this device, so they stay
  // in Hive everywhere.
  final settings = await Hive.openBox<String>(HiveSettingsStore.boxName);
  final auth = await Hive.openBox<String>(HiveTokenStore.boxName);
  final tokens = HiveTokenStore(auth);
  final api = apiDio(tokens);

  // The copy of the server's data: SQLite on the phone, Hive (IndexedDB)
  // in the browser, where SQLite is not available.
  final SnapshotCache snapshot;
  final HoldingsCache holdings;
  PriceArchive? archive;
  ProfileCache? profile;
  final old = await Hive.openBox<String>(HiveHoldingsCache.boxName);
  if (kIsWeb) {
    snapshot = HiveSnapshotCache(
      await Hive.openBox<String>(HiveSnapshotCache.boxName),
    );
    holdings = HiveHoldingsCache(old);
  } else {
    final local = await LocalDb.open(
      sqflite.databaseFactory,
      await sqflite.getDatabasesPath(),
    );
    await local.importHive(old);
    snapshot = local.snapshot;
    holdings = local.holdings;
    archive = local.archive;
    profile = local.profile;
  }

  runApp(
    DahabyApp(
      repository: PriceRepository(cache: snapshot, archive: archive),
      portfolioStore: SyncedPortfolioStore(holdings, api),
      settingsStore: HiveSettingsStore(settings),
      // The agent may call several tools before it answers.
      assistant: AssistantRepository(
        dio: apiDio(tokens, receiveTimeout: const Duration(seconds: 150)),
      ),
      auth: AuthRepository(api, tokens, profile: profile),
    ),
  );
}

class DahabyApp extends StatelessWidget {
  const DahabyApp({
    super.key,
    required this.repository,
    required this.portfolioStore,
    required this.settingsStore,
    required this.assistant,
    required this.auth,
  });

  final PriceRepository repository;
  final PortfolioStore portfolioStore;
  final SettingsStore settingsStore;
  final AssistantRepository assistant;
  final AuthRepository auth;

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: repository),
        RepositoryProvider.value(value: assistant),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => PricesCubit(repository)..start()),
          BlocProvider(create: (_) => SparkCubit(repository)..start()),
          BlocProvider(create: (_) => HistoryCubit(repository)..load()),
          BlocProvider(create: (_) => PortfolioCubit(portfolioStore)),
          BlocProvider(
            create: (context) =>
                AssistantCubit(assistant, context.read<PortfolioCubit>()),
          ),
          BlocProvider(create: (_) => SettingsCubit(settingsStore)),
          BlocProvider(create: (_) => LocaleCubit(settingsStore)),
          BlocProvider(create: (_) => AuthCubit(auth)..start()),
        ],
        child: BlocBuilder<SettingsCubit, ThemeMode>(
          builder: (context, themeMode) => MaterialApp(
            title: 'Dahaby · دهبي',
            debugShowCheckedModeBanner: false,
            scrollBehavior: const AppScrollBehavior(),
            navigatorKey: appNavigatorKey,
            navigatorObservers: [PopupObserver()],
            locale: _syncLang(context.watch<LocaleCubit>().state),
            supportedLocales: const [Locale('ar'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: dahabyTheme(Brightness.light),
            darkTheme: dahabyTheme(Brightness.dark),
            themeMode: themeMode,
            // The assistant floats above every page.
            builder: (context, child) => AppFrame(
              child: Stack(
                children: [
                  child!,
                  if (context.select(
                    (AuthCubit c) => c.state.status == AuthStatus.signedIn,
                  ))
                    const AssistantBubble(),
                ],
              ),
            ),
            home: const AuthGate(),
          ),
        ),
      ),
    );
  }
}

/// Shows the sign-in screen until someone signs in, then the app. Loads that
/// account's portfolio, and clears it and the chat on sign-out.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AuthCubit, AuthState>(
      listenWhen: (a, b) => a.user?.id != b.user?.id,
      listener: (context, state) {
        context.read<PortfolioCubit>().useAccount(state.user?.id);
        if (state.user == null) context.read<AssistantCubit>().clear();
      },
      buildWhen: (a, b) => a.status != b.status,
      builder: (context, state) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 400),
        child: switch (state.status) {
          AuthStatus.checking => const SplashScreen(),
          AuthStatus.signedOut => const AuthScreen(),
          AuthStatus.signedIn => const HomeShell(),
        },
      ),
    );
  }
}

/// Keeps [AppLang] (used by code with no context) on the chosen language.
Locale _syncLang(Locale locale) {
  AppLang.isEnglish = locale.languageCode == 'en';
  return locale;
}
