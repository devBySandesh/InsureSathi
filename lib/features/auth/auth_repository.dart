import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'email_confirmation.dart';

class AuthRepository {
  const AuthRepository(this._client);

  static const _avatarBucket = 'insuresathi-profile-avatars';
  static const _avatarMetadataKey = 'insuresathi_avatar_path';
  static final _avatarFilename = RegExp(r'^[0-9]+-[0-9]+\.jpg$');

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

  static String? profileAvatarPath(User user) {
    final path = user.userMetadata?[_avatarMetadataKey];
    final folder = '${user.id}/';
    return path is String &&
            path.startsWith(folder) &&
            _avatarFilename.hasMatch(path.substring(folder.length))
        ? path
        : null;
  }

  Future<Uint8List?> loadProfilePhoto(String userId) async {
    final user = currentSession?.user;
    if (user == null || user.id != userId) return null;
    final path = profileAvatarPath(user);
    if (path == null) return null;

    try {
      return await _client.storage.from(_avatarBucket).download(path);
    } on Exception {
      return null;
    }
  }

  Future<void> updateProfile({
    required String userId,
    String? fullName,
    String? phone,
    Uint8List? photo,
  }) async {
    final user = currentSession?.user;
    if (user == null || user.id != userId) throw AuthSessionMissingException();

    final previousPath = profileAvatarPath(user);
    String? avatarPath;
    if (photo != null) {
      final version = DateTime.now().microsecondsSinceEpoch;
      final suffix = Random.secure().nextInt(1 << 30);
      avatarPath = '$userId/$version-$suffix.jpg';
      await _client.storage
          .from(_avatarBucket)
          .uploadBinary(
            avatarPath,
            photo,
            fileOptions: const FileOptions(contentType: 'image/jpeg'),
          );
      if (currentSession?.user.id != userId) {
        throw AuthSessionMissingException();
      }
    }

    await _client.auth.updateUser(
      UserAttributes(
        data: {
          'full_name': ?fullName,
          'phone': ?phone,
          _avatarMetadataKey: ?avatarPath,
        },
      ),
    );

    final profile = await _client
        .from('agents')
        .select('full_name, phone, avatar_path')
        .eq('auth_user_id', userId)
        .single();
    if ((fullName != null && profile['full_name'] != fullName) ||
        (phone != null && (profile['phone'] ?? '') != phone) ||
        (avatarPath != null && profile['avatar_path'] != avatarPath)) {
      throw StateError('The agent profile did not synchronize.');
    }

    if (avatarPath != null &&
        previousPath != null &&
        currentSession?.user.id == userId) {
      unawaited(_deleteReplacedPhoto(previousPath));
    }
  }

  Future<void> _deleteReplacedPhoto(String path) async {
    try {
      await _client.storage.from(_avatarBucket).remove([path]);
    } on Exception {
      // The new photo is already saved even if the old file could not be removed.
    }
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
