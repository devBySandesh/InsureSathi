import 'dart:async';

import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:insure_sathi/features/portfolio/policy_detail_screen.dart';
import 'package:insure_sathi/features/portfolio/policy_repository.dart';
import 'package:insure_sathi/features/portfolio/portfolio_screen.dart';
import 'package:insure_sathi/features/portfolio/upcoming_dues_tab.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('filter starts at 15 days and a late load cannot undo 7 days', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    addTearDown(tester.view.reset);
    final longWindow = Completer<List<PremiumDue>>();
    final due = _due('07', 9);
    final dues = [due, for (var i = 1; i <= 9; i++) _due('next-$i', 9)];
    final repository = _DuesRepository(
      load: (days) => days == 15 ? longWindow.future : Future.value(dues),
    );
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
    expect(repository.windows, [15]);
    await tester.tap(find.byTooltip('Filter upcoming dues (15 days selected)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(
      find.widgetWithText(CheckedPopupMenuItem<int>, 'Due in 7 days'),
    );
    await tester.pumpAndSettle();

    longWindow.complete([_due('15', 18)]);
    await tester.pumpAndSettle();
    expect(repository.windows, [15, 7]);
    expect(find.text('P-15'), findsNothing);
    expect(find.text('P-07'), findsOneWidget);
    final hint = find.text('Swipe left/right to mark as paid');
    expect(hint, findsOneWidget);
    expect(
      tester.getBottomLeft(hint).dy,
      lessThanOrEqualTo(tester.getTopLeft(find.byType(ListView)).dy),
    );

    final progress = find.byWidgetPredicate(
      (widget) =>
          widget is CircularProgressIndicator &&
          widget.semanticsLabel == 'Loading policy details' &&
          widget.value == null,
    );
    final rowLoad = Completer<void>();
    repository.detailsReady = rowLoad.future;
    await tester.tap(find.text('P-07'));
    await tester.pump();
    expect(progress, findsOneWidget);
    expect(find.byType(PolicyDetailScreen), findsNothing);
    rowLoad.complete();
    await tester.pumpAndSettle();
    expect(repository.opened, ['07']);
    expect(find.byType(PolicyDetailScreen), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(progress, findsNothing);
    expect(
      find.byTooltip('Filter upcoming dues (7 days selected)'),
      findsOneWidget,
    );

    final infoLoad = Completer<void>();
    repository.detailsReady = infoLoad.future;
    final infoIcon = find.descendant(
      of: find.byKey(ValueKey((due.policyId, due.dueOn))),
      matching: find.byIcon(Icons.info_outline),
    );
    expect(infoIcon, findsOneWidget);
    await tester.tap(find.byTooltip('Open policy details for P-07'));
    await tester.pump();
    expect(progress, findsOneWidget);
    expect(infoIcon, findsNothing);
    infoLoad.complete();
    await tester.pumpAndSettle();
    expect(repository.opened, ['07', '07']);
    expect(repository.confirmations, isEmpty);
    expect(find.byType(PolicyDetailScreen), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    final lastDue = find.byKey(ValueKey((dues.last.policyId, dues.last.dueOn)));
    final navigation = tester.getRect(find.byType(BackdropFilter));
    expect(tester.getBottomLeft(lastDue).dy, lessThan(navigation.top));
    expect(
      navigation.bottom,
      lessThan(tester.view.physicalSize.height - tester.view.padding.bottom),
    );
  });

  testWidgets(
    'countdown reaches the final minute and refreshes at IST midnight',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final due = _due('today', 9);
      final overdue = _due('past', 7);
      final repository = _DuesRepository(load: (_) async => [overdue, due]);
      final start = tester.binding.clock.now();
      final initialTime = DateTime.utc(2026, 12, 8, 18, 30);
      await _showTab(
        tester,
        repository,
        now: () =>
            initialTime.add(tester.binding.clock.now().difference(start)),
      );
      final soon = find.text('1 day left');
      final late = find.text('Overdue');
      expect(soon, findsOneWidget);
      expect(late, findsOneWidget);
      expect(tester.getTopLeft(late).dy, lessThan(tester.getTopLeft(soon).dy));
      final red = Theme.of(tester.element(late)).colorScheme.error;
      expect(tester.widget<Text>(late).style?.color, red);
      expect(tester.widget<Text>(soon).style?.color, isNot(red));

      await tester.pump(const Duration(milliseconds: 2));
      expect(find.text('23 hours left'), findsOneWidget);
      await tester.pump(const Duration(hours: 23, milliseconds: -2));
      expect(find.text('1 hour left'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 2));
      expect(find.text('59 minutes left'), findsOneWidget);
      await tester.pump(const Duration(minutes: 59, milliseconds: -2));
      expect(find.text('1 minute left'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 2));
      expect(find.text('Under 1 minute left'), findsOneWidget);
      await tester.pump(const Duration(seconds: 60));
      expect(find.text('Overdue'), findsNWidgets(2));
      expect(repository.windows, [15, 15]);
    },
  );

  testWidgets(
    'either swipe confirms the installment and success replaces its row',
    (tester) async {
      final due = _due('1', 9);
      final successor = _due('1', 12);
      var paid = false;
      final repository = _DuesRepository(
        load: (_) async => [paid ? successor : due],
        record: (_) async {
          paid = true;
          return PremiumPaymentResult.recorded;
        },
      );
      await _showTab(tester, repository);

      await tester.drag(find.text('P-1'), const Offset(-520, 0));
      await tester.pumpAndSettle();
      expect(find.text('Mark premium as paid?'), findsOneWidget);
      expect(find.text('Due 9/12/2026'), findsOneWidget);
      final holder = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Holder 1'),
      );
      expect(holder, findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('₹ 1,581.07'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(repository.confirmations, isEmpty);
      expect(find.byKey(ValueKey((due.policyId, due.dueOn))), findsOneWidget);

      await tester.drag(find.text('P-1'), const Offset(520, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Mark as paid'));
      await tester.pumpAndSettle();
      expect(repository.confirmations, [due]);
      expect(find.byKey(ValueKey((due.policyId, due.dueOn))), findsNothing);
      expect(
        find.byKey(ValueKey((successor.policyId, successor.dueOn))),
        findsOneWidget,
      );
    },
  );

  testWidgets('swipe retries the exact payment after a lost reply', (
    tester,
  ) async {
    final due = _due('1', 9);
    final pending = Completer<PremiumPaymentResult>();
    var attempts = 0;
    var settled = false;
    final repository = _DuesRepository(
      load: (_) async => settled ? [] : [due],
      record: (_) {
        if (++attempts == 1) return pending.future;
        settled = true;
        return Future.value(PremiumPaymentResult.alreadyRecorded);
      },
    );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 650);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _showTab(tester, repository, textScale: 2.0);

    await tester.drag(find.text('P-1'), const Offset(240, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Mark as paid'));
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Saving…'))
          .onPressed,
      isNull,
    );
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(AlertDialog), findsOneWidget);

    pending.completeError(StateError('Lost response'));
    await tester.pumpAndSettle();
    expect(
      find.text('Couldn’t verify the payment. Try again.'),
      findsOneWidget,
    );
    expect(find.byKey(ValueKey((due.policyId, due.dueOn))), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Mark as paid'));
    await tester.pumpAndSettle();
    expect(repository.confirmations, [due, due]);
    expect(find.byKey(ValueKey((due.policyId, due.dueOn))), findsNothing);
    expect(
      find.text('No tracked premiums due in this window.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('keyboard and screen-reader actions open payment confirmation', (
    tester,
  ) async {
    final repository = _DuesRepository(load: (_) async => [_due('1', 9)]);
    await _showTab(tester, repository);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();

    expect(find.text('Mark premium as paid?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    tester.semantics.customAction(
      find.semantics.byLabel(RegExp('Holder 1')),
      const CustomSemanticsAction(label: 'Mark as paid'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Mark premium as paid?'), findsOneWidget);
    expect(repository.confirmations, isEmpty);
  });

  testWidgets('a background refresh cannot restore the row after payment', (
    tester,
  ) async {
    final due = _due('1', 9);
    final stale = Completer<List<PremiumDue>>();
    var count = 0;
    final repository = _DuesRepository(
      load: (_) => switch (++count) {
        1 => Future.value([due]),
        2 => stale.future,
        _ => Future.error(StateError('Refresh failed')),
      },
      record: (_) async => PremiumPaymentResult.recorded,
    );
    await _showTab(tester, repository);
    await _showTab(tester, repository, revision: 1);
    expect(repository.windows, [15, 15]);

    await tester.drag(find.text('P-1'), const Offset(-520, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Mark as paid'));
    await tester.pumpAndSettle();

    stale.complete([due]);
    await tester.pumpAndSettle();
    expect(find.text('P-1'), findsNothing);
    expect(find.text('Could not load upcoming dues.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });
}

Future<void> _showTab(
  WidgetTester tester,
  PolicyRepository repository, {
  DateTime Function()? now,
  int revision = 0,
  double textScale = 1,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: UpcomingDuesTab(
          days: 15,
          policyRevision: revision,
          repository: repository,
          onOpenDetail: (_) {},
          now: now ?? DateTime.now,
        ),
      ),
    ),
  );
  await tester.pump();
}

PremiumDue _due(String id, int day) => PremiumDue(
  policyId: id,
  dueOn: DateTime.utc(2026, 12, day),
  policyholderName: 'Holder $id',
  policyNumber: 'P-$id',
  totalInr: '1581.07',
);

class _DuesRepository extends Fake implements PolicyRepository {
  _DuesRepository({required this.load, this.record});

  final Future<List<PremiumDue>> Function(int) load;
  final Future<PremiumPaymentResult> Function(PremiumDue)? record;
  final windows = <int>[];
  final opened = <String>[];
  final confirmations = <PremiumDue>[];
  Future<void>? detailsReady;

  @override
  Future<List<PremiumDue>> listUpcomingDues(int days) {
    windows.add(days);
    return load(days);
  }

  @override
  Future<Map<String, dynamic>?> getActivePolicyDetails(String policyId) async {
    opened.add(policyId);
    final ready = detailsReady;
    if (ready != null) await ready;
    return {
      'policy_number': 'P-$policyId',
      'premium_installment_total_inr': '1581.07',
      'next_premium_due_date': '2026-12-09',
      'nominees': [],
      'riders': [],
    };
  }

  @override
  Future<PremiumPaymentResult> markPremiumPaid(PremiumDue due) {
    confirmations.add(due);
    return record!(due);
  }
}
