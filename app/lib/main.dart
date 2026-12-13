import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' as sqflite;

import 'data/api.dart';
import 'data/device_name.dart';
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
import 'router.dart';
import 'ui/app_frame.dart';
import 'ui/assistant_panel.dart';
import 'ui/l10n.dart';
import 'ui/logo.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final results = await Future.wait([
    SharedPreferences.getInstance(),
    loadDeviceName(),
  ]);
  // The sign-in token, the theme and the language are saved with
  // shared_preferences, so they are still there after the app is closed.
  final prefs = results.first as SharedPreferences;
  final tokens = PrefsTokenStore(prefs);
  final api = apiDio(tokens);

  // The copy of the server's data: SQLite on the phone; shared_preferences
  // in the browser, where SQLite is not available.
  final SnapshotCache snapshot;
  final HoldingsCache holdings;
  PriceArchive? archive;
  ProfileCache? profile;
  if (kIsWeb) {
    snapshot = PrefsSnapshotCache(prefs);
    holdings = PrefsHoldingsCache(prefs);
  } else {
    final local = await LocalDb.open(
      sqflite.databaseFactory,
      await sqflite.getDatabasesPath(),
    );
    snapshot = local.snapshot;
    holdings = local.holdings;
    archive = local.archive;
    profile = local.profile;
  }

  runApp(
    DahabyApp(
      repository: PriceRepository(cache: snapshot, archive: archive),
      portfolioStore: SyncedPortfolioStore(holdings, api),
      settingsStore: PrefsSettingsStore(prefs),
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
            create: (_) => AuthCubit(auth, onSigningOut: push.disable)..start(),
          ),
        ],
        child: const _RoutedApp(),
      ),
    );
  }
}

/// The app itself, with go_router. The router is made once, from the
/// [AuthCubit], so its guard can check the sign-in.
class _RoutedApp extends StatefulWidget {
  const _RoutedApp({super.key});

  @override
  State<_RoutedApp> createState() => _RoutedAppState();
}

class _RoutedAppState extends State<_RoutedApp> {
  late final GoRouter _router = buildRouter(context.read<AuthCubit>());

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = context.watch<SettingsCubit>().state;
    return MaterialApp.router(
      title: 'Dahaby · دهبي',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const AppScrollBehavior(),
      routerConfig: _router,
      locale: _syncLang(context.watch<LocaleCubit>().state),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: dahabyTheme(Brightness.light),
      darkTheme: dahabyTheme(Brightness.dark),
      themeMode: themeMode,
      // The assistant floats above every page.
      builder: (context, child) => AccountWatcher(
        child: PushOpener(
          router: _router,
          child: AppFrame(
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
        ),
      ),
    );
  }
}

/// Loads the signed-in account's portfolio, and clears it and the chat on
/// sign-out. Which page shows is go_router's job (see `router.dart`).
class AccountWatcher extends StatelessWidget {
  const AccountWatcher({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return BlocListener<AuthCubit, AuthState>(
      listenWhen: (a, b) => a.user?.id != b.user?.id,
      listener: (context, state) {
        context.read<PortfolioCubit>().useAccount(state.user?.id);
        if (state.user == null) context.read<AssistantCubit>().clear();
        if (state.user != null) {
          context.read<PushRepository>().enable(context.isEn ? 'en' : 'ar');
        }
      },
      child: child,
    );
  }
}

/// Shows notifications that arrive while the app is open, and opens the
/// asset a tapped price-alert notification was about.
class PushOpener extends StatefulWidget {
  const PushOpener({super.key, required this.router, required this.child});

  final GoRouter router;
  final Widget child;

  @override
  State<PushOpener> createState() => _PushOpenerState();
}

class _PushOpenerState extends State<PushOpener> {
  StreamSubscription<PushNote>? _sub;
  StreamSubscription<PushNote>? _received;
  OverlayEntry? _banner;
  Timer? _bannerTimer;

  @override
  void initState() {
    super.initState();
    final push = context.read<PushRepository>();
    _sub = push.opened.listen(_open);
    _received = push.received.listen(_show);
    push.initial().then((note) {
      // Let sign-in finish before opening a page over it.
      if (note != null) {
        Future.delayed(const Duration(seconds: 1), () => _open(note));
      }
    });
  }

  void _open(PushNote note) {
    final asset = note.asset;
    if (asset == null) return;
    if (context.read<AuthCubit>().state.status != AuthStatus.signedIn) return;
    widget.router.push(AppRoutes.asset(asset));
  }

  /// A banner at the top for a few seconds, like the system's own.
  void _show(PushNote note) {
    final overlay = appNavigatorKey.currentState?.overlay;
    if (overlay == null || (note.title ?? note.body ?? '').isEmpty) return;
    _hide();
    _banner = OverlayEntry(
      builder: (context) => _PushBanner(
        note: note,
        onTap: () {
          _hide();
          _open(note);
        },
        onDismiss: _hide,
      ),
    );
    overlay.insert(_banner!);
    _bannerTimer = Timer(const Duration(seconds: 6), _hide);
  }

  void _hide() {
    _bannerTimer?.cancel();
    _banner?.remove();
    _banner = null;
  }

  @override
  void dispose() {
    _sub?.cancel();
    _received?.cancel();
    _hide();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _PushBanner extends StatelessWidget {
  const _PushBanner({
    super.key,
    required this.note,
    required this.onTap,
    required this.onDismiss,
  });

  final PushNote note;
  final VoidCallback onTap;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Dismissible(
            key: const ValueKey('push-banner'),
            direction: DismissDirection.up,
            onDismissed: (_) => onDismiss(),
            child: Material(
              elevation: 8,
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      const DahabyLogo(size: 36),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (note.title != null)
                              Text(
                                note.title!,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            if (note.body != null)
                              Text(
                                note.body!,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Keeps [AppLang] (used by code with no context) on the chosen language.
Locale _syncLang(Locale locale) {
  AppLang.isEnglish = locale.languageCode == 'en';
  return locale;
}
