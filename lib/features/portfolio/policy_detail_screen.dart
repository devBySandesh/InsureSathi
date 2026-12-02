import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Formats numbers according to the Indian numbering system (lakhs, crores).
/// Example: 100000 → 1,00,000 | 10000000 → 1,00,00,000
class IndianNumberFormatter {
  /// Formats a plain digit string with Indian commas (lakhs, crores).
  /// Example: "1234567" → "12,34,567" | "1234567.50" → "12,34,567.50"
  static String formatIndian(String digits) {
    // Handle decimal part
    final parts = digits.split('.');
    final integerPart = parts[0];
    final decimalPart = parts.length > 1 ? '.${parts[1]}' : '';

    if (integerPart.length <= 3) return '$integerPart$decimalPart';

    // Indian system: first 3 digits, then groups of 2
    // e.g., 1234567 → 12,34,567
    final reversed = integerPart.split('').toList().reversed.join();
    final chunks = <String>[];
    chunks.add(reversed.substring(0, 3)); // first 3
    for (var i = 3; i < reversed.length; i += 2) {
      chunks.add(reversed.substring(i, math.min(i + 2, reversed.length)));
    }
    final formattedChunks = chunks.map((c) => c.split('').toList().reversed.join()).toList();
    return '${formattedChunks.reversed.join(',')}$decimalPart';
  }
}

/// A full-screen page for viewing all details of an active policy.
class PolicyDetailScreen extends StatelessWidget {
  const PolicyDetailScreen({
    super.key,
    required this.policy,
  });

  final Map<String, dynamic> policy;

