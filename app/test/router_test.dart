import 'package:dahaby/logic/auth_cubit.dart';
import 'package:dahaby/router.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('route guard', () {
    test('waits on the splash while the saved sign-in is checked', () {
      expect(guard(AuthStatus.checking, '/'), '/splash');
      expect(guard(AuthStatus.checking, '/splash'), isNull);
    });

    test('a signed-out person cannot open the app', () {
      expect(guard(AuthStatus.signedOut, '/'), '/login');
      expect(guard(AuthStatus.signedOut, '/asset/gold21'), '/login');
      expect(guard(AuthStatus.signedOut, '/settings'), '/login');
      expect(guard(AuthStatus.signedOut, '/login'), isNull);
    });

    test('a signed-in person skips the login page', () {
      expect(guard(AuthStatus.signedIn, '/login'), '/');
      expect(guard(AuthStatus.signedIn, '/splash'), '/');
      expect(guard(AuthStatus.signedIn, '/asset/gold21'), isNull);
    });
  });

  test('the asset id goes in the address', () {
    expect(AppRoutes.asset('silver999'), '/asset/silver999');
  });
}
