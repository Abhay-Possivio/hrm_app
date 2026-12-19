import 'package:dio/dio.dart';

import '../api/api_client.dart';
import 'token_service.dart';

/// Thrown when the token endpoint responds 2xx but without both tokens.
class AuthException implements Exception {
  const AuthException(this.message);
  final String message;

  @override
  String toString() => message;
}

class AuthService {
  AuthService(this._api, this._tokens);

  final Dio _api;
  final TokenService _tokens;

  Future<void> login(String username, String password) async {
    final res = await _api.post('/accounts/token/', data: {
      'username': username,
      'password': password,
    });

    final data = res.data;
    final access = data is Map ? data['access'] as String? : null;
    final refresh = data is Map ? data['refresh'] as String? : null;

    if (access == null || access.isEmpty || refresh == null || refresh.isEmpty) {
      throw const AuthException('Login failed: missing authentication tokens.');
    }

    await _tokens.setTokens(access, refresh);
  }

  Future<Map<String, dynamic>> me() async {
    final res = await _api.get('/accounts/me/');
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<dynamic> changePassword(String currentPassword, String newPassword) async {
    final res = await _api.post('/accounts/password-change/', data: {
      'current_password': currentPassword,
      'new_password': newPassword,
    });
    // Changing the password signs out every session; this one continues with the new tokens it gets back.
    final data = res.data;
    if (data is Map && data['access'] is String && data['refresh'] is String) {
      await _tokens.setTokens(data['access'] as String, data['refresh'] as String);
    }
    return data;
  }

  /// Ends the session on the server too (the refresh token is blacklisted), then clears it here.
  /// Never fails: an unreachable server must not keep anyone signed in on this phone.
  Future<void> logout() async {
    final refresh = _tokens.getRefresh();
    await _tokens.clear();
    if (refresh == null) return;
    try {
      await _api.post(
        '/accounts/token/blacklist/',
        data: {'refresh': refresh},
        options: Options(sendTimeout: const Duration(seconds: 4), receiveTimeout: const Duration(seconds: 4)),
      );
    } catch (_) {
      // the token simply expires on its own
    }
  }

  /// Company admin: a new password for an HR / branch manager / viewer login (no email reset).
  Future<dynamic> setStaffPassword(int userId, String password) async {
    final res = await _api.post('/accounts/users/$userId/set-password/', data: {'password': password});
    return res.data;
  }

  Future<dynamic> requestPasswordReset(String email) async {
    final res = await _api.post('/accounts/password-reset/', data: {'email': email});
    return res.data;
  }

  Future<dynamic> confirmPasswordReset(Map<String, dynamic> data) async {
    final res = await _api.post('/accounts/password-reset/confirm/', data: data);
    return res.data;
  }
}

/// Shared instance, used the same way as the exported `authService` in React.
final authService = AuthService(api, tokenService);