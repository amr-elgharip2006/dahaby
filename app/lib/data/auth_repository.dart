import 'package:dio/dio.dart';
import 'package:equatable/equatable.dart';

import 'api.dart';

/// The signed-in person.
class User extends Equatable {
  const User({
    required this.id,
    required this.email,
    required this.name,
    this.isAdmin = false,
  });

  final String id;
  final String email;
  final String name;
  final bool isAdmin;

  static User? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'], email = json['email'], name = json['name'];
    if (id is! String || email is! String || name is! String) return null;
    return User(
      id: id,
      email: email,
      name: name,
      isAdmin: json['isAdmin'] == true,
    );
  }

  @override
  List<Object?> get props => [id, email, name, isAdmin];
}

/// A refused sign-in or sign-up, with the message to show.
class AuthException implements Exception {
  const AuthException(this.message);
  final String message;

  @override
  String toString() => 'AuthException: $message';
}

/// Sign-up, sign-in and sign-out against the Dahaby backend.
class AuthRepository {
  AuthRepository(this._dio, this._tokens);

  final Dio _dio;
  final TokenStore _tokens;

  bool get hasToken => _tokens.read() != null;

  Future<User> register({
    required String name,
    required String email,
    required String password,
  }) => _signIn('/auth/register', {
    'name': name,
    'email': email,
    'password': password,
  });

  Future<User> login({required String email, required String password}) =>
      _signIn('/auth/login', {'email': email, 'password': password});

  /// The user for the saved token. Null when the token is no longer valid;
  /// throws [AuthException] when the server cannot be reached.
  Future<User?> current() async {
    if (!hasToken) return null;
    try {
      final res = await _dio.get<Map<String, dynamic>>('/me');
      return User.fromJson(res.data?['user']);
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        await _tokens.write(null);
        return null;
      }
      throw AuthException(_messageFor(e));
    }
  }

  Future<void> logout() async {
    try {
      await _dio.post<void>('/auth/logout');
    } catch (_) {
      // Signing out on the device is what matters.
    }
    await _tokens.write(null);
  }

  Future<void> deleteAccount() async {
    try {
      await _dio.delete<void>('/me');
    } on DioException catch (e) {
      throw AuthException(_messageFor(e));
    }
    await _tokens.write(null);
  }

  Future<User> _signIn(String path, Map<String, String> body) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(path, data: body);
      final token = res.data?['token'];
      final user = User.fromJson(res.data?['user']);
      if (token is! String || user == null) {
        throw const AuthException('رد غير متوقع من السيرفر.');
      }
      await _tokens.write(token);
      return user;
    } on DioException catch (e) {
      throw AuthException(_messageFor(e));
    }
  }

  static String _messageFor(DioException e) {
    final data = e.response?.data;
    final code = data is Map ? data['code'] : null;
    return switch (code) {
      'email_taken' => 'فيه حساب بالإيميل ده. جرّب تسجل دخول.',
      'bad_email' => 'الإيميل مش مظبوط.',
      'weak_password' => 'الباسورد لازم يكون 8 حروف أو أكتر.',
      'bad_name' => 'اكتب اسمك.',
      'bad_credentials' => 'الإيميل أو الباسورد غلط.',
      'disabled' => 'الحساب ده موقوف. كلم الدعم.',
      'too_many' => 'محاولات كتير. استنى ربع ساعة وجرب تاني.',
      _ when e.response == null => 'مش قادرين نوصل للسيرفر. اتأكد من الإنترنت.',
      _ => 'حصلت مشكلة (${e.response?.statusCode}). جرب تاني.',
    };
  }
}
