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
    redirect: (context, state) => guard(auth.state.status, state.uri),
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
/// let them through. A link opened before the saved sign-in is checked
/// (`/asset/gold21`) waits on the splash and opens once the check is done.
String? guard(AuthStatus status, Uri uri) {
  final location = uri.path;
  final from = uri.queryParameters['from'];
  switch (status) {
    case AuthStatus.checking:
      if (location == AppRoutes.splash) return null;
      if (location == AppRoutes.home) return AppRoutes.splash;
      return Uri(
        path: AppRoutes.splash,
        queryParameters: {'from': '$uri'},
      ).toString();
    case AuthStatus.signedOut:
      return location == AppRoutes.login ? null : AppRoutes.login;
    case AuthStatus.signedIn:
      if (location == AppRoutes.splash) return from ?? AppRoutes.home;
      if (location == AppRoutes.login) return AppRoutes.home;
      return null;
  }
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
