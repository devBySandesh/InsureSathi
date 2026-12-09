import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:insure_sathi/features/auth/auth_repository.dart';
import 'package:insure_sathi/features/auth/sign_up_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_form_field/phone_form_field.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  testWidgets('changing country revalidates the entered phone number', (
    tester,
  ) async {
    final repository = await _openSignUp(tester);
    expect(
      tester.widget<CountryButton>(find.byType(CountryButton)).isoCode,
      IsoCode.IN,
    );

    await tester.enterText(_phoneField, '12345');
    await _submit(tester);
    expect(
      find.text('Check the number of digits for the selected country.'),
      findsOneWidget,
    );
    await tester.enterText(_phoneField, '81234567');
    await _submit(tester);
    expect(repository.phones, isEmpty);

    await tester.tap(find.byType(CountryButton));
    await tester.pumpAndSettle();
    await tester.enterText(_field('Search'), '+65');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Singapore'));
    await tester.pumpAndSettle();

    expect(
      tester.widget<CountryButton>(find.byType(CountryButton)).isoCode,
      IsoCode.SG,
    );
    expect(find.text('81234567'), findsOneWidget);
    expect(
      find.text('Enter a valid phone number for the selected country.'),
      findsNothing,
    );
    await _submit(tester);
    expect(repository.phones, ['+6581234567']);
  });

  testWidgets('international paste must match the selected country code', (
    tester,
  ) async {
    final repository = await _openSignUp(tester);

    await tester.enterText(_phoneField, '+65 8123 4567');
    await _submit(tester);
    expect(repository.phones, isEmpty);

    await tester.enterText(_phoneField, '+91 81234 56789');
    await _submit(tester);
    expect(repository.phones, ['+918123456789']);
  });

  testWidgets('a blank phone field sends no phone number', (tester) async {
    final repository = await _openSignUp(tester);

    await _submit(tester);
    expect(repository.phones, ['']);
  });
}

final _phoneField = _field('Phone number (optional)');

Finder _field(String hint) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.hintText == hint,
);

Future<_RecordingAuthRepository> _openSignUp(WidgetTester tester) async {
  final repository = _RecordingAuthRepository();
  await tester.pumpWidget(
    MaterialApp(
      home: SignUpScreen(authRepository: repository, themeColor: Colors.teal),
    ),
  );
  await tester.enterText(_field('Full name'), 'Test Advisor');
  await tester.enterText(
    _field('Enter your email address'),
    'test@example.com',
  );
  await tester.enterText(_field('Enter your password'), 'test-password');
  await tester.pumpAndSettle();
  return repository;
}

Future<void> _submit(WidgetTester tester) async {
  final submit = find.widgetWithText(FilledButton, 'Sign Up');
  await tester.ensureVisible(submit);
  await tester.tap(submit);
  await tester.pumpAndSettle();
}

class _RecordingAuthRepository implements AuthRepository {
  final phones = <String>[];

  @override
  Stream<AuthState> get authStateChanges => const Stream.empty();

  @override
  Session? get currentSession => null;

  @override
  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) => throw UnimplementedError();

  @override
  Future<bool> signInWithGoogle() => throw UnimplementedError();

  @override
  Future<void> signOut() => throw UnimplementedError();

  @override
  Future<Uint8List?> loadProfilePhoto(String userId) => throw UnimplementedError();

  @override
  Future<void> updateProfile({
    required String userId,
    String? fullName,
    String? phone,
    Uint8List? photo,
  }) => throw UnimplementedError();

  @override
  Future<AuthResponse> signUp({
    required String email,
    required String password,
    required String fullName,
    required String phone,
  }) async {
    phones.add(phone);
    return AuthResponse(
      user: const User(
        id: 'test-advisor',
        appMetadata: {},
        userMetadata: {},
        aud: 'authenticated',
        createdAt: '2026-01-01T00:00:00Z',
      ),
    );
  }
}
