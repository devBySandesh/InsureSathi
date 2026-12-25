import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/page_header.dart';
import '../../app/phone_input.dart';
import 'policy_pdf_exporter.dart';

export 'policy_pdf_exporter.dart' show IndianNumberFormatter;

class PolicyDetailScreen extends StatefulWidget {
  const PolicyDetailScreen({
    super.key,
    required this.policy,
    this.agent = (name: '', phone: ''),
    this.onSetArchived,
  });

  final Map<String, dynamic> policy;
  final ({String name, String phone}) agent;
  final Future<bool> Function(bool archived)? onSetArchived;

  @override
  State<PolicyDetailScreen> createState() => _PolicyDetailScreenState();
}

class _PolicyDetailScreenState extends State<PolicyDetailScreen> {
  bool _updating = false;
  bool _sharing = false;
  bool get _busy => _updating || _sharing;
  Map<String, dynamic> get policy => widget.policy;

  Future<void> _setArchived(bool archived) async {
    final setArchived = widget.onSetArchived;
    if (_busy || setArchived == null) return;

    if (archived) {
      final policyNumber = policy['policy_number'] as String? ?? 'This policy';
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) {
          final colors = Theme.of(context).colorScheme;
          return AlertDialog(
            scrollable: true,
            title: const Text('Archive policy?'),
            content: Text(
              '$policyNumber will move to Archived. You can restore it from there.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                style: FilledButton.styleFrom(
                  backgroundColor: colors.error,
                  foregroundColor: colors.onError,
                ),
                child: const Text('Archive'),
              ),
            ],
          );
        },
      );
      if (!mounted || confirmed != true || _busy) return;
    }

    setState(() => _updating = true);
    try {
      final changed = await setArchived(archived);
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      if (changed) {
        Navigator.of(context).pop();
      } else {
        _showMessage('This policy is no longer available to update.');
      }
    } catch (_) {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        _showMessage(
          'Could not ${archived ? 'archive' : 'restore'} the policy. Try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  Future<void> _sharePolicyPdf(BuildContext buttonContext) async {
    if (_busy) return;
    setState(() => _sharing = true);
    try {
      await PolicyPdfExporter.sharePolicyPdf(
        context: buttonContext,
        policy: policy,
        agent: widget.agent,
      );
    } catch (_) {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        _showMessage('Could not share the policy summary. Try again.');
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final archived = policy['record_status'] == 'archived';
    final actionColor = archived ? colors.primary : colors.error;
    final isLifeInsurance = policy['insurance_type'] == 'life';
    final lifeDetails = policy['life_policy_details'] as Map<String, dynamic>?;
    final riders = policy['riders'] as List;
    final phone = (policy['policyholder_phone'] as String?)?.trim();
    final parsedPhone = parseContactPhone(phone);
    final contactPhone = parsedPhone?.isValid() == true
        ? parsedPhone!.international
        : null;
    final websiteUrl = (policy['insurer']?['website_url'] as String?)?.trim();
    final website = websiteUrl == null ? null : Uri.tryParse(websiteUrl);
    final isWebsiteLink =
        website != null &&
        (website.scheme == 'https' || website.scheme == 'http') &&
        website.host.isNotEmpty;

    return Scaffold(
      appBar: PageHeader(
        title: 'Policy Details',
        actions: [
          Builder(
            builder: (context) => IconButton.filledTonal(
              tooltip: 'Share policy PDF',
              style: IconButton.styleFrom(
                backgroundColor: colors.primaryContainer,
                foregroundColor: colors.primary,
              ),
              onPressed: _busy ? null : () => _sharePolicyPdf(context),
              icon: _sharing
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        semanticsLabel: 'Preparing policy PDF',
                      ),
                    )
                  : const Icon(Icons.picture_as_pdf_outlined),
            ),
          ),
          if (widget.onSetArchived != null) ...[
            const SizedBox(width: 8),
            PopupMenuButton<bool>(
              enabled: !_busy,
              tooltip: 'Policy actions',
              position: PopupMenuPosition.under,
              offset: const Offset(0, 6),
              color: colors.surface,
              surfaceTintColor: Colors.transparent,
              elevation: 8,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: colors.outlineVariant),
              ),
              style: IconButton.styleFrom(
                foregroundColor: colors.primary,
                side: BorderSide(color: colors.outlineVariant),
              ),
              icon: _updating
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        semanticsLabel: 'Updating policy',
                      ),
                    )
                  : const Icon(Icons.more_horiz_rounded),
              onSelected: _setArchived,
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: !archived,
                  child: Row(
                    spacing: 12,
                    children: [
                      CircleAvatar(
                        radius: 17,
                        backgroundColor: actionColor.withValues(alpha: .10),
                        foregroundColor: actionColor,
                        child: Icon(
                          archived
                              ? Icons.unarchive_outlined
                              : Icons.archive_outlined,
                          size: 19,
                        ),
                      ),
                      Flexible(
                        child: Text(
                          archived ? 'Restore policy' : 'Archive policy',
                          style: TextStyle(
                            color: actionColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Section: Basic Policy Information
            _SectionHeader('Basic Information'),
            const SizedBox(height: 8),
            _buildInfoRow(context, 'Policy Number', policy['policy_number']),
            const SizedBox(height: 12),
            _buildInfoRow(
              context,
              'Insurance Type',
              _formatInsuranceType(policy['insurance_type']),
            ),
            const SizedBox(height: 12),
            _buildInfoRow(context, 'Insurer', policy['insurer']?['name']),
            const SizedBox(height: 12),
            _buildInfoRow(context, 'Plan', PolicyDetailFormat.planName(policy)),
            const SizedBox(height: 12),
            _buildInfoRow(
              context,
              'Status',
              PolicyDetailFormat.status(policy['record_status']),
            ),

            const SizedBox(height: 24),

            // Section: Policyholder
            _SectionHeader('Policyholder'),
            const SizedBox(height: 8),
            _buildInfoRow(context, 'Name', policy['policyholder_name']),
            const SizedBox(height: 12),
            _buildInfoRow(
              context,
              'Date of Birth',
              PolicyDetailFormat.date(policy['policyholder_dob']),
            ),
            if (contactPhone == null) const SizedBox(height: 12),
            _buildInfoRow(
              context,
              'Phone',
              phone?.isEmpty == true ? null : phone,
              onTap: contactPhone == null
                  ? null
                  : () => _contactPolicyholder(contactPhone),
            ),
            if (contactPhone == null) const SizedBox(height: 12),
            _buildInfoRow(context, 'Email', policy['policyholder_email']),
            const SizedBox(height: 12),
            _buildInfoRow(context, 'Address', policy['policyholder_address']),

            const SizedBox(height: 24),

            // Section: Coverage and Premium
            _SectionHeader('Coverage & Premium'),
            const SizedBox(height: 8),
            _buildInfoRow(
              context,
              'Coverage Start Date',
              PolicyDetailFormat.date(policy['coverage_start_date']),
            ),
            const SizedBox(height: 12),
            _buildInfoRow(
              context,
              'Coverage End Date',
              PolicyDetailFormat.date(policy['coverage_end_date']),
            ),
            const SizedBox(height: 12),
            if (isLifeInsurance) ...[
              _buildInfoRow(
                context,
                'Policy Term',
                PolicyDetailFormat.termMonths(
                  lifeDetails?['policy_term_months'],
                ),
              ),
              const SizedBox(height: 12),
              _buildInfoRow(
                context,
                'Premium Paying Term',
                PolicyDetailFormat.termMonths(
                  lifeDetails?['premium_paying_term_months'],
                ),
              ),
              const SizedBox(height: 12),
            ],
            _buildInfoRow(
              context,
              'Base Premium Amount',
              PolicyDetailFormat.currency(policy['installment_premium_inr']),
            ),
            const SizedBox(height: 12),
            _buildInfoRow(
              context,
              'Total Premium Amount',
              _formatTotalPremium(),
            ),
            const SizedBox(height: 12),
            _buildInfoRow(
              context,
              'Premium Frequency',
              PolicyDetailFormat.frequency(policy['premium_frequency']),
            ),
            if (!archived) ...[
              const SizedBox(height: 12),
              _buildInfoRow(
                context,
                'Next Premium Due Date',
                PolicyDetailFormat.date(policy['next_premium_due_date']),
              ),
            ],
            if (isLifeInsurance) ...[
              const SizedBox(height: 12),
              _buildInfoRow(
                context,
                'Maturity Date',
                PolicyDetailFormat.date(lifeDetails?['maturity_date']),
              ),
              const SizedBox(height: 12),
              _buildInfoRow(
                context,
                'Basic Sum Assured',
                PolicyDetailFormat.currency(
                  lifeDetails?['basic_sum_assured_inr'],
                ),
              ),
            ],

            // Section: Riders (if any)
            if (riders.isNotEmpty) ...[
              const SizedBox(height: 24),
              _SectionHeader('Riders'),
              const SizedBox(height: 8),
              _buildRidersList(context, riders),
            ],

            const SizedBox(height: 24),

            // Section: Nominees
            _SectionHeader('Nominees'),
            const SizedBox(height: 8),
            _buildNomineesList(context, policy['nominees']),

            // Section: Insurer Details (if available)
            if (policy['insurer'] != null) ...[
              const SizedBox(height: 24),
              _SectionHeader('Insurer Details'),
              const SizedBox(height: 8),
              _buildInfoRow(context, 'Name', policy['insurer']['name']),
              if (websiteUrl != null) ...[
                if (!isWebsiteLink) const SizedBox(height: 12),
                _buildInfoRow(
                  context,
                  'Website',
                  websiteUrl,
                  onTap: isWebsiteLink
                      ? () => _openExternal(
                          website,
                          'Could not open the insurer website.',
                        )
                      : null,
                ),
              ],
              if (policy['insurer']['logo_url'] != null) ...[
                if (!isWebsiteLink) const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(
                    policy['insurer']['logo_url'],
                    height: 60,
                    errorBuilder: (context, error, stackTrace) =>
                        const SizedBox.shrink(),
                  ),
                ),
              ],
            ],

            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(
    BuildContext context,
    String label,
    String? value, {
    VoidCallback? onTap,
  }) {
    final text = Text(
      value ?? '—',
      style: TextStyle(
        fontWeight: FontWeight.w500,
        color: onTap == null ? null : Theme.of(context).colorScheme.primary,
        decoration: onTap == null ? null : TextDecoration.underline,
      ),
    );
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 160,
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w500,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(child: text),
      ],
    );
    if (onTap == null) return row;
    return Semantics(
      link: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(vertical: 12),
          alignment: AlignmentDirectional.centerStart,
          child: row,
        ),
      ),
    );
  }

  Future<void> _contactPolicyholder(String phone) async {
    final reminder = _premiumReminder();
    final url = await showDialog<Uri>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('Contact policyholder'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Text(phone),
            const SizedBox(height: 2),
            FilledButton.icon(
              onPressed: () => Navigator.of(dialogContext).pop(
                Uri.https(
                  'wa.me',
                  '/${phone.substring(1)}',
                  reminder == null ? null : {'text': reminder},
                ),
              ),
              icon: const Icon(Icons.chat_bubble_outline_rounded),
              label: const Text('Message on WhatsApp'),
            ),
            OutlinedButton.icon(
              onPressed: () =>
                  Navigator.of(dialogContext)
                      .pop(Uri(scheme: 'tel', path: phone)),
              icon: const Icon(Icons.call_outlined),
              label: const Text('Call'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || url == null) return;
    await _openExternal(
      url,
      url.scheme == 'tel'
          ? 'Could not open the phone dialer.'
          : 'Could not open WhatsApp.',
    );
  }

  String? _premiumReminder() {
    final number = (policy['policy_number'] as String?)?.trim() ?? '';
    final total = _formatTotalPremium();
    final dueDate = DateTime.tryParse(
      policy['next_premium_due_date']?.toString() ?? '',
    );
    if (number.isEmpty ||
        total == '—' ||
        dueDate == null ||
        policy['record_status'] == 'archived') {
      return null;
    }

    final name = (policy['policyholder_name'] as String?)?.trim() ?? '';
    final greeting = name.isEmpty
        ? 'Hi'
        : 'Hi ${name.split(RegExp(r'\s+')).first}';
    return '$greeting, your premium of $total for policy number $number is due '
        'on ${PolicyDetailFormat.date(dueDate)}. Please ignore if '
        'already paid. Thank you.';
  }

  Future<void> _openExternal(Uri url, String errorMessage) async {
    var opened = false;
    try {
      opened = await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Report platform launch failures through the same feedback as a refusal.
    }
    if (!opened && mounted) _showMessage(errorMessage);
  }

  Widget _buildNomineesList(BuildContext context, List nominees) {
    if (nominees.isEmpty) {
      return Text(
        'No nominees added.',
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      );
    }
    return Column(
      children: [
        for (final (index, nominee) in nominees.indexed)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Nominee ${index + 1}',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                      Text(
                        '${nominee['share_percent']?.toStringAsFixed(2) ?? '0'}% share',
                        style: TextStyle(
                          fontWeight: FontWeight.w500,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _buildInfoRow(context, 'Name', nominee['full_name']),
                  const SizedBox(height: 12),
                  _buildInfoRow(
                    context,
                    'Relationship',
                    nominee['relationship'],
                  ),
                  const SizedBox(height: 12),
                  _buildInfoRow(
                    context,
                    'Date of Birth',
                    PolicyDetailFormat.date(nominee['date_of_birth']),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildRidersList(BuildContext context, List riders) {
    return Column(
      children: [
        for (final rider in riders)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    rider['name'],
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 12),
                  _buildInfoRow(
                    context,
                    'Coverage Start Date',
                    PolicyDetailFormat.date(rider['coverage_start_date']),
                  ),
                  const SizedBox(height: 12),
                  _buildInfoRow(
                    context,
                    'Premium Amount',
                    PolicyDetailFormat.currency(
                      rider['installment_premium_inr'],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  String _formatInsuranceType(String? type) {
    if (type == null) return '—';
    return type[0].toUpperCase() + type.substring(1);
  }

  String _formatTotalPremium() =>
      PolicyDetailFormat.totalPremium(policy['premium_installment_total_inr']);
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Text(
        text,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}
