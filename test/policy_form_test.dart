import 'package:flutter_test/flutter_test.dart';
import 'package:insure_sathi/features/portfolio/policy_form_screen.dart';
import 'package:insure_sathi/features/portfolio/policy_repository.dart';
import 'package:insure_sathi/features/portfolio/portfolio_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'a policy number is enough to save and reopen an unfinished draft',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.reset);
      final repository = _TestPolicyRepository();
      await _openDrafts(tester, repository);
      await tester.tap(find.text('Create new draft'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save Draft'));
      await tester.pumpAndSettle();
      expect(find.text('Policy number is required.'), findsOneWidget);
      expect(find.text('Enter the nominee’s full name.'), findsNothing);
      expect(repository.saves, isEmpty);

      await tester.tap(find.text('Save Policy'));
      await tester.pumpAndSettle();
      expect(find.text('Select an insurer.'), findsOneWidget);
      expect(find.text('Enter the nominee’s full name.'), findsOneWidget);
      expect(find.text('Enter the basic sum assured.'), findsOneWidget);
      expect(repository.saves, isEmpty);

      await _enter(tester, 'Policy Number', '  DRAFT-01  ');
      await _enter(tester, 'Full Name', 'Incomplete nominee');
      await _enter(tester, 'Premium Amount (₹)', 'unfinished');
      await tester.tap(find.text('Save Draft'));
      await tester.pumpAndSettle();

      expect(repository.saves, [PolicySaveMode.draft]);
      expect(find.text('DRAFT-01'), findsOneWidget);
      expect(find.byType(PolicyFormScreen), findsNothing);
      await tester.tap(find.text('DRAFT-01'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(_field('Full Name')).controller!.text,
        'Incomplete nominee',
      );
      expect(
        tester.widget<TextField>(_field('Premium Amount (₹)')).controller!.text,
        'unfinished',
      );
    },
  );

  testWidgets('Save Policy validates terms before moving the draft to Active', (
    tester,
  ) async {
    final repository = _TestPolicyRepository()
      ..draft = {
        'id': 'draft-id',
        'policy_number': 'POLICY-01',
        'insurance_type': 'life',
        'insurer_id': 'insurer-id',
        'coverage_start_date': '2024-01-31',
        'installment_premium_inr': 1500,
        'premium_frequency': 'annual',
        'next_premium_due_date': '2025-01-31',
        'policyholder_name': 'Sample Policyholder',
        'policyholder_email': 'holder@example.invalid',
        'basic_sum_assured_inr': 100000,
        'policy_term_months': 120,
        'premium_paying_term_months': 132,
        'policy_nominees': [
          {
            'id': 'nominee-id',
            'full_name': 'Sample Nominee',
            'relationship': 'Spouse',
            'date_of_birth': '1993-03-12',
          },
        ],
      };
    await _openDrafts(tester, repository);
    await tester.tap(find.text('POLICY-01'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save Policy'));
    await tester.pumpAndSettle();
    expect(
      find.text('The premium paying term cannot exceed the policy term.'),
      findsOneWidget,
    );
    expect(repository.saves, isEmpty);

    await _enter(tester, 'Premium Paying Term (years)', '8');
    await tester.tap(find.text('Save Policy'));
    await tester.pumpAndSettle();
    expect(repository.saves, [PolicySaveMode.approved]);
    expect(repository.lastSaved?['premium_paying_term_months'], 96);
    expect(repository.lastSaved?['coverage_end_date'], '2034-01-31');
    expect(find.byType(PolicyFormScreen), findsNothing);
    expect(find.text('Policy saved.'), findsOneWidget);
    expect(find.text('POLICY-01'), findsOneWidget);

    await tester.tap(find.text('Drafts'));
    await tester.pumpAndSettle();
    expect(find.text('No saved drafts yet.'), findsOneWidget);
  });
}

Finder _field(String label) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == label,
);

Future<void> _enter(WidgetTester tester, String label, String value) async {
  final field = _field(label);
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
  await tester.pumpAndSettle();
}

Future<void> _openDrafts(
  WidgetTester tester,
  _TestPolicyRepository repository,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: PortfolioScreen(
        onOpenProfile: () {},
        onOpenInsurerInfo: () {},
        onOpenPlanInfo: () {},
        onSignOut: () async {},
        createPolicyRepository: () => repository,
      ),
    ),
  );
  await tester.tap(find.text('Drafts'));
  await tester.pumpAndSettle();
}

class _TestPolicyRepository extends Fake implements PolicyRepository {
  final saves = <PolicySaveMode>[];
  Map<String, dynamic>? draft;
  Map<String, dynamic>? lastSaved;
  ActivePolicy? active;

  @override
  Future<PolicyDraftOptions> loadOptions() async => const PolicyDraftOptions(
    insurers: [(id: 'insurer-id', name: 'Sample Insurer')],
  );

  @override
  Future<List<Map<String, dynamic>>> listDrafts() async => [?draft];

  @override
  Future<List<ActivePolicy>> listActive() async => [?active];

  @override
  Future<bool> save(
    String id,
    Map<String, dynamic> data,
    PolicySaveMode mode,
  ) async {
    saves.add(mode);
    lastSaved = data;
    if (mode == PolicySaveMode.draft) {
      draft = {...data, 'id': id};
    } else {
      draft = null;
      active = ActivePolicy(policyNumber: data['policy_number'] as String);
    }
    return true;
  }
}
