import 'dart:async';

import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../app/app_branding.dart';
import 'policy_repository.dart';
import 'premium_due_card.dart';
import 'premium_due_clock.dart';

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
    with WidgetsBindingObserver, PremiumDueClock<UpcomingDuesTab> {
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
  DateTime readDueClock() => widget.now();

  @override
  void refreshDuesForCurrentDay() => unawaited(_loadDues());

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
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            itemCount: _dues.length,
            separatorBuilder: (_, _) =>
                const SizedBox(height: PremiumDueCard.gap),
            findItemIndexCallback: (key) {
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
                    child: PremiumDueCard(
                      due: due,
                      remaining: timeLeftFor(due),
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
    return Container(
      alignment: alignment,
      decoration: const BoxDecoration(
        color: appGreen,
        borderRadius: PremiumDueCard.borderRadius,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: const Icon(Icons.check, color: appSurfaceColor),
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
            Text(duePolicyholderLabel(due)),
            Text(due.policyNumber!),
            Text('Due ${date.day}/${date.month}/${date.year}'),
            Text(premiumAmountLabel(due.totalInr)),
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
