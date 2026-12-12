import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import 'device_name.dart';

/// Keeps the sign-in token on the device.
abstract class TokenStore {
  String? read();
  Future<void> write(String? token);
}

/// The token in shared_preferences, so the user stays signed in after the
/// app is closed.
class PrefsTokenStore implements TokenStore {
  PrefsTokenStore(this._prefs);

  static const _key = 'auth.token';
  final SharedPreferences _prefs;

  @override
  String? read() => _prefs.getString(_key);

  @override
  Future<void> write(String? token) =>
      token == null ? _prefs.remove(_key) : _prefs.setString(_key, token);
}

class MemoryTokenStore implements TokenStore {
  String? token;
  @override
  String? read() => token;
  @override
  Future<void> write(String? t) async => token = t;
}

/// A client for the Dahaby backend that signs every request with the
/// user's token.
Dio apiDio(
  TokenStore tokens, {
  Duration receiveTimeout = const Duration(seconds: 15),
}) {
  final dio = Dio(
    BaseOptions(
      baseUrl: backendUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: receiveTimeout,
      headers: {if (appKey.isNotEmpty) 'x-app-key': appKey},
    ),
  );
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        final token = tokens.read();
        if (token != null) options.headers['authorization'] = 'Bearer $token';
        final device = currentDeviceName;
        if (device != null) options.headers['x-device'] = device;
        handler.next(options);
      },
    ),
  );
  return dio;
}
