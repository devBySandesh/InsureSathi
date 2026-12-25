import 'dart:async';

import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:insure_sathi/app/app_branding.dart';
import 'package:insure_sathi/features/portfolio/policy_detail_screen.dart';
import 'package:insure_sathi/features/portfolio/policy_repository.dart';
import 'package:insure_sathi/features/portfolio/portfolio_navigation_bar.dart';
import 'package:insure_sathi/features/portfolio/portfolio_screen.dart';
import 'package:insure_sathi/features/portfolio/premium_due_card.dart';
import 'package:insure_sathi/features/portfolio/upcoming_dues_tab.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('home shows four metrics and fits two or three preview rows', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 840);
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    addTearDown(tester.view.reset);
    final now = DateTime.now().toUtc();
    final today = DateTime.utc(now.year, now.month, now.day);
    final dues = [
      _dueOn('01', today.subtract(const Duration(days: 1))),
      _dueOn('02', today.add(const Duration(days: 2))),
      _dueOn('03', today.add(const Duration(days: 5))),
    ];
    await _showPortfolio(
      tester,
      _DuesRepository(load: (_) async => dues, overview: () => _overview(dues)),
    );
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Home'), findsOneWidget);
    expect(find.text('Premium collected this month'), findsOneWidget);
    expect(find.text('₹ 1,25,890.75'), findsOneWidget);
    expect(find.text('Premium due this month'), findsOneWidget);
    expect(find.text('₹ 4,743.21'), findsOneWidget);
    expect(find.text('Active policies'), findsOneWidget);
    expect(find.text('42'), findsOneWidget);
    expect(find.text('+27%'), findsOneWidget);
    expect(find.text('vs last month'), findsOneWidget);
    expect(find.text('₹ 98,764.00'), findsOneWidget);
    expect(find.text('November 2026'), findsOneWidget);
    expect(find.text('December 2026'), findsOneWidget);
    expect(find.text('Overdue'), findsOneWidget);
    expect(find.text('P-01'), findsOneWidget);
    expect(find.text('P-02'), findsOneWidget);
    expect(find.text('P-03'), findsNothing);

    tester.view.physicalSize = const Size(360, 1080);
    await tester.pumpAndSettle();
    expect(find.text('P-03'), findsOneWidget);
    expect(
      tester.getBottomLeft(find.text('P-03')).dy,
      lessThan(tester.getTopLeft(find.byType(PortfolioNavigationBar)).dy),
    );
  });

  testWidgets('the monthly comparison fills in after a month rollover', (
    tester,
  ) async {
    var overview = _overview(
      const [],
      asOf: DateTime.utc(2026, 12, 31),
      collectedInr: '0.00',
      lastCollectedInr: '0.00',
    );
    await _showPortfolio(
      tester,
      _DuesRepository(load: (_) async => const [], overview: () => overview),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('%'), findsNothing);
    expect(find.text('November 2026'), findsOneWidget);
    expect(find.text('December 2026'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    overview = _overview(
      const [],
      asOf: DateTime.utc(2027, 1, 1),
      collectedInr: '0.00',
      lastCollectedInr: '2500.00',
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('November 2026'), findsNothing);
    expect(find.text('December 2026'), findsOneWidget);
    expect(find.text('January 2027'), findsOneWidget);
    expect(find.text('₹ 2,500.00'), findsOneWidget);
    expect(find.text('-100%'), findsOneWidget);
  });

  testWidgets('returning from View all refreshes home after payment', (
    tester,
  ) async {
    final due = _due('01', 12);
    var paid = false;
    final repository = _DuesRepository(
      overview: () => paid
          ? _overview(const [], dueInr: '0.00', collectedInr: '127471.82')
          : _overview([due], dueInr: '1581.07'),
      load: (_) async => paid ? const [] : [due],
      record: (_) async {
        paid = true;
        return PremiumPaymentResult.recorded;
      },
    );
    await _showPortfolio(tester, repository);
    await tester.pumpAndSettle();
    expect(find.text('P-01'), findsOneWidget);
    expect(find.text('₹ 1,25,890.75'), findsOneWidget);
    final card = find.byType(PremiumDueCard);
    final countdown = find.descendant(
      of: card,
      matching: find.textContaining(RegExp(r'^(Overdue|.* left)$')),
    );
    final countdownStyle = tester.widget<Text>(countdown).style!;
    final policyStyle = tester.widget<Text>(find.text('P-01')).style!;
    expect(countdownStyle.fontSize!, greaterThan(policyStyle.fontSize!));
    expect(countdownStyle.fontWeight, FontWeight.w700);

    await tester.tap(find.text('View all'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Upcoming Dues'), findsOneWidget);
    expect(find.byType(PortfolioNavigationBar), findsNothing);
    final fullStyle = tester.widget<Text>(countdown).style!;
    expect(fullStyle.fontSize, countdownStyle.fontSize);
    expect(fullStyle.fontWeight, countdownStyle.fontWeight);
    final paymentRow = tester.widget<Dismissible>(find.byType(Dismissible));
    for (final background in [
      paymentRow.background,
      paymentRow.secondaryBackground,
    ]) {
      expect(
        ((background as Container).decoration as BoxDecoration).color,
        appGreen,
      );
    }
    await tester.drag(find.text('P-01'), const Offset(-520, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Mark as paid'));
    await tester.pumpAndSettle();

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(PortfolioNavigationBar), findsOneWidget);
    expect(find.text('₹ 1,27,471.82'), findsOneWidget);
    expect(find.text('+29%'), findsOneWidget);
    expect(find.text('₹ 0.00'), findsOneWidget);
    expect(find.text('P-01'), findsNothing);
  });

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
    await _showPortfolio(tester, repository);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('View all'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View all'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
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
    expect(find.byType(PortfolioNavigationBar), findsNothing);
    expect(
      tester.getBottomLeft(lastDue).dy,
      lessThanOrEqualTo(
        tester.view.physicalSize.height - tester.view.padding.bottom,
      ),
    );

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('View all'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View all'));
    await tester.pumpAndSettle();
    expect(
      find.byTooltip('Filter upcoming dues (7 days selected)'),
      findsOneWidget,
    );
  });

  testWidgets(
    'countdown reaches the final minute and refreshes at IST midnight',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final due = _due('today', 9);
      final overdue = _due('past', 7);
      final later = _due('later', 13);
      final repository = _DuesRepository(
        load: (_) async => [overdue, due, later],
      );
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
      expect(find.text('5 days left'), findsOneWidget);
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

Future<void> _showPortfolio(WidgetTester tester, PolicyRepository repository) =>
    tester.pumpWidget(
      MaterialApp(
        theme: appTheme,
        home: PortfolioScreen(
          onOpenProfile: () {},
          onOpenInsurerInfo: () {},
          onOpenPlanInfo: () {},
          onSignOut: () async {},
          createPolicyRepository: () => repository,
        ),
      ),
    );

PortfolioOverview _overview(
  List<PremiumDue> dues, {
  DateTime? asOf,
  String dueInr = '4743.21',
  String collectedInr = '125890.75',
  String lastCollectedInr = '98764.00',
}) => PortfolioOverview(
  asOf: asOf ?? DateTime.utc(2026, 12, 10),
  dueThisMonthInr: dueInr,
  collectedThisMonthInr: collectedInr,
  collectedLastMonthInr: lastCollectedInr,
  activePolicyCount: 42,
  upcomingDues: dues,
);

PremiumDue _due(String id, int day) => _dueOn(id, DateTime.utc(2026, 12, day));

PremiumDue _dueOn(String id, DateTime dueOn) => PremiumDue(
  policyId: id,
  dueOn: dueOn,
  policyholderName: 'Holder $id',
  policyNumber: 'P-$id',
  totalInr: '1581.07',
);

class _DuesRepository extends Fake implements PolicyRepository {
  _DuesRepository({required this.load, this.record, this.overview});

  final Future<List<PremiumDue>> Function(int) load;
  final Future<PremiumPaymentResult> Function(PremiumDue)? record;
  final PortfolioOverview Function()? overview;
  final windows = <int>[];
  final opened = <String>[];
  final confirmations = <PremiumDue>[];
  Future<void>? detailsReady;

  @override
  Future<PortfolioOverview> getPortfolioOverview() async =>
      overview?.call() ?? _overview(const []);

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
