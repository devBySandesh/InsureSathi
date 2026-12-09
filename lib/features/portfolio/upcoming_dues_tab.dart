import 'dart:async';

import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'policy_detail_screen.dart' show IndianNumberFormatter;
import 'policy_repository.dart';

const _istOffset = Duration(hours: 5, minutes: 30);
const _day = Duration(days: 1);

DateTime _istDate(DateTime now) {
  final local = now.toUtc().add(_istOffset);
  return DateTime.utc(local.year, local.month, local.day);
}

String _amount(String? total) => total == null
    ? 'Amount unavailable'
    : '₹ ${IndianNumberFormatter.formatIndian(total)}';

String _policyholder(PremiumDue due) =>
    due.policyholderName ?? 'Policyholder unavailable';

String _timeLeft(Duration remaining) {
  if (remaining <= Duration.zero) return 'Overdue';
  if (remaining.inDays > 0) return _remainingLabel(remaining.inDays, 'day');
  if (remaining.inHours > 0) return _remainingLabel(remaining.inHours, 'hour');
  if (remaining.inMinutes > 0) {
    return _remainingLabel(remaining.inMinutes, 'minute');
  }
  return 'Under 1 minute left';
}

String _remainingLabel(int value, String unit) =>
    '$value $unit${value == 1 ? '' : 's'} left';

ValueKey<(String, DateTime)> _dueKey(PremiumDue due) =>
    ValueKey((due.policyId, due.dueOn));

class UpcomingDuesTab extends StatefulWidget {
  const UpcomingDuesTab({
    super.key,
    required this.days,
    required this.policyRevision,
    required this.repository,
    required this.onOpenDetail,
    this.openingPolicyId,
    this.now = DateTime.now,
  });

  final int days;
  final int policyRevision;
  final PolicyRepository repository;
  final ValueChanged<String>? onOpenDetail;
  final String? openingPolicyId;
  final DateTime Function() now;

  @override
  State<UpcomingDuesTab> createState() => _UpcomingDuesTabState();
}

