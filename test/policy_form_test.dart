import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insure_sathi/features/portfolio/policy_detail_screen.dart';
import 'package:insure_sathi/features/portfolio/policy_form_screen.dart';
import 'package:insure_sathi/features/portfolio/policy_repository.dart';
import 'package:insure_sathi/features/portfolio/portfolio_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('active policy search reuses the loaded list across tab visits', (
    tester,
  ) async {
    const label = 'Search by name or policy number';
    final repository = _TestPolicyRepository()
      ..activePolicies.addAll(const [
        ActivePolicy(
          id: 'first',
          policyNumber: 'LIFE.123',
          policyholderName: 'Ananya Rao',
        ),
        ActivePolicy(id: 'second', policyNumber: 'LIFE-123'),
      ])
      ..archivedPolicies.add(
        const ActivePolicy(id: 'archived', policyNumber: 'OLD-123'),
      );
    await _openPortfolioTab(tester, repository, 'Active');

    await _enter(tester, label, ' rAO ');
    expect(find.text('LIFE.123'), findsOneWidget);
    expect(find.text('LIFE-123'), findsNothing);

    await _enter(tester, label, 'fe-12');
    expect(find.text('LIFE-123'), findsOneWidget);
    expect(find.text('LIFE.123'), findsNothing);

    await _enter(tester, label, '.12');
    expect(find.text('LIFE.123'), findsOneWidget);
    expect(find.text('LIFE-123'), findsNothing);

    await _enter(tester, label, 'OLD-123');
    expect(find.text('No matching active policies.'), findsOneWidget);
    await _tapVisible(tester, find.byTooltip('Clear search'));
    expect(find.text('LIFE.123'), findsOneWidget);
    expect(find.text('LIFE-123'), findsOneWidget);

    await _tapVisible(tester, _tab('Archived'));
    expect(_field(label), findsNothing);
    expect(find.text('OLD-123'), findsOneWidget);
    await _tapVisible(tester, _tab('Active'));
    expect(find.text('LIFE.123'), findsOneWidget);
    expect(repository.activePolicyLoads, 1);
  });

  testWidgets('active policy search stays applied after refresh and retry', (
    tester,
  ) async {
    const label = 'Search by name or policy number';
    final repository = _TestPolicyRepository()
      ..activePolicies.add(
        const ActivePolicy(id: 'first', policyNumber: 'A-1'),
      );
    await _openPortfolioTab(tester, repository, 'Active');
    await _enter(tester, label, 'b-2');
    expect(find.text('No matching active policies.'), findsOneWidget);

    repository.failActivePolicyLoad = true;
    await tester.drag(find.byType(ListView), const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(find.text('Could not load active policies.'), findsOneWidget);
    expect(repository.activePolicyLoads, 2);

    repository
      ..failActivePolicyLoad = false
      ..activePolicies.add(
        const ActivePolicy(id: 'second', policyNumber: 'B-2'),
      );
    await _tapVisible(tester, find.text('Retry'));
    expect(find.text('B-2'), findsOneWidget);
    expect(find.text('A-1'), findsNothing);
    expect(repository.activePolicyLoads, 3);
  });

  testWidgets('a policy moves between Active and Archived through its menu', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 720);
    addTearDown(tester.view.reset);
    final repository = _TestPolicyRepository()
      ..activePolicies.add(
        const ActivePolicy(id: 'policy-id', policyNumber: 'P-01'),
      )
      ..detailsResponse = Future.value({
        'policy_number': 'P-01',
        'record_status': 'approved',
        'next_premium_due_date': '2027-01-01',
        'nominees': [],
        'riders': [],
      });
    await _openPortfolioTab(tester, repository, 'Active');
    await _enter(tester, 'Search by name or policy number', 'p-01');
    expect(repository.activePolicyLoads, 1);
    final row = find.widgetWithText(InkWell, 'P-01');
    final menu = find.byTooltip('Policy actions');
    final archiveItem = find.text('Archive policy');
    final archiveButton = find.widgetWithText(FilledButton, 'Archive');

    await _tapVisible(tester, row);
    await _tapVisible(tester, menu);
    await _tapVisible(tester, archiveItem);
    expect(find.text('Archive policy?'), findsOneWidget);
    expect(find.textContaining('You can restore it'), findsOneWidget);
    final confirmStyle = tester.widget<FilledButton>(archiveButton).style;
    expect(
      confirmStyle?.backgroundColor?.resolve({}),
      Theme.of(tester.element(archiveButton)).colorScheme.error,
    );
    await _tapVisible(tester, find.text('Cancel'));
    expect(repository.policyArchiveRequests, isEmpty);

    await _tapVisible(tester, menu);
    await _tapVisible(tester, archiveItem);
    await _tapVisible(tester, archiveButton);
    expect(repository.policyArchiveRequests, [('policy-id', true)]);
    expect(find.text('No active policies yet.'), findsOneWidget);
    expect(repository.activePolicyLoads, 2);

    await _tapVisible(tester, _tab('Archived'));
    await _tapVisible(tester, row);
    expect(find.widgetWithText(AppBar, 'Policy Details'), findsOneWidget);
    expect(find.text('Archived'), findsOneWidget);
    expect(find.text('Next Premium Due Date'), findsNothing);
    await _tapVisible(tester, menu);
    await _tapVisible(tester, find.text('Restore policy'));
    expect(repository.policyArchiveRequests, [
      ('policy-id', true),
      ('policy-id', false),
    ]);
    expect(find.text('No archived policies yet.'), findsOneWidget);
    expect(repository.activePolicyLoads, 2);
    await _tapVisible(tester, _tab('Active'));
    expect(row, findsOneWidget);
    expect(repository.activePolicyLoads, 3);
  });

  testWidgets('draft deletion confirms and can be retried after an error', (
    tester,
  ) async {
    final failure = Completer<void>();
    final repository = _TestPolicyRepository()
      ..draft = {'id': 'draft-id', 'policy_number': 'DRAFT-01'}
      ..draftDeleteResponse = failure.future;
    await _openPortfolioTab(tester, repository, 'Drafts');
    final deleteDraft = find.byWidgetPredicate(
      (widget) =>
          widget is IconButton && widget.tooltip == 'Delete draft DRAFT-01',
    );
    final confirm = find.widgetWithText(TextButton, 'Delete');
    final draft = find.widgetWithText(ListTile, 'DRAFT-01');

    await _tapVisible(tester, deleteDraft);
    expect(find.text('Delete draft?'), findsOneWidget);
    expect(find.textContaining('“DRAFT-01”'), findsOneWidget);
    await _tapVisible(tester, find.text('Cancel'));
    expect(repository.draftDeleteRequests, isEmpty);
    expect(draft, findsOneWidget);

    await _tapVisible(tester, deleteDraft);
    await tester.tap(confirm);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(repository.draftDeleteRequests, ['draft-id']);
    expect(tester.widget<ListTile>(draft).onTap, isNull);
    expect(tester.widget<IconButton>(deleteDraft).onPressed, isNull);

    failure.completeError(StateError('Delete unavailable'));
    await tester.pumpAndSettle();
    expect(find.text('Could not delete the draft. Try again.'), findsOneWidget);
    expect(draft, findsOneWidget);

    repository.draftDeleteResponse = null;
    await _tapVisible(tester, deleteDraft);
    await _tapVisible(tester, confirm);
    expect(repository.draftDeleteRequests, ['draft-id', 'draft-id']);
    expect(draft, findsNothing);
    expect(find.text('No saved drafts yet.'), findsOneWidget);
    expect(find.text('Draft deleted.'), findsOneWidget);
  });

  testWidgets('the draft menu shows progress and allows retry for New Draft', (
    tester,
  ) async {
    final failedLoad = Completer<PolicyDraftOptions>();
    final repository = _TestPolicyRepository()
      ..optionsResponse = failedLoad.future;
    await _openPortfolioTab(tester, repository, 'Drafts');
    final newDraft = find.byWidgetPredicate(
      (widget) => widget is IconButton && widget.tooltip == 'Draft actions',
    );
    final createDraft = find.ancestor(
      of: find.text('Create new draft'),
      matching: find.byWidgetPredicate((widget) => widget is FilledButton),
    );
    final progress = find.byType(CircularProgressIndicator);

    await _tapVisible(tester, newDraft);
    await tester.tap(find.text('New Draft'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.descendant(of: newDraft, matching: progress), findsOneWidget);
    expect(progress, findsOneWidget);
    expect(tester.widget<IconButton>(newDraft).onPressed, isNull);
    expect(tester.widget<FilledButton>(createDraft).onPressed, isNull);

    failedLoad.completeError(
      StateError('Options unavailable'),
      StackTrace.empty,
    );
    await tester.pumpAndSettle();
    expect(progress, findsNothing);
    expect(
      find.textContaining('Could not load the policy form'),
      findsOneWidget,
    );

    final retry = Completer<PolicyDraftOptions>();
    repository.optionsResponse = retry.future;
    await tester.tap(createDraft);
    await tester.pump();
    expect(
      find.descendant(of: createDraft, matching: progress),
      findsOneWidget,
    );
    retry.complete(const PolicyDraftOptions());
    await tester.pumpAndSettle();
    expect(find.byType(PolicyFormScreen), findsOneWidget);
  });

  testWidgets('only the selected active policy shows progress while opening', (
    tester,
  ) async {
    final missingDetails = Completer<Map<String, dynamic>?>();
    final repository = _TestPolicyRepository()
      ..detailsResponse = missingDetails.future
      ..activePolicies.addAll(const [
        ActivePolicy(id: 'first', policyNumber: 'POLICY-01'),
        ActivePolicy(id: 'second', policyNumber: 'POLICY-02'),
      ]);
    await _openPortfolioTab(tester, repository, 'Active');
    final firstPolicy = find.widgetWithText(InkWell, 'POLICY-01');
    final secondPolicy = find.widgetWithText(InkWell, 'POLICY-02');
    final progress = find.byType(CircularProgressIndicator);

    await tester.tap(firstPolicy);
    await tester.tap(secondPolicy);
    await tester.pump();
    expect(repository.detailRequests, ['first']);
    expect(
      find.descendant(of: firstPolicy, matching: progress),
      findsOneWidget,
    );
    expect(progress, findsOneWidget);
    expect(tester.widget<InkWell>(secondPolicy).onTap, isNull);

    missingDetails.complete(null);
    await tester.pumpAndSettle();
    expect(progress, findsNothing);
    expect(
      find.textContaining('Could not load policy details'),
      findsOneWidget,
    );

    final retry = Completer<Map<String, dynamic>?>();
    repository.detailsResponse = retry.future;
    await tester.tap(secondPolicy);
    await tester.pump();
    expect(
      find.descendant(of: secondPolicy, matching: progress),
      findsOneWidget,
    );
    retry.complete(const {
      'policy_number': 'POLICY-02',
      'next_premium_due_date': '2027-02-28',
      'nominees': [],
      'riders': [],
    });
    await tester.pumpAndSettle();
    expect(repository.detailRequests, ['first', 'second']);
    expect(find.byType(PolicyDetailScreen), findsOneWidget);
    expect(find.text('28/2/2027'), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(progress, findsNothing);
    expect(tester.widget<InkWell>(secondPolicy).onTap, isNotNull);
  });

  testWidgets('active policy shows saved life details and the total premium', (
    tester,
  ) async {
    const policy = {
      'insurance_type': 'life',
      'installment_premium_inr': 1500.25,
      'premium_installment_total_inr': '1581.07',
      'life_policy_details': {
        'policy_term_months': 246,
        'premium_paying_term_months': 120,
        'maturity_date': '2044-02-29',
        'basic_sum_assured_inr': 1234567.89,
      },
      'nominees': [],
      'riders': [
        {'name': 'Accident cover', 'installment_premium_inr': '50.10'},
        {'name': 'Term rider', 'installment_premium_inr': 30.72},
      ],
    };
    await tester.pumpWidget(
      const MaterialApp(home: PolicyDetailScreen(policy: policy)),
    );
    expect(find.text('20 years 6 months'), findsOneWidget);
    expect(find.text('10 years'), findsOneWidget);
    expect(find.text('29/2/2044'), findsOneWidget);
    expect(find.text('₹ 12,34,567.89'), findsOneWidget);
    final base = find.widgetWithText(Row, 'Base Premium Amount');
    final total = find.widgetWithText(Row, 'Total Premium Amount');
    final baseAmount = find.text('₹ 1,500.25');
    expect(find.descendant(of: base, matching: baseAmount), findsOneWidget);
    expect(
      find.descendant(of: total, matching: find.text('Rs. 1,581.07')),
      findsOneWidget,
    );
    expect(tester.getRect(base).bottom, lessThan(tester.getRect(total).top));

    await tester.pumpWidget(
      MaterialApp(
        home: PolicyDetailScreen(
          policy: {
            ...policy,
            'riders': [],
            'premium_installment_total_inr': '1500.25',
          },
        ),
      ),
    );
    expect(
      find.descendant(of: total, matching: find.text('Rs. 1,500.25')),
      findsOneWidget,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: PolicyDetailScreen(
          policy: {...policy, 'premium_installment_total_inr': null},
        ),
      ),
    );
    expect(
      find.descendant(of: total, matching: find.text('—')),
      findsOneWidget,
    );
  });

  testWidgets('the policyholder phone opens the dialer or a WhatsApp reminder', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 720);
    addTearDown(tester.view.reset);
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final launches = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      expect(call.method, 'launch');
      launches.add((call.arguments as Map)['url'] as String);
      return true;
    });

    Future<void> showPolicy({String? dueDate}) => tester.pumpWidget(
      MaterialApp(
        home: PolicyDetailScreen(
          policy: {
            'policy_number': 'P/01',
            'policyholder_name': 'Asha Rao',
            'policyholder_phone': '98765 43210',
            'premium_installment_total_inr': '1581.07',
            'next_premium_due_date': dueDate,
            'nominees': [],
            'riders': [],
          },
        ),
      ),
    );

    await showPolicy(dueDate: '2027-02-28');
    final phone = find.text('98765 43210');
    final phoneRect = tester.getRect(phone);
    final phoneLabel = find.text('Phone');
    final tapTarget = find.ancestor(of: phone, matching: find.byType(InkWell));
    expect(tester.getSize(tapTarget).height, greaterThanOrEqualTo(48));
    expect(tester.getTopLeft(phoneLabel).dy, phoneRect.top);
    expect(
      phoneRect.top - tester.getBottomLeft(find.text('Date of Birth')).dy,
      closeTo(12, 4),
    );
    expect(
      tester.getTopLeft(find.text('Email')).dy - phoneRect.bottom,
      closeTo(12, 4),
    );
    await _tapVisible(tester, phoneLabel);
    expect(launches, isEmpty);
    await _tapVisible(tester, find.text('Call'));
    expect(launches.single, 'tel:+919876543210');

    await _tapVisible(tester, phone);
    await _tapVisible(tester, find.text('Message on WhatsApp'));
    final whatsapp = Uri.parse(launches.last);
    expect(whatsapp.host, 'wa.me');
    expect(whatsapp.path, '/919876543210');
    expect(
      whatsapp.queryParameters['text'],
      'Hi Asha, your premium of Rs. 1,581.07 for policy number P/01 is due '
      'on 28/2/2027. Please ignore if already paid. Thank you.',
    );

    await showPolicy();
    await _tapVisible(tester, phone);
    await _tapVisible(tester, find.text('Message on WhatsApp'));
    expect(launches.last, 'https://wa.me/919876543210');
  });

  testWidgets('the insurer website opens externally and reports launch failure', (
    tester,
  ) async {
    const website = 'https://insurer.example/contact?ref=policy';
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final launches = <MethodCall>[];
    var canOpen = true;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      launches.add(call);
      return canOpen;
    });

    Future<void> showPolicy(String websiteUrl) => tester.pumpWidget(
      MaterialApp(
        home: PolicyDetailScreen(
          policy: {
            'insurer': {'name': 'Sample Insurance', 'website_url': websiteUrl},
            'nominees': [],
            'riders': [],
          },
        ),
      ),
    );

    await showPolicy(website);
    final link = find.text(website);
    await _tapVisible(tester, link);
    expect(launches.single.method, 'launch');
    expect(launches.single.arguments, containsPair('url', website));
    expect(launches.single.arguments, containsPair('useWebView', false));

    const error = 'Could not open the insurer website.';
    expect(find.text(error), findsNothing);
    canOpen = false;
    await _tapVisible(tester, link);
    expect(find.text(error), findsOneWidget);

    const nonWebsite = 'tel:+1234';
    await showPolicy(nonWebsite);
    expect(find.text(nonWebsite), findsOneWidget);
    expect(
      find.ancestor(of: find.text(nonWebsite), matching: find.byType(InkWell)),
      findsNothing,
    );
  });

  testWidgets(
    'a digits-only policy number is enough to save and reopen a draft',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.reset);
      final repository = _TestPolicyRepository();
      await _openPortfolioTab(tester, repository, 'Drafts');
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
      expect(find.text('Select the nominee’s relationship.'), findsOneWidget);
      expect(find.text('Enter the basic sum assured.'), findsOneWidget);
      expect(repository.saves, isEmpty);

      for (final invalidNumber in ['DRAFT-01', '12.34']) {
        await _enter(tester, 'Policy Number', invalidNumber);
        await _tapVisible(tester, find.text('Save Draft'));
        expect(
          find.text('Policy number must contain only digits.'),
          findsOneWidget,
        );
        expect(repository.saves, isEmpty);
      }

      await _enter(tester, 'Policy Number', '  000123  ');
      await _enter(tester, 'Full Name', 'Incomplete nominee');
      await _enter(tester, 'Premium Amount (₹)', '.');
      for (final invalidDay in ['0', '32', '100', '1.5']) {
        await _enter(tester, 'Premium Due Date', invalidDay);
        await _tapVisible(tester, find.text('Save Draft'));
        expect(find.text('Enter a date from 1 to 31.'), findsOneWidget);
        expect(repository.saves, isEmpty);
      }
      await _enter(tester, 'Premium Due Date', '31');
      await _tapVisible(tester, find.text('Add Rider'));
      await _enter(tester, 'Rider Name', 'Incomplete rider');
      await tester.tap(find.text('Save Draft'));
      await tester.pumpAndSettle();

      expect(repository.saves, [PolicySaveMode.draft]);
      expect(repository.lastSaved?['policy_number'], '000123');
      expect(find.text('000123'), findsOneWidget);
      expect(find.byType(PolicyFormScreen), findsNothing);

      final options = await repository.loadOptions();
      final reopening = Completer<PolicyDraftOptions>();
      repository.optionsResponse = reopening.future;
      final savedDraft = find.widgetWithText(ListTile, '000123');
      final progress = find.byType(CircularProgressIndicator);
      await tester.tap(savedDraft);
      await tester.pump();
      expect(
        find.descendant(of: savedDraft, matching: progress),
        findsOneWidget,
      );
      expect(progress, findsOneWidget);
      expect(tester.widget<ListTile>(savedDraft).onTap, isNull);

      reopening.complete(options);
      await tester.pumpAndSettle();
      expect(progress, findsNothing);
      expect(repository.lastSaved?['premium_due_day'], 31);
      expect(
        tester.widget<TextField>(_field('Premium Due Date')).controller!.text,
        '31',
      );
      expect(
        tester.widget<TextField>(_field('Full Name')).controller!.text,
        'Incomplete nominee',
      );
      expect(
        tester.widget<TextField>(_field('Premium Amount (₹)')).controller!.text,
        '.',
      );
      expect(
        tester.widget<TextField>(_field('Rider Name')).controller!.text,
        'Incomplete rider',
      );
      expect(
        tester
            .widget<TextField>(_field('Installment Premium (₹)'))
            .controller!
            .text,
        isEmpty,
      );
    },
  );

  testWidgets('drafts keep saved nominee relationships', (tester) async {
    final repository = _TestPolicyRepository()
      ..draft = {
        'id': 'older-draft',
        'policy_number': '100003',
        'policy_nominees': [
          {'full_name': 'Sample Nominee', 'relationship': 'Family friend'},
        ],
      };
    final draft = find.text('100003');
    final relationship = find.widgetWithText(
      DropdownButtonFormField<String>,
      'Relationship',
    );
    await _openPortfolioTab(tester, repository, 'Drafts');
    await _tapVisible(tester, draft);
    expect(
      tester.widget<DropdownButtonFormField<String>>(relationship).initialValue,
      'Family friend',
    );
    await _tapVisible(tester, find.text('Save Draft'));
    expect(
      (repository.lastSaved!['policy_nominees'] as List).single['relationship'],
      'Family friend',
    );

    await _tapVisible(tester, draft);
    await _tapVisible(tester, relationship);
    await _tapVisible(tester, find.text('Daughter').last);
    await _tapVisible(tester, find.text('Save Draft'));
    expect(
      (repository.lastSaved!['policy_nominees'] as List).single['relationship'],
      'Daughter',
    );

    await _tapVisible(tester, draft);
    expect(
      tester.widget<DropdownButtonFormField<String>>(relationship).initialValue,
      'Daughter',
    );
  });

  testWidgets('Save Policy validates terms before moving the draft to Active', (
    tester,
  ) async {
    const holder = Policyholder(id: 'holder-id', name: 'Sample Policyholder');
    final repository = _TestPolicyRepository()
      ..holders.add(holder)
      ..draft = {
        'id': 'draft-id',
        'policy_number': '100001',
        'insurance_type': 'life',
        'insurer_id': 'insurer-id',
        'coverage_start_date': '2024-01-31',
        'installment_premium_inr': 1500,
        'premium_frequency': 'annual',
        'next_premium_due_date': '2025-01-31',
        'selected_policyholder': holder,
        'policy_riders': [
          {'name': 'Accident cover', 'installment_premium_inr': '50.25'},
        ],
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
    await _openPortfolioTab(tester, repository, 'Active');
    expect(find.text('No active policies yet.'), findsOneWidget);
    expect(repository.activePolicyLoads, 1);
    await _tapVisible(tester, _tab('Drafts'));
    await tester.tap(find.text('100001'));
    await tester.pumpAndSettle();
    expect(find.text('Rider coverage starts on 2024-01-31.'), findsOneWidget);
    expect(
      tester.widget<TextField>(_field('Premium Due Date')).controller!.text,
      '31',
    );

    await tester.tap(find.text('Save Policy'));
    await tester.pumpAndSettle();
    expect(
      find.text('The premium paying term cannot exceed the policy term.'),
      findsOneWidget,
    );
    expect(repository.saves, isEmpty);

    await _enter(tester, 'Premium Paying Term (years)', '8');
    await _enter(tester, 'Installment Premium (₹)', '-50.25');
    await tester.tap(find.text('Save Policy'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(_field('Installment Premium (₹)'))
          .controller!
          .text,
      '-50.25',
    );
    expect(repository.saves, isEmpty);

    await _tapVisible(tester, find.byTooltip('Remove rider 1'));
    await _enter(tester, 'Premium Due Date', '32');
    await tester.tap(find.text('Save Policy'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a date from 1 to 31.'), findsOneWidget);
    expect(repository.saves, isEmpty);

    await _enter(tester, 'Premium Due Date', '1');
    await _tapVisible(tester, find.text('Save Policy'));
    expect(repository.saves, isEmpty);
    await _tapVisible(tester, find.text('Keep Editing'));
    expect(repository.saves, isEmpty);
    expect(find.byType(PolicyFormScreen), findsOneWidget);

    await _tapVisible(tester, find.text('Save Policy'));
    await _tapVisible(tester, find.text('Save as Draft'));
    expect(repository.saves, [PolicySaveMode.draft]);
    await _tapVisible(tester, find.text('100001'));

    await _tapVisible(tester, find.text('Save Policy'));
    await _tapVisible(tester, find.text('Confirm Save'));
    expect(repository.saves, [PolicySaveMode.draft, PolicySaveMode.approved]);
    expect(repository.lastSaved?['premium_paying_term_months'], 96);
    expect(repository.lastSaved?['coverage_end_date'], '2034-01-31');
    expect(repository.lastSaved?['premium_due_day'], 1);
    expect(repository.lastSaved?['next_premium_due_date'], '2025-01-31');
    expect(repository.lastSaved?['policyholder_id'], 'holder-id');
    expect(repository.lastSaved?['policy_riders'], isEmpty);
    expect(find.byType(PolicyFormScreen), findsNothing);
    expect(find.text('Policy saved.'), findsOneWidget);
    await _enter(tester, 'Search by name or policy number', '00001');
    expect(find.text('100001'), findsOneWidget);
    expect(repository.activePolicyLoads, 2);

    await tester.tap(_tab('Drafts'));
    await tester.pumpAndSettle();
    expect(find.text('No saved drafts yet.'), findsOneWidget);
  });

  testWidgets(
    'a holder created from legacy prefill can be reused after discarding the draft edits',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 640);
      addTearDown(tester.view.reset);
      final repository = _TestPolicyRepository()
        ..draft = {
          'id': 'older-draft',
          'policy_number': 'OLD-01',
          'policyholder_prefill': {
            'policyholder_name': 'Priya Example',
            'policyholder_address': 'Example address',
          },
        };
      await _openPortfolioTab(tester, repository, 'Drafts');
      await _tapVisible(tester, find.text('OLD-01'));
      await _tapVisible(tester, find.text('Add Policyholder'));
      await _tapVisible(tester, find.text('Add New'));
      expect(
        tester.widget<TextField>(_field('Name')).controller!.text,
        'Priya Example',
      );
      expect(
        tester.widget<TextField>(_field('Address')).controller!.text,
        'Example address',
      );
      await _tapVisible(tester, find.text('Save & Select'));
      expect(
        find.text('Enter a phone number or email address.'),
        findsOneWidget,
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pumpAndSettle();
      await _enter(tester, 'Email', 'priya@example.invalid');
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text('Save & Select'));
      expect(find.text('Priya Example'), findsOneWidget);
      final holderId = repository.holders.single.id;
      await _tapVisible(tester, find.text('Cancel'));
      await _tapVisible(tester, find.text('Discard'));
      expect(repository.saves, isEmpty);

      await _tapVisible(tester, find.byTooltip('Draft actions'));
      await _tapVisible(tester, find.text('New Draft'));
      await _enter(tester, 'Policy Number', '100002');
      await _tapVisible(tester, find.text('Add Policyholder'));
      await _enter(tester, 'Search by name', ' RIYA ');
      await _tapVisible(tester, find.text('Priya Example'));
      await _tapVisible(tester, find.text('Save Draft'));
      expect(repository.lastSaved?['policyholder_id'], holderId);
      expect(repository.lastSaved?['premium_due_day'], isNull);
      await _tapVisible(tester, find.text('100002'));
      expect(find.text('Priya Example'), findsOneWidget);
      await _tapVisible(tester, find.text('Change'));
      await _tapVisible(tester, find.widgetWithText(TextButton, 'Cancel').last);
      expect(find.text('Priya Example'), findsOneWidget);
      await _tapVisible(tester, find.text('Clear'));
      await _tapVisible(tester, find.text('Save Draft'));
      expect(repository.lastSaved?['policyholder_id'], isNull);
      expect(repository.holders, hasLength(1));
    },
  );
}

Finder _field(String label) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == label,
);

