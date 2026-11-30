import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_repository.dart';

typedef AccountSubmissionResult = ({
  String? errorMessage,
  bool needsEmailConfirmation,
});

class AccountController {
  const AccountController(this._authRepository);

  final AuthRepository _authRepository;

  Future<String?> signInWithGoogle() async {
    const launchError = 'Could not open Google sign-in. Try again.';
    try {
      final launched = await _authRepository.signInWithGoogle();
      return launched ? null : launchError;
    } catch (_) {
      return launchError;
    }
  }

  Future<AccountSubmissionResult> submit({
    required bool isSignUp,
    required String email,
    required String password,
    required String fullName,
    required String phone,
  }) async {
    AuthResponse? response;
    String? errorMessage;
    try {
      response = isSignUp
          ? await _authRepository.signUp(
              email: email,
              password: password,
              fullName: fullName,
              phone: phone,
            )
          : await _authRepository.signIn(email: email, password: password);
      if (response.session == null && (!isSignUp || response.user == null)) {
        throw AuthSessionMissingException();
      }
    } on AuthRetryableFetchException catch (error) {
      errorMessage = error.statusCode == null
          ? 'Check your internet connection and try again.'
          : 'The account service is temporarily unavailable. Try again shortly.';
    } on AuthException catch (error) {
      errorMessage = switch (error.code) {
        'invalid_credentials' => 'Email or password is incorrect.',
        'email_not_confirmed' => 'Confirm your email before signing in.',
        'email_exists' || 'user_already_exists' =>
          'This email already has an account. Please log in.',
        'signup_disabled' => 'New account registration is currently closed.',
        'weak_password' => 'Choose a stronger password.',
        'over_email_send_rate_limit' =>
          'Too many email requests. Try again shortly.',
        _ =>
          isSignUp
              ? 'Could not create your account. Try again.'
              : 'Could not sign in. Try again.',
      };
    }

    return (
      errorMessage: errorMessage,
      needsEmailConfirmation:
          errorMessage == null &&
          response?.user != null &&
          response?.session == null,
    );
  }
}
