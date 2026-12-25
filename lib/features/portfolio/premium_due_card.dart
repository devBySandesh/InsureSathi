import 'package:material_ui/material_ui.dart';

import 'policy_pdf_exporter.dart' show IndianNumberFormatter;
import 'policy_repository.dart';

String premiumAmountLabel(String? amount) => amount == null
    ? 'Amount unavailable'
    : '₹ ${IndianNumberFormatter.formatIndian(amount)}';

String duePolicyholderLabel(PremiumDue due) =>
    due.policyholderName ?? 'Policyholder unavailable';

class PremiumDueCard extends StatelessWidget {
  const PremiumDueCard({
    super.key,
    required this.due,
    required this.remaining,
    required this.isOpening,
    required this.onTap,
    this.preview = false,
  });

  static const minHeight = 70.0;
  static const gap = 8.0;
  static const borderRadius = BorderRadius.all(Radius.circular(18));

  final PremiumDue due;
  final Duration remaining;
  final bool isOpening;
  final VoidCallback? onTap;
  final bool preview;

  static bool stacksContent(BuildContext context, double width) =>
      width < 276 || MediaQuery.textScalerOf(context).scale(16) > 21;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: borderRadius,
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: minHeight),
          child: LayoutBuilder(
            builder: (context, constraints) => _buildContent(
              context,
              stacked: stacksContent(context, constraints.maxWidth),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context, {required bool stacked}) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final singleLine = preview && !stacked;
    final number = due.policyNumber?.trim() ?? '';
    final detailsTooltip = number.isEmpty
        ? 'Open policy details'
        : 'Open policy details for $number';
    final summaryAlignment = stacked ? TextAlign.start : TextAlign.end;
    final identity = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 3,
      children: [
        Text(
          duePolicyholderLabel(due),
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
          maxLines: singleLine ? 1 : null,
          overflow: singleLine ? TextOverflow.ellipsis : null,
        ),
        Text(
          number.isEmpty ? 'Policy number unavailable' : number,
          style: muted,
          maxLines: singleLine ? 1 : null,
          overflow: singleLine ? TextOverflow.ellipsis : null,
        ),
      ],
    );
    final summary = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: stacked
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      spacing: 3,
      children: [
        Text(
          premiumAmountLabel(due.totalInr),
          textAlign: summaryAlignment,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          maxLines: singleLine ? 1 : null,
          overflow: singleLine ? TextOverflow.ellipsis : null,
        ),
        Text(
          _timeLeft(remaining),
          textAlign: summaryAlignment,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: _countdownColor(colors, remaining),
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
    const progress = SizedBox.square(
      dimension: 18,
      child: CircularProgressIndicator(
        strokeWidth: 2,
        semanticsLabel: 'Loading policy details',
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        spacing: 8,
        children: [
          Expanded(
            child: stacked
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: [identity, summary],
                  )
                : Row(
                    spacing: 12,
                    children: [
                      Expanded(child: identity),
                      Expanded(child: summary),
                    ],
                  ),
          ),
          if (!preview)
            IconButton.filledTonal(
              tooltip: isOpening ? null : detailsTooltip,
              onPressed: onTap,
              style: IconButton.styleFrom(
                foregroundColor: colors.primary,
                backgroundColor: colors.primaryContainer,
                fixedSize: const Size.square(48),
                shape: const CircleBorder(),
                side: BorderSide(color: colors.outlineVariant),
              ),
              icon: isOpening ? progress : const Icon(Icons.info_outline),
            )
          else if (isOpening)
            progress,
        ],
      ),
    );
  }
}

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

Color _countdownColor(ColorScheme colors, Duration remaining) {
  if (remaining <= Duration.zero) return colors.error;
  final fraction =
      remaining.inMilliseconds / const Duration(days: 15).inMilliseconds;
  final urgency = 0.9 * (1 - fraction.clamp(0.0, 1.0));
  return Color.lerp(colors.onSurfaceVariant, colors.error, urgency)!;
}
