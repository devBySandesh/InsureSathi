import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/insure_sathi_app.dart';
import 'features/auth/auth_repository.dart';
import 'features/auth/email_confirmation.dart';

void main() => runApp(const InsureSathiApp(initializeAuth: _initializeAuth));

Future<AuthRepository> _initializeAuth() async {
  const supabaseUrl = 'https://kmmxbidfbqfwgtacvfid.supabase.co';
  const supabasePublishableKey =
      'sb_publishable_kFADKvhP0IwJ9LpUatkajg_NPhYia_t';
  if (supabaseUrl.isEmpty || supabasePublishableKey.isEmpty) {
    throw StateError(
      'Set SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY with --dart-define.',
    );
  }

  final supabase = await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: supabasePublishableKey,
    authOptions: const FlutterAuthClientOptions(
      detectSessionInUriPredicate: isEmailConfirmationCallback,
    ),
  );
  return AuthRepository(supabase.client);
}
