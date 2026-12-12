import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Remembers the user's choices between sessions.
abstract class SettingsStore {
  String? read(String key);
  Future<void> write(String key, String value);
}

/// The theme and language in shared_preferences: still there after the app
/// is closed and opened again.
class PrefsSettingsStore implements SettingsStore {
  PrefsSettingsStore(this._prefs);

  final SharedPreferences _prefs;

  @override
  String? read(String key) => _prefs.getString('settings.$key');

  @override
  Future<void> write(String key, String value) =>
      _prefs.setString('settings.$key', value);
}

/// Light, dark or follow the phone. The app opens in light mode until the
/// user changes it.
class SettingsCubit extends Cubit<ThemeMode> {
  SettingsCubit(this._store) : super(_parse(_store.read(_key)));

  static const _key = 'themeMode';
  final SettingsStore _store;

  static ThemeMode _parse(String? saved) => ThemeMode.values.firstWhere(
    (m) => m.name == saved,
    orElse: () => ThemeMode.light,
  );

  void setMode(ThemeMode mode) {
    _store.write(_key, mode.name);
    emit(mode);
  }

  void toggle() {
    final next = state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    _store.write(_key, next.name);
    emit(next);
  }
}

/// The app's language: Arabic (the default) or English.
class LocaleCubit extends Cubit<Locale> {
  LocaleCubit(this._store)
    : super(Locale(_store.read(_key) == 'en' ? 'en' : 'ar'));

  static const _key = 'locale';
  final SettingsStore _store;

  void set(String languageCode) {
    _store.write(_key, languageCode);
    emit(Locale(languageCode));
  }
}