Finder _tab(String label) => find.bySemanticsLabel(label);

Future<void> _enter(WidgetTester tester, String label, String value) async {
  final field = _field(label);
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
  await tester.pumpAndSettle();
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _openPortfolioTab(
  WidgetTester tester,
  _TestPolicyRepository repository,
  String tab,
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
  await tester.tap(_tab(tab));
  await tester.pumpAndSettle();
}

class _TestPolicyRepository extends Fake implements PolicyRepository {
  final saves = <PolicySaveMode>[];
  final holders = <Policyholder>[];
  final activePolicies = <ActivePolicy>[];
  final archivedPolicies = <ActivePolicy>[];
  final policyArchiveRequests = <(String, bool)>[];
  final detailRequests = <String>[];
  final draftDeleteRequests = <String>[];
  int activePolicyLoads = 0;
  bool failActivePolicyLoad = false;
  Map<String, dynamic>? draft;
  Map<String, dynamic>? lastSaved;
  Future<PolicyDraftOptions>? optionsResponse;
  Future<Map<String, dynamic>?>? detailsResponse;
  Future<void>? draftDeleteResponse;

  @override
  Future<PolicyDraftOptions> loadOptions() =>
      optionsResponse ??
      Future.value(
        const PolicyDraftOptions(
          insurers: [(id: 'insurer-id', name: 'Sample Insurer')],
        ),
      );

  @override
  Future<List<Map<String, dynamic>>> listDrafts() async => [?draft];

  @override
  Future<bool> deleteDraft(String id) async {
    draftDeleteRequests.add(id);
    final response = draftDeleteResponse;
    if (response != null) await response;
    if (draft?['id'] != id) return false;
    draft = null;
    return true;
  }

  @override
  Future<List<ActivePolicy>> listActive() async {
    activePolicyLoads++;
    if (failActivePolicyLoad) throw StateError('Active policies unavailable');
    return List.of(activePolicies);
  }

  @override
  Future<List<ActivePolicy>> listArchived() async => archivedPolicies;

  @override
  Future<PortfolioOverview> getPortfolioOverview() async => PortfolioOverview(
    asOf: DateTime.utc(2026, 12, 10),
    dueThisMonthInr: '0.00',
    collectedThisMonthInr: '0.00',
    collectedLastMonthInr: '0.00',
    activePolicyCount: activePolicies.length,
    upcomingDues: const [],
  );

  @override
  Future<bool> setPolicyArchived(String id, {required bool archived}) async {
    policyArchiveRequests.add((id, archived));
    final source = archived ? activePolicies : archivedPolicies;
    final policy = source.firstWhere((policy) => policy.id == id);
    source.remove(policy);
    (archived ? archivedPolicies : activePolicies).add(policy);
    return true;
  }

  @override
  Future<Map<String, dynamic>?> getActivePolicyDetails(String policyId) {
    detailRequests.add(policyId);
    return detailsResponse!;
  }

  @override
  Future<Map<String, dynamic>?> getArchivedPolicyDetails(
    String policyId,
  ) async {
    final details = await getActivePolicyDetails(policyId);
    return details == null ? null : {...details, 'record_status': 'archived'};
  }

  @override
  Future<List<Policyholder>> listPolicyholders() async => holders;

  @override
  Future<Policyholder> createPolicyholder(
    String id,
    Map<String, String> details,
  ) async {
    final holder = Policyholder(
      id: id,
      name: details['policyholder_name']!,
      email: details['policyholder_email'],
    );
    holders.add(holder);
    return holder;
  }

  @override
  Future<bool> save(
    String id,
    Map<String, dynamic> data,
    PolicySaveMode mode,
  ) async {
    saves.add(mode);
    lastSaved = data;
    if (mode == PolicySaveMode.draft) {
      draft = {
        ...data,
        'id': id,
        'selected_policyholder': holders
            .where((holder) => holder.id == data['policyholder_id'])
            .firstOrNull,
      };
    } else {
      draft = null;
      activePolicies.add(
        ActivePolicy(id: id, policyNumber: data['policy_number'] as String),
      );
    }
    return true;
  }
}
