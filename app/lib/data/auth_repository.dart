import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:equatable/equatable.dart';

import 'api.dart';
import 'lang.dart';

class User extends Equatable {
  const User({
    required this.id,
    required this.email,
    required this.name,
    this.isAdmin = false,
    this.avatar,
    this.photo,
    this.gender,
  });

  final String id;
  final String email;
  final String name;
  final bool isAdmin;

  final String? avatar;

  final String? gender;

  final Uint8List? photo;

  static User? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'], email = json['email'], name = json['name'];
    if (id is! String || email is! String || name is! String) return null;
    final avatar = json['avatar'], photo = json['photo'];
    final gender = json['gender'];
    Uint8List? bytes;
    if (photo is String && photo.isNotEmpty) {
      try {
        bytes = base64Decode(photo);
      } on FormatException {
        bytes = null;
      }
    }
    return User(
      id: id,
      email: email,
      name: name,
      isAdmin: json['isAdmin'] == true,
      avatar: avatar is String ? avatar : null,
      photo: bytes,
      gender: gender == 'm' || gender == 'f' ? gender as String : null,
    );
  }

  @override
  List<Object?> get props => [id, email, name, isAdmin, avatar, photo, gender];
}

class AuthException implements Exception {
  const AuthException(this.message);
  final String message;

  @override
  String toString() => 'AuthException: $message';
}

abstract class ProfileCache {
  User? read();
  Future<void> write(User? user);
}

class AuthRepository {
  AuthRepository(this._dio, this._tokens, {this.profile});

  final Dio _dio;
  final TokenStore _tokens;

  final ProfileCache? profile;

  Future<User> _keep(User user) async {
    await profile?.write(user);
    return user;
  }

  bool get hasToken => _tokens.read() != null;

  Future<User> register({
    required String name,
    required String email,
    required String password,
    String? gender,
  }) => _signIn('/auth/register', {
    'name': name,
    'email': email,
    'password': password,
    'gender': ?gender,
  });

  Future<User> login({required String email, required String password}) =>
      _signIn('/auth/login', {'email': email, 'password': password});

  Future<User?> current() async {
    if (!hasToken) return null;
    try {
      final res = await _dio.get<Map<String, dynamic>>('/me');
      final user = User.fromJson(res.data?['user']);
      if (user != null) await _keep(user);
      return user;
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        await _tokens.write(null);
        await profile?.write(null);
        return null;
      }
      final saved = e.response == null ? profile?.read() : null;
      if (saved != null) return saved;
      throw AuthException(_messageFor(e));
    }
  }

  Future<void> logout() async {
    try {
      await _dio.post<void>('/auth/logout');
    } catch (_) {}
    await _tokens.write(null);
    await profile?.write(null);
  }

  Future<User> rename(String name) => _profile('PATCH', '/me', {'name': name});

  Future<User> setGender(String gender) =>
      _profile('PATCH', '/me', {'gender': gender});

  Future<User> setAvatar(String avatar) =>
      _profile('PATCH', '/me', {'avatar': avatar});

  Future<User> setPhoto(Uint8List bytes) =>
      _profile('PUT', '/me/photo', {'data': base64Encode(bytes)});

  Future<User> removePhoto() => _profile('DELETE', '/me/photo', null);

  Future<User> _profile(String method, String path, Object? data) async {
    try {
      final res = await _dio.request<Map<String, dynamic>>(
        path,
        data: data,
        options: Options(method: method),
      );
      final user = User.fromJson(res.data?['user']);
      if (user == null) {
        throw AuthException(
          AppLang.t(
            'رد غير متوقع من السيرفر.',
            'Unexpected reply from the server.',
          ),
        );
      }
      return await _keep(user);
    } on DioException catch (e) {
      throw AuthException(_messageFor(e));
    }
  }

  Future<void> changePassword(String current, String next) async {
    try {
      await _dio.post<void>(
        '/me/password',
        data: {'current': current, 'next': next},
      );
    } on DioException catch (e) {
      throw AuthException(_messageFor(e));
    }
  }

  Future<void> deleteAccount() async {
    try {
      await _dio.delete<void>('/me');
    } on DioException catch (e) {
      throw AuthException(_messageFor(e));
    }
    await _tokens.write(null);
    await profile?.write(null);
  }

  Future<User> _signIn(String path, Map<String, String> body) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(path, data: body);
      final token = res.data?['token'];
      final user = User.fromJson(res.data?['user']);
      if (token is! String || user == null) {
        throw AuthException(
          AppLang.t(
            'رد غير متوقع من السيرفر.',
            'Unexpected reply from the server.',
          ),
        );
      }
      await _tokens.write(token);
      return await _keep(user);
    } on DioException catch (e) {
      throw AuthException(_messageFor(e));
    }
  }

  static String _messageFor(DioException e) {
    final data = e.response?.data;
    final code = data is Map ? data['code'] : null;
    return switch (code) {
      'email_taken' => AppLang.t(
        'فيه حساب بالإيميل ده. جرّب تسجل دخول.',
        'An account with this email exists. Try signing in.',
      ),
      'bad_email' => AppLang.t('الإيميل مش مظبوط.', 'This email is not valid.'),
      'weak_password' => AppLang.t(
        'الباسورد لازم يكون 8 حروف أو أكتر.',
        'Password needs at least 8 characters.',
      ),
      'bad_name' => AppLang.t('اكتب اسمك.', 'Enter your name.'),
      'bad_credentials' => AppLang.t(
        'الإيميل أو الباسورد غلط.',
        'Wrong email or password.',
      ),
      'wrong_password' => AppLang.t(
        'الباسورد الحالي غلط.',
        'The current password is wrong.',
      ),
      'bad_photo' => AppLang.t(
        'الصورة لازم تكون JPEG أو PNG وأصغر من 300KB.',
        'The photo must be a JPEG or PNG under 300 KB.',
      ),
      'bad_gender' => AppLang.t('اختار راجل أو ست.', 'Choose man or woman.'),
      'bad_avatar' => AppLang.t(
        'الصورة دي مش موجودة.',
        'That picture does not exist.',
      ),
      'disabled' => AppLang.t(
        'الحساب ده موقوف. كلم الدعم.',
        'This account is disabled. Contact support.',
      ),
      'too_many' => AppLang.t(
        'محاولات كتير. استنى ربع ساعة وجرب تاني.',
        'Too many attempts. Wait 15 minutes and try again.',
      ),
      _ when e.response == null => AppLang.t(
        'مش قادرين نوصل للسيرفر. اتأكد من الإنترنت.',
        "Can't reach the server. Check your connection.",
      ),
      _ => AppLang.t(
        'حصلت مشكلة (${e.response?.statusCode}). جرب تاني.',
        'Something went wrong (${e.response?.statusCode}). Try again.',
      ),
    };
  }
}
