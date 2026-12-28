import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';

/// Who is signed in. Screens rebuild when this changes.
class Session extends ChangeNotifier {
  Session(this._client) {
    _changes = _client.auth.onAuthStateChange.listen((_) => refresh(), onError: (_) {});
  }

  final SupabaseClient _client;
  late final StreamSubscription<AuthState> _changes;

  Account? _account;
  Account? get account => _account;
  String? get id => _account?.id;
  bool get isSignedIn => _account != null;

  /// Reads the account again, for example after a sign-in or a new name.
  Future<void> refresh() async {
    final user = _client.auth.currentUser;
    if (user == null) return _set(null);
    try {
      final rows = await _client.rpc('my_account') as List;
      // The person may have signed out while the answer was on its way.
      if (_client.auth.currentUser?.id != user.id) return;
      _set(rows.isEmpty ? null : Account.fromJson(rows.first as Json));
    } on Exception {
      // Keep what we know when the connection is bad.
    }
  }

  void _set(Account? account) {
    _account = account;
    notifyListeners();
  }

  Future<void> signUp(String name, String email, String password) =>
      _client.auth.signUp(email: email, password: password, data: {'full_name': name.trim()});

  Future<void> resendCode(String email) => _client.auth.resend(type: OtpType.signup, email: email);

  Future<void> confirm(String email, String code) async {
    await _client.auth.verifyOTP(type: OtpType.signup, email: email, token: code);
    await refresh();
  }

  Future<void> signIn(String email, String password) async {
    await _client.auth.signInWithPassword(email: email, password: password);
    await refresh();
  }

  Future<void> sendResetCode(String email) => _client.auth.resetPasswordForEmail(email);

  /// The code signs the person in, and then the new password is saved.
  Future<void> resetPassword(String email, String code, String password) async {
    // A second try, after a refused password, must not use up the code again.
    if (_client.auth.currentUser?.email != email) {
      await _client.auth.verifyOTP(type: OtpType.recovery, email: email, token: code);
    }
    await _client.auth.updateUser(UserAttributes(password: password));
    await refresh();
  }

  Future<void> signOut() async {
    await _client.auth.signOut();
    _set(null);
  }

  @override
  void dispose() {
    _changes.cancel();
    super.dispose();
  }
}
