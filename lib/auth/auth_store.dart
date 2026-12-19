import 'package:flutter/foundation.dart';

import 'auth_service.dart';
import 'token_service.dart';

/// Flutter version of useAuthStore (zustand → ChangeNotifier + provider).
///
/// Read once:        context.read<AuthStore>().setUser(user);
/// Rebuild on change: final user = context.watch<AuthStore>().user;
/// Select one field:  context.select<AuthStore, bool>((s) => s.isLoggedIn);
class AuthStore extends ChangeNotifier {
  Map<String, dynamic>? _user;

  Map<String, dynamic>? get user => _user;
  bool get isLoggedIn => _user != null;

  void setUser(Map<String, dynamic>? user) {
    _user = user;
    notifyListeners();
  }

  /// Signs out here at once, then tells the server to end the session (see AuthService.logout).
  /// When the session has already expired there is nothing left to end on the server.
  Future<void> logout({bool expired = false}) async {
    if (expired) {
      await tokenService.clear();
    } else {
      // not awaited: the server call must not hold up signing out
      authService.logout();
    }
    _user = null;
    notifyListeners();
  }

  /// The employee chose their own password: drop the "choose your own" prompt.
  void clearMustChangePassword() {
    final u = _user;
    if (u == null || u['must_change_password'] != true) return;
    _user = {...u, 'must_change_password': false};
    notifyListeners();
  }
}