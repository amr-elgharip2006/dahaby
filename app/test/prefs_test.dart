import 'package:dahaby/data/api.dart';
import 'package:dahaby/logic/settings_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the theme and language are still there after a restart', () async {
    final before = PrefsSettingsStore(await SharedPreferences.getInstance());
    SettingsCubit(before).setMode(ThemeMode.dark);
    LocaleCubit(before).set('en');

    // A new store reads what the last one saved, like a reopened app.
    final after = PrefsSettingsStore(await SharedPreferences.getInstance());
    expect(SettingsCubit(after).state, ThemeMode.dark);
    expect(LocaleCubit(after).state, const Locale('en'));
  });

  test('the sign-in token is saved and cleared', () async {
    final tokens = PrefsTokenStore(await SharedPreferences.getInstance());
    expect(tokens.read(), isNull);
    await tokens.write('abc');
    expect(
      PrefsTokenStore(await SharedPreferences.getInstance()).read(),
      'abc',
    );
    await tokens.write(null);
    expect(tokens.read(), isNull);
  });
}
