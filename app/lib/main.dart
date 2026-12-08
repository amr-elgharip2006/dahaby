import 'dart:async';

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
import 'data/push_repository.dart';
import 'logic/assistant_cubit.dart';
import 'logic/auth_cubit.dart';
import 'logic/history_cubit.dart';
import 'logic/portfolio_cubit.dart';
import 'logic/prices_cubit.dart';
import 'logic/settings_cubit.dart';
import 'logic/spark_cubit.dart';
import 'ui/app_frame.dart';
import 'ui/asset_screen.dart';
import 'ui/assistant_panel.dart';
import 'ui/auth_screen.dart';
import 'ui/home_shell.dart';
import 'ui/l10n.dart';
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
      // Notifications go through Wasla (Firebase on Google phones). The
      // browser version has none.
      push: PushRepository(api, kIsWeb ? null : WaslaChannel()),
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
    required this.push,
  });

  final PriceRepository repository;
  final PortfolioStore portfolioStore;
  final SettingsStore settingsStore;
  final AssistantRepository assistant;
  final AuthRepository auth;
  final PushRepository push;

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: repository),
        RepositoryProvider.value(value: assistant),
        RepositoryProvider.value(value: push),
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
          BlocProvider(
            create: (_) =>
                AuthCubit(auth, onSigningOut: push.disable)..start(),
          ),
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
            home: const PushOpener(child: AuthGate()),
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
        if (state.user != null) {
          context.read<PushRepository>().enable(context.isEn ? 'en' : 'ar');
        }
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

/// Opens the asset a tapped price-alert notification was about.
class PushOpener extends StatefulWidget {
  const PushOpener({super.key, required this.child});

  final Widget child;

  @override
  State<PushOpener> createState() => _PushOpenerState();
}

class _PushOpenerState extends State<PushOpener> {
  StreamSubscription<PushNote>? _sub;

  @override
  void initState() {
    super.initState();
    final push = context.read<PushRepository>();
    _sub = push.opened.listen(_open);
    push.initial().then((note) {
      // Let sign-in finish before opening a page over it.
      if (note != null) Future.delayed(const Duration(seconds: 1), () => _open(note));
    });
  }

  void _open(PushNote note) {
    final asset = note.asset;
    final nav = appNavigatorKey.currentState;
    if (asset == null || nav == null) return;
    if (context.read<AuthCubit>().state.status != AuthStatus.signedIn) return;
    nav.push(MaterialPageRoute<void>(builder: (_) => AssetScreen(assetId: asset)));
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Keeps [AppLang] (used by code with no context) on the chosen language.
Locale _syncLang(Locale locale) {
  AppLang.isEnglish = locale.languageCode == 'en';
  return locale;
}
