import 'package:flutter_test/flutter_test.dart';
import 'package:insure_sathi/app/insure_sathi_app.dart';
import 'package:insure_sathi/features/auth/auth_repository.dart';
import 'package:insure_sathi/features/insurers/insurer_repository.dart';
import 'package:insure_sathi/features/portfolio/policy_repository.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the add dialog and tiles scale with the safe screen width', (
    tester,
  ) async {
    final view = tester.view;
    view.devicePixelRatio = 1;
    view.physicalSize = const Size(320, 640);
    addTearDown(view.reset);
    await _openInsurerInfo(tester, _TestInsurerRepository());

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    final dialogSurface = find.descendant(
      of: find.byType(Dialog),
      matching: find.byWidgetPredicate(
        (widget) => widget is Material && widget.type == MaterialType.card,
      ),
    );
    final tile = find.byType(Card);

    void expectAlignedEdges() {
      final dialogBounds = tester.getRect(dialogSurface);
      final tileBounds = tester.getRect(tile);
      final safeLeft = view.padding.left;
      final safeRight = view.physicalSize.width - view.padding.right;
      final margin = (safeRight - safeLeft) * 0.05;
      expect(dialogBounds.left, closeTo(tileBounds.left, 0.01));
      expect(dialogBounds.right, closeTo(tileBounds.right, 0.01));
      expect(tileBounds.left, closeTo(safeLeft + margin, 0.01));
      expect(tileBounds.right, closeTo(safeRight - margin, 0.01));
    }

    expectAlignedEdges();
    view.physicalSize = const Size(430, 900);
    await tester.pumpAndSettle();
    expectAlignedEdges();

    view.physicalSize = const Size(860, 420);
    view.padding = const FakeViewPadding(left: 44, right: 12);
    view.viewPadding = view.padding;
    await tester.pumpAndSettle();
    expectAlignedEdges();
  });

  testWidgets('the add dialog preserves input after a duplicate name', (
    tester,
  ) async {
    final repository = _TestInsurerRepository();
    await _openInsurerInfo(tester, repository);
    expect(find.text('https://sample.example'), findsOneWidget);

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    final add = find.widgetWithText(FilledButton, 'Add insurer');
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.text('Enter the insurer name.'), findsOneWidget);

    await tester.enterText(_field('Insurer name'), 'Sample Insurance');
    await tester.enterText(
      _field('Website URL (optional)'),
      'https://new.example',
    );
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(
      find.text('An insurer with this name already exists.'),
      findsOneWidget,
    );
    expect(find.text('https://new.example'), findsOneWidget);

    await tester.enterText(_field('Insurer name'), '  New Insurance  ');
    await tester.tap(add);
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('New Insurance'), findsOneWidget);
    expect(find.text('https://new.example'), findsOneWidget);
    expect(repository.insurers.last.logoUrl, isNull);
  });

  testWidgets('removal keeps linked or unmatched insurers in the list', (
    tester,
  ) async {
    final repository = _TestInsurerRepository();
    await _openInsurerInfo(tester, repository);

    Future<void> confirmRemoval(String action) async {
      await tester.tap(find.byTooltip('Remove Sample Insurance'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, action));
      await tester.pumpAndSettle();
    }

    await confirmRemoval('Cancel');
    expect(repository.removalRequests, isEmpty);

    repository.linked = true;
    await confirmRemoval('Remove');
    expect(
      find.text('This insurer is linked to an insurance plan or policy.'),
      findsOneWidget,
    );
    expect(find.text('Sample Insurance'), findsOneWidget);

    repository.linked = false;
    repository.matchesDelete = false;
    await confirmRemoval('Remove');
    expect(find.text('Could not remove this insurer.'), findsOneWidget);
    expect(find.text('Sample Insurance'), findsOneWidget);

    repository.matchesDelete = true;
    await confirmRemoval('Remove');
    expect(repository.removalRequests, ['sample-id', 'sample-id', 'sample-id']);
    expect(find.text('Insurer removed.'), findsOneWidget);
    expect(find.text('No insurers yet.'), findsOneWidget);
  });
}

Finder _field(String label) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == label,
);

Future<void> _openInsurerInfo(
  WidgetTester tester,
  InsurerRepository repository,
) async {
  await tester.pumpWidget(
    InsureSathiApp(
      initializeAuth: () async => _SignedInAuthRepository(),
      createInsurerRepository: () => repository,
      createPolicyRepository: _EmptyDueRepository.new,
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byType(DrawerButton));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(ListTile, 'Insurers'));
  await tester.pumpAndSettle();
  expect(find.widgetWithText(AppBar, 'Insurer Info'), findsOneWidget);
}

class _EmptyDueRepository extends Fake implements PolicyRepository {
  @override
  Future<PortfolioOverview> getPortfolioOverview() async => PortfolioOverview(
    asOf: DateTime.utc(2026, 12, 10),
    dueThisMonthInr: '0.00',
    collectedThisMonthInr: '0.00',
    collectedLastMonthInr: '0.00',
    activePolicyCount: 0,
    upcomingDues: const [],
  );
}

class _SignedInAuthRepository extends Fake implements AuthRepository {
  @override
  Stream<AuthState> get authStateChanges => const Stream.empty();

  @override
  final currentSession = Session(
    accessToken: 'test-access-token',
    tokenType: 'bearer',
    user: const User(
      id: 'test-advisor',
      appMetadata: {},
      userMetadata: {},
      aud: 'authenticated',
      createdAt: '2026-01-01T00:00:00Z',
    ),
  );
}

class _TestInsurerRepository extends Fake implements InsurerRepository {
  final insurers = [
    const Insurer(
      id: 'sample-id',
      name: 'Sample Insurance',
      websiteUrl: 'https://sample.example',
    ),
  ];
  final removalRequests = <String>[];
  bool linked = false;
  bool matchesDelete = true;

  @override
  Future<List<Insurer>> list() async => List.of(insurers);

  @override
  Future<void> add({
    required String name,
    String? websiteUrl,
    String? logoUrl,
  }) async {
    if (insurers.any((insurer) => insurer.name == name)) {
      throw const PostgrestException(message: 'Duplicate name', code: '23505');
    }
    insurers.add(
      Insurer(
        id: 'new-id',
        name: name,
        websiteUrl: websiteUrl,
        logoUrl: logoUrl,
      ),
    );
  }

  @override
  Future<bool> remove(String id) async {
    removalRequests.add(id);
    if (linked) {
      throw const PostgrestException(message: 'Linked insurer', code: '23503');
    }
    if (!matchesDelete) return false;
    insurers.removeWhere((insurer) => insurer.id == id);
    return true;
  }
}
