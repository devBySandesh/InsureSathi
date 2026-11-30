import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_repository.dart';

enum _StartupStatus { initializing, refreshing, ready, failed }

class AuthStateController extends ChangeNotifier {
  AuthStateController(this._onError);

  static const signedInPreferenceKey = 'insuresathi.signed_in';

  final ValueChanged<Object> _onError;
  SharedPreferences? _preferences;
  AuthRepository? _repository;
  StreamSubscription<AuthState>? _subscription;
  Session? _session;
  _StartupStatus _startup = _StartupStatus.initializing;
  bool _disposed = false;

  AuthRepository? get repository => _repository;
  Session? get session => _session;
  bool get isLoading =>
      _startup == _StartupStatus.initializing ||
      _startup == _StartupStatus.refreshing;
  bool get startupFailed => _startup == _StartupStatus.failed;
  bool get showsPortfolio => _session != null || (isLoading && _wasSignedIn);

  // This preference controls the startup screen. Supabase owns the session.
  bool get _wasSignedIn => _preferences?.get(signedInPreferenceKey) == true;

  Future<void> loadSignInHint() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      if (_disposed) return;
      _preferences = preferences;
      if (_wasSignedIn) notifyListeners();
    } catch (_) {
      // Supabase still checks the session if preferences are unavailable.
    }
  }

  Future<void> initialize(
    Future<AuthRepository> Function() initializeAuth,
  ) async {
    try {
      final repository = await initializeAuth();
      if (_disposed) return;
      _repository = repository;
      _subscription = repository.authStateChanges.listen(
        _onAuthStateChange,
        onError: _onAuthError,
      );
      _syncSession(waitForRefresh: true);
    } catch (_) {
      if (!_disposed) _failStartup();
    }
  }

  void _onAuthStateChange(AuthState state) {
    switch (state.event) {
      case AuthChangeEvent.initialSession:
        _syncSession(waitForRefresh: isLoading);
      case AuthChangeEvent.signedIn:
      case AuthChangeEvent.tokenRefreshed:
      case AuthChangeEvent.userUpdated:
      case AuthChangeEvent.signedOut:
        _syncSession();
      default:
        break;
    }
  }

  void _onAuthError(Object error, StackTrace _) {
    if (isLoading) {
      _failStartup();
    } else if (!startupFailed) {
      _onError(error);
    }
  }

  void _syncSession({bool waitForRefresh = false}) {
    if (startupFailed) return;

    final current = _repository?.currentSession;
    final expired = current?.isExpired == true;
    // Supabase refreshes an expired stored session after initialization.
    if (waitForRefresh && expired && current?.refreshToken != null) {
      _startup = _StartupStatus.refreshing;
      return;
    }

    final session = expired ? null : current;
    if (session == null &&
        (_startup == _StartupStatus.refreshing ||
            (isLoading && _wasSignedIn))) {
      _failStartup();
      return;
    }
    if (_startup == _StartupStatus.ready && _session == session) return;

    _startup = _StartupStatus.ready;
    _session = session;
    unawaited(_saveSignInHint(session != null));
    notifyListeners();
  }

  void _failStartup() {
    _startup = _StartupStatus.failed;
    _session = null;
    unawaited(_saveSignInHint(false));
    notifyListeners();
  }

  Future<void> _saveSignInHint(bool signedIn) async {
    final preferences = _preferences;
    if (preferences == null || _wasSignedIn == signedIn) return;
    try {
      await preferences.setBool(signedInPreferenceKey, signedIn);
    } catch (_) {
      // An unavailable preference must not prevent sign-in or sign-out.
    }
  }

  Future<void> signOut() async {
    final repository = _repository;
    if (repository == null || _session == null) return;

    try {
      await repository.signOut();
    } catch (_) {
      // Supabase can clear the local session before a server request fails.
      if (repository.currentSession != null) rethrow;
    } finally {
      if (!_disposed && repository.currentSession == null) _syncSession();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_subscription?.cancel());
    super.dispose();
  }
}
