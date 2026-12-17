import 'dart:typed_data';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/auth_repository.dart';

enum AuthStatus { checking, signedOut, signedIn }

class AuthState extends Equatable {
  const AuthState({
    this.status = AuthStatus.checking,
    this.user,
    this.busy = false,
    this.error,
  });

  final AuthStatus status;
  final User? user;

  final bool busy;
  final String? error;

  @override
  List<Object?> get props => [status, user, busy, error];
}

class AuthCubit extends Cubit<AuthState> {
  AuthCubit(this._repository, {this.onSigningOut}) : super(const AuthState());

  final AuthRepository _repository;

  final Future<void> Function()? onSigningOut;

  Future<void> start() async {
    if (!_repository.hasToken) {
      emit(const AuthState(status: AuthStatus.signedOut));
      return;
    }
    try {
      final user = await _repository.current();
      emit(
        user == null
            ? const AuthState(status: AuthStatus.signedOut)
            : AuthState(status: AuthStatus.signedIn, user: user),
      );
    } on AuthException catch (e) {
      emit(AuthState(status: AuthStatus.signedOut, error: e.message));
    }
  }

  Future<void> login(String email, String password) =>
      _attempt(() => _repository.login(email: email, password: password));

  Future<void> register(
    String name,
    String email,
    String password, {
    String? gender,
    Uint8List? photo,
  }) => _attempt(() async {
    final user = await _repository.register(
      name: name,
      email: email,
      password: password,
      gender: gender,
    );
    if (photo == null) return user;
    try {
      return await _repository.setPhoto(photo);
    } on AuthException {
      return user;
    }
  });

  Future<String?> setGender(String gender) =>
      _update(() => _repository.setGender(gender));

  Future<void> logout() async {
    await onSigningOut?.call();
    await _repository.logout();
    emit(const AuthState(status: AuthStatus.signedOut));
  }

  Future<void> deleteAccount() async {
    try {
      await _repository.deleteAccount();
      emit(const AuthState(status: AuthStatus.signedOut));
    } on AuthException catch (e) {
      emit(AuthState(status: state.status, user: state.user, error: e.message));
    }
  }

  Future<String?> rename(String name) =>
      _update(() => _repository.rename(name));

  Future<String?> setAvatar(String avatar) =>
      _update(() => _repository.setAvatar(avatar));

  Future<String?> setPhoto(Uint8List bytes) =>
      _update(() => _repository.setPhoto(bytes));

  Future<String?> removePhoto() => _update(_repository.removePhoto);

  Future<String?> _update(Future<User> Function() call) async {
    try {
      final user = await call();
      if (!isClosed) emit(AuthState(status: AuthStatus.signedIn, user: user));
      return null;
    } on AuthException catch (e) {
      return e.message;
    }
  }

  Future<String?> changePassword(String current, String next) async {
    try {
      await _repository.changePassword(current, next);
      return null;
    } on AuthException catch (e) {
      return e.message;
    }
  }

  void clearError() {
    if (state.error != null) {
      emit(AuthState(status: state.status, user: state.user));
    }
  }

  Future<void> _attempt(Future<User> Function() call) async {
    if (state.busy) return;
    emit(AuthState(status: AuthStatus.signedOut, busy: true));
    try {
      final user = await call();
      if (!isClosed) emit(AuthState(status: AuthStatus.signedIn, user: user));
    } on AuthException catch (e) {
      if (!isClosed) {
        emit(AuthState(status: AuthStatus.signedOut, error: e.message));
      }
    }
  }
}
