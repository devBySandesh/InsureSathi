import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/app_branding.dart';
import 'policy_detail_screen.dart' show IndianNumberFormatter;
import 'policy_repository.dart';
import 'premium_due_card.dart';
import 'premium_due_clock.dart';

const _sidePadding = 16.0;
const _previewPadding = EdgeInsets.fromLTRB(_sidePadding, 4, _sidePadding, 16);

RoundedRectangleBorder _cardShape(ColorScheme colors) => RoundedRectangleBorder(
  borderRadius: BorderRadius.circular(18),
  side: BorderSide(color: colors.outlineVariant),
);

class PortfolioHome extends StatefulWidget {
  const PortfolioHome({
    super.key,
    required this.repository,
    required this.policyRevision,
    required this.onViewAll,
    required this.onOpenDetail,
    this.openingPolicyId,
  });

  final PolicyRepository repository;
  final int policyRevision;
  final Future<void> Function() onViewAll;
  final ValueChanged<String>? onOpenDetail;
  final String? openingPolicyId;

  @override
  State<PortfolioHome> createState() => _PortfolioHomeState();
}

class _PortfolioHomeState extends State<PortfolioHome>
    with WidgetsBindingObserver, PremiumDueClock<PortfolioHome> {
  late Future<PortfolioOverview> _overview = _loadOverview();

  @override
  void didUpdateWidget(PortfolioHome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.policyRevision != oldWidget.policyRevision) {
      _overview = _loadOverview();
    }
  }

  @override
  void refreshDuesForCurrentDay() => unawaited(_refresh());

  Future<PortfolioOverview> _loadOverview() async =>
      widget.repository.getPortfolioOverview();

  Future<void> _refresh() async {
    final overview = _loadOverview();
    setState(() {
      _overview = overview;
    });
    try {
      await overview;
    } catch (_) {
      // The FutureBuilder displays the error.
    }
  }

  Future<void> _viewAll() async {
    await widget.onViewAll();
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 568),
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: FutureBuilder<PortfolioOverview>(
              future: _overview,
              builder: (context, snapshot) {
                final overview = snapshot.data;
                return CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        _sidePadding,
                        12,
                        _sidePadding,
                        0,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (overview != null)
                              _OverviewCard(overview)
                            else
                              _buildOverviewStatus(snapshot.hasError),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: Semantics(
                                    header: true,
                                    child: Text(
                                      'Upcoming Dues',
                                      style: theme.textTheme.titleLarge
                                          ?.copyWith(
                                            fontFamily: 'Instrument Sans',
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                ),
                                TextButton.icon(
                                  onPressed: _viewAll,
                                  iconAlignment: IconAlignment.end,
                                  icon: const Icon(
                                    Icons.arrow_forward,
                                    size: 16,
                                  ),
                                  label: const Text('View all'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (overview != null) _buildPreview(overview),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOverviewStatus(bool hasError) {
    return Card.outlined(
      margin: EdgeInsets.zero,
      shape: _cardShape(Theme.of(context).colorScheme),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: hasError
            ? Column(
                children: [
                  const Text(
                    'Could not load your overview.',
                    textAlign: TextAlign.center,
                  ),
                  TextButton(onPressed: _refresh, child: const Text('Retry')),
                ],
              )
            : const Center(
                child: CircularProgressIndicator(
                  semanticsLabel: 'Loading overview',
                ),
              ),
      ),
    );
  }

  Widget _buildPreview(PortfolioOverview overview) {
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final stacked = PremiumDueCard.stacksContent(
          context,
          constraints.crossAxisExtent - _previewPadding.horizontal,
        );
        final rowHeight = math.max(
          PremiumDueCard.minHeight,
          MediaQuery.textScalerOf(context).scale(PremiumDueCard.minHeight),
        );
        final remaining =
            constraints.viewportMainAxisExtent -
            constraints.precedingScrollExtent -
            _previewPadding.vertical;
        final count =
            !stacked && remaining >= 3 * rowHeight + 2 * PremiumDueCard.gap
            ? 3
            : 2;
        final openDetail = widget.onOpenDetail;
        return SliverPadding(
          padding: _previewPadding,
          sliver: SliverToBoxAdapter(
            child: overview.upcomingDues.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      'No dues in the 15-day window.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  )
                : Column(
                    spacing: PremiumDueCard.gap,
                    children: [
                      for (final due in overview.upcomingDues.take(count))
                        PremiumDueCard(
                          due: due,
                          remaining: timeLeftFor(due),
                          preview: true,
                          isOpening: due.policyId == widget.openingPolicyId,
                          onTap: openDetail == null
                              ? null
                              : () => openDetail(due.policyId),
                        ),
                    ],
                  ),
          ),
        );
      },
    );
  }
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard(this.overview);

  final PortfolioOverview overview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final collectedColor = colors.brightness == Brightness.light
        ? appGreen
        : appLightGreen;
    final amountDue = overview.dueThisMonthInr;
    final due = _metric(
      context,
      'Premium due this month',
      amountDue == null ? 'Unavailable' : premiumAmountLabel(amountDue),
      colors.primary,
    );
    final active = _metric(
      context,
      'Active policies',
      IndianNumberFormatter.formatIndian(overview.activePolicyCount.toString()),
      colors.onSurface,
    );

    return Card.outlined(
      margin: EdgeInsets.zero,
      shape: _cardShape(colors),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: Color.alphaBlend(
              collectedColor.withValues(alpha: .085),
              colors.surface,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Premium collected this month',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: collectedColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: collectedColor.withValues(alpha: .10),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.account_balance_wallet_outlined,
                          size: 19,
                          color: collectedColor,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    premiumAmountLabel(overview.collectedThisMonthInr),
                    style: theme.textTheme.displayMedium?.copyWith(
                      fontFamily: 'Instrument Sans',
                      fontFamilyFallback: const ['Roboto'],
                      fontWeight: FontWeight.w700,
                      fontVariations: const [FontVariation.weight(700)],
                      letterSpacing: -1,
                      height: 1.06,
                      color: collectedColor,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _CollectionsComparison(
                    overview: overview,
                    collectedColor: collectedColor,
                  ),
                ],
              ),
            ),
          ),
          Divider(height: 1, color: colors.outlineVariant),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth < 240 ||
                    MediaQuery.textScalerOf(context).scale(14) > 21) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [due, active],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 16,
                  children: [
                    Expanded(flex: 3, child: due),
                    Expanded(flex: 2, child: active),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _metric(
    BuildContext context,
    String label,
    String value,
    Color color,
  ) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w500,
          ),
        ),
        Text(
          value,
          style: theme.textTheme.titleLarge?.copyWith(
            color: color,
            fontFamily: 'Instrument Sans',
            fontFamilyFallback: const ['Roboto'],
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _CollectionsComparison extends StatelessWidget {
  const _CollectionsComparison({
    required this.overview,
    required this.collectedColor,
  });

  static const _barHeight = 42.0;
  static final _hundred = BigInt.from(100);

  final PortfolioOverview overview;
  final Color collectedColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final previous = _paise(overview.collectedLastMonthInr);
    final current = _paise(overview.collectedThisMonthInr);
    final maximum = previous > current ? previous : current;
    final change = previous == BigInt.zero
        ? null
        : _percentageChange(current, previous);
    final changeColor = switch (change?.sign) {
      1 => collectedColor,
      -1 => colors.error,
      _ => colors.onSurfaceVariant,
    };

    double barFill(BigInt amount) {
      const precision = 10000;
      if (maximum == BigInt.zero) return 0;
      return (amount * BigInt.from(precision) ~/ maximum).toDouble() / precision;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 3,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (change != null)
              DecoratedBox(
                decoration: BoxDecoration(
                  color: changeColor.withValues(alpha: .11),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  child: Text(
                    '${change.sign > 0 ? '+' : ''}$change%',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: changeColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            Text(
              change == null ? 'Collected last month' : 'vs last month',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            Text(
              premiumAmountLabel(overview.collectedLastMonthInr),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: colors.onSurface,
              ),
            ),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _bar(
                context,
                month: DateTime.utc(
                  overview.asOf.year,
                  overview.asOf.month - 1,
                ),
                amount: overview.collectedLastMonthInr,
                fill: barFill(previous),
                color: colors.outlineVariant,
              ),
            ),
            Expanded(
              child: _bar(
                context,
                month: overview.asOf,
                amount: overview.collectedThisMonthInr,
                fill: barFill(current),
                color: collectedColor,
                current: true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _bar(
    BuildContext context, {
    required DateTime month,
    required String amount,
    required double fill,
    required Color color,
    bool current = false,
  }) {
    final theme = Theme.of(context);
    final label = MaterialLocalizations.of(context).formatMonthYear(month);
    final radius = BorderRadius.circular(8);
    return Semantics(
      container: true,
      label: label,
      value: premiumAmountLabel(amount),
      child: ExcludeSemantics(
        child: Column(
          spacing: 4,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 76),
              child: SizedBox(
                height: _barHeight,
                width: double.infinity,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.onSurface.withValues(alpha: .055),
                    borderRadius: radius,
                  ),
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: SizedBox(
                      height: _barHeight * fill,
                      width: double.infinity,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: radius,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Text(
              label,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: current
                    ? collectedColor
                    : theme.colorScheme.onSurfaceVariant,
                fontWeight: current ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Recorded premiums are rounded to paise before they enter the payment log.
  static BigInt _paise(String amount) {
    final parts = amount.split('.');
    final fraction = parts.length == 2 ? parts.last.padRight(2, '0') : '00';
    return BigInt.parse('${parts.first}$fraction');
  }

  static BigInt _percentageChange(BigInt current, BigInt previous) {
    final change = current - previous;
    final percent =
        (change.abs() * _hundred + previous ~/ BigInt.two) ~/ previous;
    return change.isNegative ? -percent : percent;
  }
}
