import 'package:dio/dio.dart';
import 'package:hive/hive.dart';

import '../config.dart';
import 'device_name.dart';

/// Keeps the sign-in token on the device.
abstract class TokenStore {
  String? read();
  Future<void> write(String? token);
}

class HiveTokenStore implements TokenStore {
  HiveTokenStore(this._box);

  static const boxName = 'auth';
  static const _key = 'token';
  final Box<String> _box;

  @override
  String? read() => _box.get(_key);

  @override
  Future<void> write(String? token) =>
      token == null ? _box.delete(_key) : _box.put(_key, token);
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