class _UpcomingDuesTabState extends State<UpcomingDuesTab>
    with WidgetsBindingObserver {
  late DateTime _now;
  Timer? _clock;
  List<PremiumDue> _dues = const [];
  int _request = 0;
  int? _shownDays;
  bool _loading = true;
  String? _loadError;
  bool _confirming = false;
  bool _refreshDeferred = false;

  @override
  void initState() {
    super.initState();
    final binding = WidgetsBinding.instance;
    binding.addObserver(this);
    _now = widget.now().toUtc();
    if (binding.lifecycleState == null ||
        binding.lifecycleState == AppLifecycleState.resumed) {
      _scheduleClock();
    }
    unawaited(_loadDues());
  }

  @override
  void didUpdateWidget(UpcomingDuesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.days != oldWidget.days ||
        widget.policyRevision != oldWidget.policyRevision) {
      unawaited(_loadDues());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _clock?.cancel();
    if (state == AppLifecycleState.resumed) {
      setState(() => _now = widget.now().toUtc());
      _scheduleClock();
      unawaited(_loadDues());
    }
  }

  void _scheduleClock() {
    const minuteMs = Duration.millisecondsPerMinute;
    final elapsed = _now.millisecondsSinceEpoch;
    // One millisecond past the boundary makes the rounded-down label change.
    final minuteStart = elapsed - elapsed % minuteMs;
    final nextMinute = DateTime.fromMillisecondsSinceEpoch(
      minuteStart + (elapsed == minuteStart ? 1 : minuteMs + 1),
      isUtc: true,
    );
    final midnight = _istDate(_now).add(_day).subtract(_istOffset);
    final nextTick = midnight.isBefore(nextMinute) ? midnight : nextMinute;
    _clock = Timer(nextTick.difference(_now), () {
      final previousDate = _istDate(_now);
      setState(() => _now = widget.now().toUtc());
      _scheduleClock();
      if (_istDate(_now) != previousDate) unawaited(_loadDues());
    });
  }

  Future<void> _loadDues() async {
    if (_confirming) {
      _refreshDeferred = true;
      return;
    }

    _refreshDeferred = false;
    final request = ++_request;
    final days = widget.days;
    setState(() {
      if (days != _shownDays) _dues = const [];
      _shownDays = days;
      _loading = true;
      _loadError = null;
    });
    try {
      final dues = await widget.repository.listUpcomingDues(days);
      if (!mounted || request != _request) return;
      setState(() {
        _dues = dues;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || request != _request) return;
      setState(() {
        _loading = false;
        _loadError = error is PostgrestException && error.code == '23503'
            ? 'No agent profile is linked to this account.'
            : 'Could not load upcoming dues.';
      });
    }
  }

  Future<bool> _confirmPayment(PremiumDue due) async {
    if (_confirming || !due.canRecordPayment) return false;
    _confirming = true;
    if (_loading) {
      ++_request;
      _refreshDeferred = true;
    }

    final repository = widget.repository;
    final result = await showDialog<PremiumPaymentResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PaymentDialog(
        due: due,
        onConfirm: () async {
          try {
            return await repository.markPremiumPaid(due);
          } catch (_) {
            _refreshDeferred = true;
            rethrow;
          }
        },
      ),
    );
    if (!mounted) return false;
    if (result == PremiumPaymentResult.recorded ||
        result == PremiumPaymentResult.alreadyRecorded) {
      return true;
    }

    _confirming = false;
    if (result != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result == PremiumPaymentResult.stale
                ? 'This installment changed. Review the updated dues.'
                : 'This installment is no longer available.',
          ),
        ),
      );
    }
    if (result != null || _refreshDeferred) unawaited(_loadDues());
    return false;
  }

  void _removePaid(PremiumDue due) {
    if (!mounted) return;
    _confirming = false;
    final key = _dueKey(due);
    setState(() => _dues = _dues.where((row) => _dueKey(row) != key).toList());
    unawaited(_loadDues());
  }

  @override
  void dispose() {
    _clock?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Text(
            'Swipe left/right to mark as paid',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(child: _buildDues()),
      ],
    );
  }

  Widget _buildDues() {
    final error = _loadError;
    if (_dues.isEmpty && error == null) {
      return Center(
        child: _loading
            ? const CircularProgressIndicator(semanticsLabel: 'Loading dues')
            : const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No tracked premiums due in this window.',
                  textAlign: TextAlign.center,
                ),
              ),
      );
    }

    return Column(
      children: [
        if (_loading)
          const LinearProgressIndicator(semanticsLabel: 'Refreshing dues'),
        if (error != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Text(error, textAlign: TextAlign.center),
                TextButton(onPressed: _loadDues, child: const Text('Retry')),
              ],
            ),
          ),
        Expanded(
          child: ListView.builder(
            itemCount: _dues.length,
            findChildIndexCallback: (key) {
              final index = _dues.indexWhere((due) => _dueKey(due) == key);
              return index < 0 ? null : index;
            },
            itemBuilder: (context, index) {
              final due = _dues[index];
              final openDetail = widget.onOpenDetail;
              final canRecord = due.canRecordPayment && openDetail != null;
              final markPaid = canRecord
                  ? () async {
                      if (await _confirmPayment(due)) _removePaid(due);
                    }
                  : null;
              final remaining = due.dueOn
                  .add(_day)
                  .subtract(_istOffset)
                  .difference(_now);
              return Dismissible(
                key: _dueKey(due),
                direction: canRecord
                    ? DismissDirection.horizontal
                    : DismissDirection.none,
                background: _swipeBackground(AlignmentDirectional.centerStart),
                secondaryBackground: _swipeBackground(
                  AlignmentDirectional.centerEnd,
                ),
                resizeDuration: null,
                confirmDismiss: (_) => _confirmPayment(due),
                onDismissed: (_) => _removePaid(due),
                child: CallbackShortcuts(
                  bindings: {
                    if (markPaid != null) ...{
                      const SingleActivator(
                        LogicalKeyboardKey.arrowLeft,
                        shift: true,
                      ): markPaid,
                      const SingleActivator(
                        LogicalKeyboardKey.arrowRight,
                        shift: true,
                      ): markPaid,
                    },
                  },
                  child: Semantics(
                    container: true,
                    customSemanticsActions: markPaid == null
                        ? null
                        : {
                            const CustomSemanticsAction(label: 'Mark as paid'):
                                markPaid,
                          },
                    child: _DueRow(
                      due: due,
                      remaining: remaining,
                      isOpening: due.policyId == widget.openingPolicyId,
                      onTap: openDetail == null
                          ? null
                          : () => openDetail(due.policyId),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _swipeBackground(AlignmentDirectional alignment) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      alignment: alignment,
      color: colors.tertiaryContainer,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Icon(Icons.check, color: colors.onTertiaryContainer),
    );
  }
}

class _DueRow extends StatelessWidget {
  const _DueRow({
    required this.due,
    required this.remaining,
    required this.isOpening,
    required this.onTap,
  });

  final PremiumDue due;
  final Duration remaining;
  final bool isOpening;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final number = due.policyNumber?.trim() ?? '';
    final detailsTooltip = number.isEmpty
        ? 'Open policy details'
        : 'Open policy details for $number';
    final urgency =
        0.9 *
        (1 -
            (remaining.inMilliseconds / const Duration(days: 15).inMilliseconds)
                .clamp(0.0, 1.0));
    final timeColor = remaining <= Duration.zero
        ? colors.error
        : Color.lerp(colors.onSurfaceVariant, colors.error, urgency)!;

    final identity = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _policyholder(due),
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          number.isEmpty ? 'Policy number unavailable' : number,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(_amount(due.totalInr), textAlign: TextAlign.end),
        Text(
          _timeLeft(remaining),
          textAlign: TextAlign.end,
          style: theme.textTheme.bodySmall?.copyWith(color: timeColor),
        ),
      ],
    );

    return Material(
      color: colors.surface,
      child: Column(
        children: [
          InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 8, 12),
              child: Row(
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) =>
                          constraints.maxWidth < 270 ||
                              MediaQuery.textScalerOf(context).scale(14) > 21
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                identity,
                                const SizedBox(height: 8),
                                summary,
                              ],
                            )
                          : Row(
                              children: [
                                Expanded(flex: 3, child: identity),
                                const SizedBox(width: 12),
                                Flexible(flex: 2, child: summary),
                              ],
                            ),
                    ),
                  ),
                  IconButton(
                    tooltip: isOpening ? null : detailsTooltip,
                    onPressed: onTap,
                    icon: isOpening
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              semanticsLabel: 'Loading policy details',
                            ),
                          )
                        : const Icon(Icons.info_outline),
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 1),
        ],
      ),
    );
  }
}

class _PaymentDialog extends StatefulWidget {
  const _PaymentDialog({required this.due, required this.onConfirm});

  final PremiumDue due;
  final Future<PremiumPaymentResult> Function() onConfirm;

  @override
  State<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<_PaymentDialog> {
  bool _saving = false;
  bool _failed = false;

  Future<void> _submit() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      final result = await widget.onConfirm();
      if (mounted) Navigator.of(context).pop(result);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final due = widget.due;
    final date = due.dueOn;
    final colors = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        scrollable: true,
        title: const Text('Mark premium as paid?'),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_policyholder(due)),
            Text(due.policyNumber!),
            Text('Due ${date.day}/${date.month}/${date.year}'),
            Text(_amount(due.totalInr)),
            if (_failed) ...[
              const SizedBox(height: 12),
              Text(
                'Couldn’t verify the payment. Try again.',
                style: TextStyle(color: colors.error),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _saving ? null : _submit,
            style: FilledButton.styleFrom(
              backgroundColor: colors.tertiary,
              foregroundColor: colors.onTertiary,
            ),
            child: Text(_saving ? 'Saving…' : 'Mark as paid'),
          ),
        ],
      ),
    );
  }
}
