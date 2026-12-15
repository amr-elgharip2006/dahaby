import 'package:dahaby/logic/auth_cubit.dart';
import 'package:dahaby/router.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('route guard', () {
    test('waits on the splash while the saved sign-in is checked', () {
      expect(guard(AuthStatus.checking, Uri.parse('/')), '/splash');
      expect(guard(AuthStatus.checking, Uri.parse('/splash')), isNull);
    });

    test('a signed-out person cannot open the app', () {
      expect(guard(AuthStatus.signedOut, Uri.parse('/')), '/login');
      expect(guard(AuthStatus.signedOut, Uri.parse('/asset/gold21')), '/login');
      expect(guard(AuthStatus.signedOut, Uri.parse('/settings')), '/login');
      expect(guard(AuthStatus.signedOut, Uri.parse('/login')), isNull);
    });

    test('a signed-in person skips the login page', () {
      expect(guard(AuthStatus.signedIn, Uri.parse('/login')), '/');
      expect(guard(AuthStatus.signedIn, Uri.parse('/splash')), '/');
      expect(guard(AuthStatus.signedIn, Uri.parse('/asset/gold21')), isNull);
    });
  });

  test('a link opened at start-up waits for the sign-in check', () {
    final wait = guard(AuthStatus.checking, Uri.parse('/asset/gold21'))!;
    expect(wait, startsWith('/splash?from='));
    expect(guard(AuthStatus.signedIn, Uri.parse(wait)), '/asset/gold21');
  });

  test('the asset id goes in the address', () {
    expect(AppRoutes.asset('silver999'), '/asset/silver999');
  });
}
