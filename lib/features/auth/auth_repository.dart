import 'package:supabase_flutter/supabase_flutter.dart';

import 'email_confirmation.dart';

class AuthRepository {
  const AuthRepository(this._client);

  final SupabaseClient _client;

  Stream<AuthState> get authStateChanges => _client.auth.onAuthStateChange;
  Session? get currentSession => _client.auth.currentSession;

  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) {
    return _client.auth.signInWithPassword(email: email, password: password);
  }

  Future<bool> signInWithGoogle() {
    return _client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: emailConfirmationRedirect.toString(),
    );
  }

  Future<void> signOut() => _client.auth.signOut(scope: SignOutScope.local);

  Future<void> updateProfile({
    required String userId,
    String? fullName,
    String? phone,
  }) async {
    if (currentSession?.user.id != userId) throw AuthSessionMissingException();

    await _client.auth.updateUser(
      UserAttributes(data: {'full_name': ?fullName, 'phone': ?phone}),
    );
  }

  Future<AuthResponse> signUp({
    required String email,
    required String password,
    required String fullName,
    required String phone,
  }) {
    return _client.auth.signUp(
      email: email,
      password: password,
      emailRedirectTo: emailConfirmationRedirect.toString(),
      data: {'full_name': fullName, if (phone.isNotEmpty) 'phone': phone},
    );
  }
}