  @override
  Widget build(BuildContext context) {
    final isLifeInsurance = policy['insurance_type'] == 'life';

    return Scaffold(
      appBar: AppBar(
        title: Text(policy['policy_number'] as String? ?? 'Policy Details'),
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
            _buildInfoRow(context, 'Insurance Type', _formatInsuranceType(policy['insurance_type'])),
            const SizedBox(height: 12),
            _buildInfoRow(context, 'Insurer', policy['insurer']?['name']),
            const SizedBox(height: 12),
            _buildInfoRow(context, 'Plan', _buildPlanName(policy)),
            const SizedBox(height: 12),
            _buildInfoRow(context, 'Status', _formatStatus(policy['record_status'])),

            const SizedBox(height: 24),

            // Section: Coverage and Premium
            _SectionHeader('Coverage & Premium'),
            const SizedBox(height: 8),
            _buildInfoRow(context, 'Coverage Start Date', _formatDate(policy['coverage_start_date'])),
            const SizedBox(height: 12),
            _buildInfoRow(context, 'Coverage End Date', _formatDate(policy['coverage_end_date'])),
            const SizedBox(height: 12),
            if (isLifeInsurance) ...[
              _buildInfoRow(context, 'Policy Term', _formatTermMonths(policy['policy_term_months'])),
              const SizedBox(height: 12),
              _buildInfoRow(context, 'Premium Paying Term', _formatTermMonths(policy['premium_paying_term_months'])),
              const SizedBox(height: 12),
            ],
            _buildInfoRow(context, 'Premium Amount', _formatCurrency(policy['installment_premium_inr'])),
            const SizedBox(height: 12),
            _buildInfoRow(context, 'Premium Frequency', _formatFrequency(policy['premium_frequency'])),
            const SizedBox(height: 12),
            _buildInfoRow(context, 'Next Premium Due Date', _formatDate(policy['next_premium_due_date'])),
            if (isLifeInsurance) ...[
              const SizedBox(height: 12),
              _buildInfoRow(context, 'Maturity Date', _formatDate(policy['maturity_date'])),
              const SizedBox(height: 12),
              _buildInfoRow(context, 'Basic Sum Assured', _formatCurrency(policy['basic_sum_assured_inr'])),
            ],

            const SizedBox(height: 24),

            // Section: Policyholder
            _SectionHeader('Policyholder'),
            const SizedBox(height: 8),
            _buildInfoRow(context, 'Name', policy['policyholder_name']),
            const SizedBox(height: 12),
            _buildInfoRow(context, 'Date of Birth', _formatDate(policy['policyholder_dob'])),
            const SizedBox(height: 12),
            _buildInfoRow(context, 'Phone', policy['policyholder_phone']),
            const SizedBox(height: 12),
            _buildInfoRow(context, 'Email', policy['policyholder_email']),
            const SizedBox(height: 12),
            _buildInfoRow(context, 'Address', policy['policyholder_address']),

            const SizedBox(height: 24),

            // Section: Nominees
            _SectionHeader('Nominees'),
            const SizedBox(height: 8),
            _buildNomineesList(context, policy['nominees']),

            // Section: Riders (if any)
            if ((policy['riders'] as List).isNotEmpty) ...[
              const SizedBox(height: 24),
              _SectionHeader('Riders'),
              const SizedBox(height: 8),
              _buildRidersList(context, policy['riders']),
            ],

            // Section: Insurer Details (if available)
            if (policy['insurer'] != null) ...[
              const SizedBox(height: 24),
              _SectionHeader('Insurer Details'),
              const SizedBox(height: 8),
              _buildInfoRow(context, 'Name', policy['insurer']['name']),
              const SizedBox(height: 12),
              if (policy['insurer']['website_url'] != null)
                _buildInfoRow(context, 'Website', policy['insurer']['website_url']),
              if (policy['insurer']['logo_url'] != null) ...[
                const SizedBox(height: 12),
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

            // Section: Plan Details (if available)
            if (policy['plan'] != null) ...[
              const SizedBox(height: 24),
              _SectionHeader('Plan Details'),
              const SizedBox(height: 8),
              _buildInfoRow(context, 'Name', policy['plan']['name']),
              const SizedBox(height: 12),
              _buildInfoRow(context, 'Code', policy['plan']['plan_code'] ?? '—'),
            ],

            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(BuildContext context, String label, String? value) {
    return Row(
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
        Expanded(
          child: Text(
            value ?? '—',
            style: const TextStyle(fontWeight: FontWeight.w500),
          ),
        ),
      ],
    );
  }

  Widget _buildNomineesList(BuildContext context, List nominees) {
    if (nominees.isEmpty) {
      return const Text('No nominees added.', style: TextStyle(color: Colors.grey));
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
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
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
                  _buildInfoRow(context, 'Relationship', nominee['relationship']),
                  const SizedBox(height: 12),
                  _buildInfoRow(context, 'Date of Birth', _formatDate(nominee['date_of_birth'])),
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
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildInfoRow(context, 'Coverage Start Date', _formatDate(rider['coverage_start_date'])),
                  const SizedBox(height: 12),
                  _buildInfoRow(context, 'Premium Amount', _formatCurrency(rider['installment_premium_inr'])),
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

  String _formatStatus(String? status) {
    if (status == null) return '—';
    if (status == 'approved') return 'Active';
    return status[0].toUpperCase() + status.substring(1);
  }

  String _buildPlanName(Map<String, dynamic> policy) {
    final plan = policy['plan'];
    final planNameAsPrinted = policy['plan_name_as_printed'];
    if (planNameAsPrinted != null && planNameAsPrinted.isNotEmpty) {
      return planNameAsPrinted;
    }
    if (plan != null) {
      final code = plan['plan_code'];
      final name = plan['name'];
      if (code != null && code.isNotEmpty) {
        return '$code - $name';
      }
      return name;
    }
    return '—';
  }

  String _formatDate(dynamic date) {
    if (date == null) return '—';
    final dateStr = date.toString();
    if (dateStr.isEmpty) return '—';
    try {
      final parsed = DateTime.parse(dateStr);
      return '${parsed.day}/${parsed.month}/${parsed.year}';
    } catch (_) {
      return dateStr;
    }
  }

  String _formatCurrency(dynamic value) {
    if (value == null) return '—';
    final str = value.toString();
    if (str.isEmpty) return '—';
    try {
      final amount = double.parse(str);
      final formatted = amount.toStringAsFixed(2);
      return '₹ ${IndianNumberFormatter.formatIndian(formatted)}';
    } catch (_) {
      return '₹ $str';
    }
  }

  String _formatFrequency(String? frequency) {
    if (frequency == null) return '—';
    switch (frequency) {
      case 'monthly':
        return 'Monthly';
      case 'quarterly':
        return 'Quarterly';
      case 'half_yearly':
        return 'Half-yearly';
      case 'annual':
        return 'Annual';
      case 'single':
        return 'Single Payment';
      default:
        return frequency[0].toUpperCase() + frequency.substring(1);
    }
  }

  String _formatTermMonths(dynamic months) {
    if (months == null) return '—';
    final m = int.tryParse(months.toString());
    if (m == null) return '—';
    final years = m ~/ 12;
    final remainingMonths = m % 12;
    if (years > 0 && remainingMonths > 0) {
      return '$years year${years > 1 ? 's' : ''} $remainingMonths month${remainingMonths > 1 ? 's' : ''}';
    } else if (years > 0) {
      return '$years year${years > 1 ? 's' : ''}';
    } else {
      return '$remainingMonths month${remainingMonths > 1 ? 's' : ''}';
    }
  }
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