import 'package:flutter_test/flutter_test.dart';
import 'package:insure_sathi/app/insure_sathi_app.dart';
import 'package:insure_sathi/features/auth/auth_repository.dart';
import 'package:insure_sathi/features/auth/auth_state_controller.dart';
import 'package:insure_sathi/features/auth/onboarding_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  final firstTitle = find
      .text('All your clients & agencies in one place')
      .hitTestable();
  final secondTitle = find.text('Track dues & notify instantly').hitTestable();
  final thirdTitle = find
      .text('Instant client service & PDF sharing')
      .hitTestable();
  final ring = find.byType(CircularProgressIndicator);
  final pages = find.byType(PageView);

  testWidgets('onboarding advances by timer or arrow and opens sign-in', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await _openApp(tester);
    expect(firstTitle, findsOneWidget);
    expect(find.text('Welcome back!'), findsNothing);

    await tester.pump(const Duration(seconds: 3));
    expect(
      tester.widget<CircularProgressIndicator>(ring).value,
      closeTo(.375, .01),
    );

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump(const Duration(seconds: 12));
    expect(firstTitle, findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 5050));
    final controller = tester.widget<PageView>(pages).controller!;
    await tester.pump(const Duration(milliseconds: 160));
    expect(controller.page, allOf(greaterThan(0), lessThan(1)));
    await _settleSlide(tester);
    expect(secondTitle, findsOneWidget);

    await tester.tap(find.byTooltip('Next'));
    await _settleSlide(tester);
    expect(thirdTitle, findsOneWidget);
    expect(tester.widget<CircularProgressIndicator>(ring).value, 0);

    await tester.pump(const Duration(milliseconds: 8050));
    expect(find.byType(OnboardingScreen), findsNothing);
    expect(find.text('Welcome back!'), findsOneWidget);
  });

  testWidgets('swiping revisits slides and starts a fresh timer', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await _openApp(tester);
    await tester.pump();
    final center = tester.getCenter(pages);
    final controller = tester.widget<PageView>(pages).controller!;
    final forward = await tester.startGesture(center);
    await forward.moveBy(const Offset(-35, 0));
    await tester.pump(const Duration(milliseconds: 30));
    await forward.moveBy(const Offset(-250, 0));
    await forward.up();
    await _settleSlide(tester);
    expect(secondTitle, findsOneWidget);

    await tester.pump(const Duration(seconds: 7));
    final swipe = await tester.startGesture(center);
    await tester.pump(const Duration(seconds: 2));
    expect(controller.page, 1);
    expect(
      tester.widget<CircularProgressIndicator>(ring).value,
      closeTo(.875, .01),
    );

    await swipe.moveBy(const Offset(35, 0));
    await tester.pump(const Duration(milliseconds: 30));
    await swipe.moveBy(const Offset(250, 0));
    await swipe.up();
    await _settleSlide(tester);
    expect(firstTitle, findsOneWidget);
    expect(tester.widget<CircularProgressIndicator>(ring).value, 0);
  });

  testWidgets(
    'reduced motion keeps manual controls and a signed-out restart shows onboarding',
    (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 540);
      addTearDown(tester.view.reset);

      await _openApp(tester);
      await tester.pump(const Duration(seconds: 30));
      expect(firstTitle, findsOneWidget);
      await tester.tap(find.byTooltip('Next'));
      await tester.pump();
      expect(secondTitle, findsOneWidget);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(find.text('Welcome back!'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await _openApp(tester);
      expect(firstTitle, findsOneWidget);
      expect(find.text('Welcome back!'), findsNothing);
    },
  );

  testWidgets('legacy onboarding completion is ignored with no saved session', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      AuthStateController.signedInPreferenceKey: false,
      'insuresathi.onboarding_seen': true,
    });

    await _openApp(tester);
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.text('Welcome back!'), findsNothing);
  });
}

Future<void> _openApp(WidgetTester tester) async {
  await tester.pumpWidget(
    InsureSathiApp(initializeAuth: () async => _SignedOutAuthRepository()),
  );
  await tester.pump();
}

Future<void> _settleSlide(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump();
}

class _SignedOutAuthRepository extends Fake implements AuthRepository {
  @override
  Session? get currentSession => null;

  @override
  Stream<AuthState> get authStateChanges => const Stream.empty();
}
