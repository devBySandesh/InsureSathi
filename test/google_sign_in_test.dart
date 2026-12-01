import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:insure_sathi/app/insure_sathi_app.dart';
import 'package:insure_sathi/features/auth/auth_repository.dart';
import 'package:insure_sathi/features/auth/auth_state_controller.dart';
import 'package:insure_sathi/features/auth/sign_in_screen.dart';
import 'package:insure_sathi/features/auth/sign_up_screen.dart';
import 'package:insure_sathi/features/portfolio/policy_repository.dart';
import 'package:insure_sathi/features/portfolio/portfolio_screen.dart';
import 'package:insure_sathi/features/profile/profile_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Google opens from a blank form and waits for Supabase sign-in', (
    tester,
  ) async {
    final repository = _TestAuthRepository();
    addTearDown(repository.authEvents.close);
    final initialization = Completer<AuthRepository>();
    await tester.pumpWidget(
      InsureSathiApp(initializeAuth: () => initialization.future),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(PortfolioScreen), findsNothing);
    expect(find.byType(SignInScreen), findsNothing);

    initialization.complete(repository);
    await tester.pumpAndSettle();

    await tester.ensureVisible(_googleButton);
    await tester.tap(_googleButton);
    await tester.tap(_googleButton);
    expect(repository.launchCount, 1);

    await tester.pump();
    expect(
      tester
          .widget<OutlinedButton>(_buttonWithLabel('Opening Google…'))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Sign In'))
          .onPressed,
      isNull,
    );

    repository.launch.complete(true);
    await tester.pumpAndSettle();
    expect(tester.widget<OutlinedButton>(_googleButton).onPressed, isNotNull);
    expect(find.byType(PortfolioScreen), findsNothing);

    repository.currentSession = _savedSession();
    repository.authEvents.add(
      AuthState(AuthChangeEvent.signedIn, repository.currentSession),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PortfolioScreen), findsOneWidget);
    expect(find.byType(SignInScreen, skipOffstage: false), findsNothing);
    expect(await _readSignInHint(), isTrue);
  });

  testWidgets(
    'a remembered sign-in opens the portfolio before Supabase loads',
    (tester) async {
      final savedSession = _savedSession();
      final repository = _TestAuthRepository()..currentSession = savedSession;
      final policies = _TestPolicyRepository();
      addTearDown(repository.authEvents.close);
      SharedPreferences.setMockInitialValues({_signInPreference: true});
      final initialization = Completer<AuthRepository>();
      await tester.pumpWidget(
        InsureSathiApp(
          initializeAuth: () {
            expect(find.byType(PortfolioScreen), findsOneWidget);
            return initialization.future;
          },
          createPolicyRepository: () => policies,
        ),
      );
      await tester.pump();
      expect(find.byType(PortfolioScreen), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byType(SignInScreen, skipOffstage: false), findsNothing);

      await tester.tap(find.text('Active'));
      await tester.pump();
      expect(find.text('InsureSathi'), findsOneWidget);
      expect(find.byType(BackButton), findsNothing);
      expect(policies.activeRequests, 0);

      final menu = find.byType(DrawerButton);
      final profileTile = find.widgetWithText(ListTile, 'Profile');
      final signOutTile = find.widgetWithText(ListTile, 'Sign out');
      await tester.tap(menu);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.widget<ListTile>(profileTile).enabled, isFalse);
      expect(tester.widget<ListTile>(signOutTile).enabled, isFalse);
      expect(find.byType(ProfileScreen), findsNothing);

      initialization.complete(repository);
      await tester.pumpAndSettle();
      expect(tester.widget<ListTile>(profileTile).enabled, isTrue);
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(policies.activeRequests, 1);
      expect(find.text('SAMPLE-0001'), findsOneWidget);
      expect(find.text('Sample Policyholder • Sample Insurer'), findsOneWidget);

      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      expect(repository.currentSession, isNull);
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.byType(PortfolioScreen, skipOffstage: false), findsNothing);
      expect(await _readSignInHint(), isFalse);

      await tester.pumpWidget(const SizedBox.shrink());
      await _openApp(tester, repository);
      repository.authEvents.add(
        AuthState(AuthChangeEvent.signedIn, savedSession),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.byType(PortfolioScreen), findsNothing);
    },
  );

  testWidgets('profile validates, retries, and reloads saved details', (
    tester,
  ) async {
    final repository = _TestAuthRepository()..currentSession = _savedSession();
    addTearDown(repository.authEvents.close);
    await _openApp(tester, repository);

    Future<void> openProfile() async {
      await tester.tap(find.byType(DrawerButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
    }

    await openProfile();
    final name = _profileField('Full name');
    final phone = _profileField('Phone number (optional)');
    final email = tester.widget<TextField>(_profileField('Email address'));
    final save = find.widgetWithText(FilledButton, 'Save changes');
    expect(tester.widget<TextField>(name).controller!.text, 'Test Advisor');
    expect(tester.widget<TextField>(phone).controller!.text, '+918123456789');
    expect(email.controller!.text, 'test@example.com');
    expect(email.readOnly, isTrue);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    await tester.enterText(name, 'Updated Advisor');
    await tester.enterText(phone, '123');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid phone number.'), findsOneWidget);
    expect(repository.profileUpdateCount, 0);

    await tester.enterText(phone, '+65 8123 4567');
    await tester.pumpAndSettle();
    repository.failProfileUpdate = true;
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(
      find.text('Could not save your profile. Try again.'),
      findsOneWidget,
    );
    expect(tester.widget<TextField>(phone).controller!.text, '+65 8123 4567');

    repository.failProfileUpdate = false;
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Profile updated.'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await openProfile();
    expect(tester.widget<TextField>(name).controller!.text, 'Updated Advisor');
    expect(tester.widget<TextField>(phone).controller!.text, '+6581234567');
  });

  testWidgets('an expired saved session waits for the token refresh', (
    tester,
  ) async {
    final expired = _savedSession()..expiresAt = 1;
    final repository = _TestAuthRepository()..currentSession = expired;
    addTearDown(repository.authEvents.close);
    SharedPreferences.setMockInitialValues({_signInPreference: true});
    await tester.pumpWidget(
      InsureSathiApp(initializeAuth: () async => repository),
    );
    await tester.pump();
    repository.authEvents.add(
      AuthState(AuthChangeEvent.initialSession, expired),
    );
    await tester.pump();
    expect(find.byType(PortfolioScreen), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(SignInScreen), findsNothing);

    final refreshed = _savedSession();
    repository.currentSession = refreshed;
    repository.authEvents.add(
      AuthState(AuthChangeEvent.tokenRefreshed, refreshed),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PortfolioScreen), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('a failed saved-session refresh asks the user to restart', (
    tester,
  ) async {
    final expired = _savedSession()..expiresAt = 1;
    final repository = _TestAuthRepository()..currentSession = expired;
    addTearDown(repository.authEvents.close);
    SharedPreferences.setMockInitialValues({_signInPreference: true});
    await tester.pumpWidget(
      InsureSathiApp(initializeAuth: () async => repository),
    );
    await tester.pump();
    repository.authEvents.addError(AuthRetryableFetchException());
    await tester.pumpAndSettle();
    expect(find.textContaining('Restart the app'), findsOneWidget);
    expect(find.byType(PortfolioScreen), findsNothing);
    expect(await _readSignInHint(), isFalse);
  });

  testWidgets('a stale sign-in preference clears before the next launch', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({_signInPreference: true});
    final repository = _TestAuthRepository();
    addTearDown(repository.authEvents.close);
    await _openApp(tester, repository);

    expect(find.textContaining('Restart the app'), findsOneWidget);
    expect(await _readSignInHint(), isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    await _openApp(tester, repository);
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.byType(PortfolioScreen), findsNothing);
  });

  testWidgets('Supabase initialization failure asks the user to restart', (
    tester,
  ) async {
    await tester.pumpWidget(
      InsureSathiApp(
        initializeAuth: () async => throw StateError('Test startup error'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Restart the app'), findsOneWidget);
    expect(find.byType(SignInScreen), findsNothing);
    expect(find.byType(PortfolioScreen), findsNothing);
  });

  testWidgets('Google launch failures allow a retry from sign-up', (
    tester,
  ) async {
    final repository = _TestAuthRepository();
    addTearDown(repository.authEvents.close);
    await tester.pumpWidget(
      MaterialApp(
        home: SignUpScreen(authRepository: repository, themeColor: Colors.teal),
      ),
    );

    final feedback = find.text('Could not open Google sign-in. Try again.');
    await tester.ensureVisible(_googleButton);
    await tester.tap(_googleButton);
    repository.launch.complete(false);
    await tester.pumpAndSettle();
    expect(feedback, findsOneWidget);

    await tester.ensureVisible(_googleButton);
    await tester.tap(_googleButton);
    await tester.pump();
    expect(repository.launchCount, 2);
    expect(feedback, findsNothing);

    repository.launch.completeError(StateError('Test browser launch failure'));
    await tester.pumpAndSettle();
    expect(feedback, findsOneWidget);
    expect(tester.widget<OutlinedButton>(_googleButton).onPressed, isNotNull);
  });

  testWidgets('auth callback errors show sign-in retry guidance', (
    tester,
  ) async {
    final repository = _TestAuthRepository();
    addTearDown(repository.authEvents.close);
    await _openApp(tester, repository);

    repository.authEvents.addError(const AuthException('Test callback error'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not complete sign-in.'), findsOneWidget);
    expect(find.byType(PortfolioScreen), findsNothing);
  });
}

const _signInPreference = AuthStateController.signedInPreferenceKey;

Future<bool?> _readSignInHint() async {
  final preferences = await SharedPreferences.getInstance();
  return preferences.getBool(_signInPreference);
}

Future<void> _openApp(WidgetTester tester, AuthRepository repository) async {
  await tester.pumpWidget(
    InsureSathiApp(initializeAuth: () async => repository),
  );
  await tester.pumpAndSettle();
}

final _googleButton = _buttonWithLabel('Continue with Google');

Finder _buttonWithLabel(String label) => find.ancestor(
  of: find.text(label),
  matching: find.bySubtype<OutlinedButton>(),
);

Finder _profileField(String label) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == label,
);

Session _savedSession() => Session(
  accessToken: 'test-access-token',
  refreshToken: 'test-refresh-token',
  tokenType: 'bearer',
  user: const User(
    id: 'test-advisor',
    appMetadata: {},
    userMetadata: {'full_name': 'Test Advisor', 'phone': '+918123456789'},
    email: 'test@example.com',
    aud: 'authenticated',
    createdAt: '2026-01-01T00:00:00Z',
  ),
);

class _TestPolicyRepository extends Fake implements PolicyRepository {
  int activeRequests = 0;

  @override
  Future<List<ActivePolicy>> listActive() async {
    activeRequests++;
    return const [
      ActivePolicy(
        policyNumber: 'SAMPLE-0001',
        policyholderName: 'Sample Policyholder',
        insurerName: 'Sample Insurer',
      ),
    ];
  }
}

class _TestAuthRepository implements AuthRepository {
  final authEvents = StreamController<AuthState>.broadcast();
  late Completer<bool> launch;
  int launchCount = 0;
  int profileUpdateCount = 0;
  bool failProfileUpdate = false;

  @override
  Stream<AuthState> get authStateChanges => authEvents.stream;

  @override
  Session? currentSession;

  @override
  Future<bool> signInWithGoogle() {
    launchCount++;
    launch = Completer<bool>();
    return launch.future;
  }

  @override
  Future<void> signOut() async {
    currentSession = null;
    authEvents.add(AuthState(AuthChangeEvent.signedOut, null));
  }

  @override
  Future<void> updateProfile({
    required String userId,
    String? fullName,
    String? phone,
  }) async {
    profileUpdateCount++;
    final session = currentSession!;
    if (failProfileUpdate || session.user.id != userId) {
      throw const AuthException('Test profile update failure');
    }

    currentSession = session.copyWith(
      user: User.fromJson({
        ...session.user.toJson(),
        'user_metadata': {
          ...?session.user.userMetadata,
          'full_name': ?fullName,
          'phone': ?phone,
        },
      }),
    );
    authEvents.add(AuthState(AuthChangeEvent.userUpdated, currentSession));
  }

  @override
  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) => throw UnimplementedError();

  @override
  Future<AuthResponse> signUp({
    required String email,
    required String password,
    required String fullName,
    required String phone,
  }) => throw UnimplementedError();
}
