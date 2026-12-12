import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'data/price_repository.dart';
import 'logic/auth_cubit.dart';
import 'logic/history_cubit.dart';
import 'ui/asset_screen.dart';
import 'ui/assistant_panel.dart';
import 'ui/auth_screen.dart';
import 'ui/home_shell.dart';
import 'ui/settings_screen.dart';

/// The app's pages and their addresses:
///
/// - `/splash`      while the saved sign-in is being checked
/// - `/login`       sign in or create an account
/// - `/`            the five tabs (market, chart, converter, portfolio,
///                  calculator)
/// - `/asset/:id`   one asset's page; the id comes in the address
/// - `/settings`    the account, the look and the language
///
/// The guard ([redirect]) keeps signed-out people on `/login`, and sends a
/// signed-in person who lands on `/login` or `/splash` to the tabs.
abstract final class AppRoutes {
  static const splash = '/splash';
  static const login = '/login';
  static const home = '/';
  static const settings = '/settings';
  static String asset(String id) => '/asset/$id';
}

GoRouter buildRouter(AuthCubit auth) {
  return GoRouter(
    navigatorKey: appNavigatorKey,
    initialLocation: AppRoutes.splash,
    observers: [PopupObserver()],
    // Runs the guard again every time the sign-in state changes.
    refreshListenable: _StreamListenable(auth.stream),
    redirect: (context, state) =>
        guard(auth.state.status, state.matchedLocation),
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const AuthScreen(),
      ),
      GoRoute(
        path: AppRoutes.home,
        builder: (context, state) => const HomeShell(),
      ),
      assetRoute(),
      GoRoute(
        path: AppRoutes.settings,
        pageBuilder: (context, state) =>
            const CupertinoPage(child: SettingsScreen()),
      ),
    ],
  );
}

/// Where a person may go, given whether they are signed in. Returns null to
/// let them through.
String? guard(AuthStatus status, String location) {
  final onAuthPage =
      location == AppRoutes.login || location == AppRoutes.splash;
  return switch (status) {
    AuthStatus.checking =>
      location == AppRoutes.splash ? null : AppRoutes.splash,
    AuthStatus.signedOut =>
      location == AppRoutes.login ? null : AppRoutes.login,
    AuthStatus.signedIn => onAuthPage ? AppRoutes.home : null,
  };
}

/// `/asset/:id`: reads the asset id from the address and opens its page with
/// its own chart data.
GoRoute assetRoute() => GoRoute(
  path: '/asset/:id',
  pageBuilder: (context, state) {
    final id = state.pathParameters['id']!;
    return CupertinoPage(
      key: state.pageKey,
      child: BlocProvider(
        create: (_) =>
            HistoryCubit(context.read<PriceRepository>(), assetId: id)..load(),
        child: AssetScreen(assetId: id),
      ),
    );
  },
);

/// Lets go_router listen to a Cubit's stream.
class _StreamListenable extends ChangeNotifier {
  _StreamListenable(Stream<dynamic> stream) {
    _sub = stream.listen((_) => notifyListeners());
  }

  late final StreamSubscription<dynamic> _sub;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
