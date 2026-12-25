import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/page_header.dart';
import 'policy_form_values.dart';
import 'policy_repository.dart';
import 'policyholder_picker.dart';

/// Formats numbers according to the Indian numbering system (lakhs, crores).
/// Example: 100000 → 1,00,000 | 10000000 → 1,00,00,000
class IndianNumberFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // Allow deletion/clearing
    if (newValue.text.isEmpty) {
      return newValue;
    }

    // Strip existing commas and non-digit/decimal characters
    final filtered = newValue.text.replaceAll(RegExp(r'[^0-9.]'), '');

    // Prevent multiple decimal points
    if ('.'.allMatches(filtered).length > 1) {
      return oldValue;
    }

    final parts = filtered.split('.');
    final integerPart = parts[0];
    final decimalPart = parts.length > 1 ? '.${parts[1]}' : '';

    // Format integer part with Indian commas
    final formattedInteger = formatIndian(integerPart);

    final newText = '$formattedInteger$decimalPart';
    return TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: newText.length),
      composing: TextRange.empty,
    );
  }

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
    final formattedChunks = chunks
        .map((c) => c.split('').toList().reversed.join())
        .toList();
    return '${formattedChunks.reversed.join(',')}$decimalPart';
  }

  /// Strips formatting to get raw numeric string for validation/storage
  static String stripFormatting(String formatted) {
    return formatted.replaceAll(',', '');
  }
}

/// A full-screen page for drafting and approving a policy.
class PolicyFormScreen extends StatefulWidget {
  const PolicyFormScreen({
    super.key,
    this.initialData,
    required this.options,
    required this.loadPolicyholders,
    required this.createPolicyholder,
    required this.onSave,
  });

  /// Optional initial data for editing an existing draft.
  final Map<String, dynamic>? initialData;
  final PolicyDraftOptions options;
  final Future<List<Policyholder>> Function() loadPolicyholders;
  final Future<Policyholder> Function(String id, Map<String, String> details)
  createPolicyholder;

  /// Called with the form data when the user saves.
  /// Returns true if saved successfully, false otherwise.
  final Future<bool> Function(Map<String, dynamic> data, PolicySaveMode mode)
  onSave;

  @override
  State<PolicyFormScreen> createState() => _PolicyFormScreenState();
}

class _PolicyFormScreenState extends State<PolicyFormScreen> {
  static const _totalShareHundredths = 10000;

  final _formKey = GlobalKey<FormState>();
  final _policyNumberKey = GlobalKey<FormFieldState<String>>();
  final _premiumDueDayKey = GlobalKey<FormFieldState<String>>();
  final _policyholderKey = GlobalKey<FormFieldState<Policyholder>>();
  PolicySaveMode? _saving;
  bool get _isSaving => _saving != null;
  bool _hasUnsavedChanges = false;
  String? _saveError;

  // Basic Policy Information
  final _policyNumber = TextEditingController();
  String? _selectedInsuranceType = 'life';
  String? _selectedInsurerId;
  String? _selectedPlanId;

  // Coverage Details
  final _coverageStartDate = TextEditingController();
  final _coverageEndDate = TextEditingController();
  bool _coverageEndIsEstimated = false;
  final _installmentPremium = TextEditingController();
  String? _selectedPremiumFrequency = 'annual';
  final _premiumDueDay = TextEditingController();

  // Policyholder
  Map<String, String> _policyholderPrefill = const {};
  final _nominees = <_NomineeFields>[];
  final _riders = <_RiderFields>[];

  // Life Policy Details (conditional)
  final _basicSumAssured = TextEditingController();
  final _maturityDate = TextEditingController();
  bool _hasCustomMaturityDate = false;
  final _policyTermYears = TextEditingController();
  final _premiumPayingTermYears = TextEditingController();

  @override
  void initState() {
    super.initState();
    _populateInitialData();
    final savedNominees = widget.initialData?['policy_nominees'] as List?;
    if (savedNominees != null) {
      _nominees.addAll(
        savedNominees.cast<Map<String, dynamic>>().map(_NomineeFields.new),
      );
    }
    if (_nominees.isEmpty) _nominees.add(_NomineeFields());
    final savedRiders = widget.initialData?['policy_riders'];
    if (savedRiders is List) {
      _riders.addAll(
        savedRiders.whereType<Map<String, dynamic>>().map(_RiderFields.new),
      );
    }
  }

  void _populateInitialData() {
    final data = widget.initialData;
    if (data == null) return;

    _policyNumber.text = data['policy_number'] ?? '';
    _selectedInsuranceType = data['insurance_type'] as String?;
    final insurerId = data['insurer_id'];
    if (widget.options.insurers.any((insurer) => insurer.id == insurerId)) {
      _selectedInsurerId = insurerId as String;
    }
    final planId = data['plan_id'];
    if (widget.options.plans.any(
      (plan) => plan.id == planId && plan.insurerId == _selectedInsurerId,
    )) {
      _selectedPlanId = planId as String;
    }
    _coverageStartDate.text = data['coverage_start_date'] ?? '';
    _coverageEndDate.text = data['coverage_end_date'] ?? '';
    _installmentPremium.text = IndianNumberFormatter.formatIndian(
      data['installment_premium_inr']?.toString() ?? '',
    );
    _selectedPremiumFrequency = data['premium_frequency'] as String?;
    final savedDueDay = data.containsKey('premium_due_day')
        ? data['premium_due_day']
        : DateTime.tryParse(data['next_premium_due_date'] as String? ?? '')
              ?.day;
    _premiumDueDay.text = savedDueDay?.toString() ?? '';

    // Policyholder details
    _policyholderPrefill =
        data['policyholder_prefill'] as Map<String, String>? ?? const {};

    // Life policy details
    _basicSumAssured.text = IndianNumberFormatter.formatIndian(
      data['basic_sum_assured_inr']?.toString() ?? '',
    );
    _maturityDate.text = data['maturity_date'] ?? '';
    _policyTermYears.text =
        data['policy_term_years'] as String? ??
        _formatTermYears(data['policy_term_months']);
    _premiumPayingTermYears.text =
        data['premium_paying_term_years'] as String? ??
        _formatTermYears(data['premium_paying_term_months']);
    _updateMaturityPreference();
    _updateCoverageDates();
  }

  @override
  void dispose() {
    _policyNumber.dispose();
    _coverageStartDate.dispose();
    _coverageEndDate.dispose();
    _installmentPremium.dispose();
    _premiumDueDay.dispose();
    for (final nominee in _nominees) {
      nominee.dispose();
    }
    for (final rider in _riders) {
      rider.dispose();
    }
    _basicSumAssured.dispose();
    _maturityDate.dispose();
    _policyTermYears.dispose();
    _premiumPayingTermYears.dispose();
    super.dispose();
  }

  Future<void> _pickDate(
    TextEditingController controller,
    VoidCallback? onChanged, {
    bool isBirthDate = false,
  }) async {
    if (_isSaving) return;
    final today = DateUtils.dateOnly(DateTime.now());
    final firstDate = DateTime(isBirthDate ? 1900 : 2000);
    final lastDate = isBirthDate ? today : DateTime(2100, 12, 31);
    final storedDate = DateTime.tryParse(controller.text) ?? today;
    final initialDate = isBirthDate && storedDate.isAfter(today)
        ? today
        : storedDate;
    final date = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: initialDate.isBefore(firstDate) ? initialDate : firstDate,
      lastDate: initialDate.isAfter(lastDate) ? initialDate : lastDate,
    );
    if (date != null && mounted && !_isSaving) {
      setState(() {
        controller.text = _formatDate(date);
        onChanged?.call();
      });
    }
  }

  static String _formatDate(DateTime date) =>
      date.toIso8601String().split('T').first;

  bool get _isLifeInsurance => _selectedInsuranceType == 'life';

  void _updateCoverageDates() {
    final start = DateTime.tryParse(_coverageStartDate.text);
    final termMonths = parsePolicyTermMonths(_policyTermYears.text, minimum: 1);
    if (_isLifeInsurance && start != null && termMonths != null) {
      final targetMonth = DateTime.utc(start.year, start.month + termMonths);
      final lastDay = DateTime.utc(targetMonth.year, targetMonth.month + 1, 0);
      final end = DateTime.utc(
        targetMonth.year,
        targetMonth.month,
        math.min(start.day, lastDay.day),
      );
      _coverageEndDate.text = _formatDate(end);
      _coverageEndIsEstimated = true;
    } else if (_coverageEndIsEstimated) {
      _coverageEndDate.clear();
      _coverageEndIsEstimated = false;
    }

    if (_isLifeInsurance && !_hasCustomMaturityDate) {
      _maturityDate.text = _coverageEndDate.text;
    }
  }

  void _updateMaturityPreference() {
    _hasCustomMaturityDate =
        _maturityDate.text.isNotEmpty &&
        _maturityDate.text != _coverageEndDate.text;
  }

  static String? _optionalText(TextEditingController controller) {
    final value = controller.text.trim();
    return value.isEmpty ? null : value;
  }

  static String? _optionalMoney(TextEditingController controller) {
    final value = controller.text.trim();
    if (value.isEmpty) return null;
    return IndianNumberFormatter.stripFormatting(value);
  }

  Future<PolicySaveMode?> _confirmPolicySave() => showDialog<PolicySaveMode>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      title: const Text('Save this policy?'),
      content: const Text(
        'Once saved, you can’t edit this policy. '
        'If you’re unsure, save it as a draft.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Keep Editing'),
        ),
        TextButton(
          onPressed: () =>
              Navigator.of(dialogContext).pop(PolicySaveMode.draft),
          child: const Text('Save as Draft'),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.of(dialogContext).pop(PolicySaveMode.approved),
          child: const Text('Confirm Save'),
        ),
      ],
    ),
  );

  Future<void> _save(PolicySaveMode requestedMode) async {
    final route = ModalRoute.of(context);
    if (_isSaving || route == null || !route.isCurrent) return;
    FocusScope.of(context).unfocus();
    final numberField = _policyNumberKey.currentState!;
    final dueDayField = _premiumDueDayKey.currentState!;
    final invalidField = switch (requestedMode) {
      PolicySaveMode.draft when !numberField.validate() => numberField,
      PolicySaveMode.draft
          when _premiumDueDay.text.isNotEmpty && !dueDayField.validate() =>
        dueDayField,
      PolicySaveMode.draft => null,
      PolicySaveMode.approved =>
        _formKey.currentState!.validateGranularly().firstOrNull,
    };
    if (invalidField != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (invalidField.mounted) {
          Scrollable.ensureVisible(invalidField.context, alignment: 0.15);
        }
      });
      return;
    }

    final mode = requestedMode == PolicySaveMode.approved
        ? await _confirmPolicySave()
        : requestedMode;
    if (!mounted || !route.isCurrent || _isSaving || mode == null) return;

    setState(() {
      _saving = mode;
      _saveError = null;
    });

    final data = <String, dynamic>{
      'policy_number': _optionalText(_policyNumber),
      'insurance_type': _selectedInsuranceType,
      'insurer_id': _selectedInsurerId,
      'plan_id': _selectedPlanId,
      'plan_name_as_printed': widget.initialData?['plan_name_as_printed'],
      'coverage_start_date': _optionalText(_coverageStartDate),
      'coverage_end_date': _optionalText(_coverageEndDate),
      'installment_premium_inr': _optionalMoney(_installmentPremium),
      'premium_frequency': _selectedPremiumFrequency,
      // Older drafts already have a billing month.
      'next_premium_due_date': widget.initialData?['next_premium_due_date'],
      'premium_due_day': int.tryParse(_premiumDueDay.text, radix: 10),
      ..._policyholderPrefill,
      'policyholder_id': _policyholderKey.currentState!.value?.id,
      'policy_nominees': [for (final nominee in _nominees) nominee.toJson()],
      'policy_riders': [for (final rider in _riders) rider.toJson()],
    };

    if (_isLifeInsurance || mode == PolicySaveMode.draft) {
      data.addAll({
        'basic_sum_assured_inr': _optionalMoney(_basicSumAssured),
        'proposal_date': widget.initialData?['proposal_date'],
        'maturity_date': _optionalText(_maturityDate),
        'policy_term_years': _policyTermYears.text,
        'premium_paying_term_years': _premiumPayingTermYears.text,
        'policy_term_months': parsePolicyTermMonths(
          _policyTermYears.text,
          minimum: 1,
        ),
        'premium_paying_term_months': parsePolicyTermMonths(
          _premiumPayingTermYears.text,
          minimum: 0,
        ),
      });
    }

    var saved = false;
    try {
      saved = await widget.onSave(data, mode);
    } catch (_) {
      // Keep the entered data available for retry.
    }
    if (!mounted) return;

    if (!saved) {
      setState(() {
        _saving = null;
        _saveError = mode == PolicySaveMode.draft
            ? 'Could not save the draft. Try again.'
            : 'Could not save the policy. Try again.';
      });
      return;
    }

    Navigator.of(context).pop(mode);
  }

  Future<bool> _onWillPop() async {
    if (_isSaving) return false;
    if (!_hasUnsavedChanges) return true;

    final shouldPop = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text(
          'You have unsaved changes. Are you sure you want to leave?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Stay'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return shouldPop ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final saveError = _saveError;

    return PopScope(
      canPop: !_isSaving && !_hasUnsavedChanges,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop && !_isSaving) {
          final shouldPop = await _onWillPop();
          if (shouldPop && context.mounted) {
            Navigator.of(context).pop();
          }
        }
      },
      child: Scaffold(
        appBar: PageHeader(
          title: widget.initialData == null
              ? 'New Policy Draft'
              : 'Edit Policy Draft',
        ),
        body: Form(
          key: _formKey,
          onChanged: () {
            if (!_hasUnsavedChanges || _saveError != null) {
              setState(() {
                _hasUnsavedChanges = true;
                _saveError = null;
              });
            }
          },
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Section: Basic Policy Information
                _SectionHeader('Basic Information'),
                const SizedBox(height: 8),
                _buildInsuranceTypeField(),
                const SizedBox(height: 16),
                _buildInsurerField(),
                const SizedBox(height: 16),
                _buildPlanField(),
                const SizedBox(height: 16),
                _buildPolicyNumberField(),

                const SizedBox(height: 24),

                // Section: Policyholder
                _SectionHeader('Policyholder'),
                const SizedBox(height: 8),
                _buildPolicyholderField(),

                const SizedBox(height: 24),
                _buildNomineeSection(),

                const SizedBox(height: 24),

                // Section: Coverage and Premium
                _SectionHeader('Coverage & Premium'),
                const SizedBox(height: 8),
                _buildCoverageStartDateField(),
                const SizedBox(height: 16),
                if (_isLifeInsurance) ...[
                  _buildPolicyTermYearsField(),
                  const SizedBox(height: 16),
                  _buildPremiumPayingTermYearsField(),
                  const SizedBox(height: 16),
                ],
                _buildCoverageEndDateField(),
                const SizedBox(height: 16),
                if (_isLifeInsurance) ...[
                  _buildBasicSumAssuredField(),
                  const SizedBox(height: 16),
                ],
                _buildInstallmentPremiumField(),
                const SizedBox(height: 16),
                _buildPremiumFrequencyField(),
                const SizedBox(height: 16),
                _buildPremiumDueDayField(),
                if (_isLifeInsurance) ...[
                  const SizedBox(height: 16),
                  _buildMaturityDateField(),
                ],
                const SizedBox(height: 24),
                _buildRiderSection(),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                if (saveError != null)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      saveError,
                      style: TextStyle(color: colors.error),
                    ),
                  ),
                Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: _isSaving
                            ? null
                            : () async {
                                final shouldPop = await _onWillPop();
                                if (shouldPop && context.mounted) {
                                  Navigator.of(context).pop();
                                }
                              },
                        child: const Text('Cancel'),
                      ),
                    ),
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: _isSaving
                            ? null
                            : () => _save(PolicySaveMode.draft),
                        child: Text(
                          _saving == PolicySaveMode.draft
                              ? 'Saving…'
                              : 'Save Draft',
                        ),
                      ),
                    ),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: _isSaving
                            ? null
                            : () => _save(PolicySaveMode.approved),
                        child: Text(
                          _saving == PolicySaveMode.approved
                              ? 'Saving…'
                              : 'Save Policy',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---- Field Builders ----

  Widget _buildInsuranceTypeField() {
    return DropdownButtonFormField<String>(
      initialValue: _selectedInsuranceType,
      isExpanded: true,
      decoration: _decoration('Insurance Type', Icons.category_outlined),
      validator: (value) => value == null ? 'Select an insurance type.' : null,
      items: const [
        DropdownMenuItem(child: Text('None')),
        DropdownMenuItem(value: 'life', child: Text('Life')),
        DropdownMenuItem(value: 'health', child: Text('Health')),
        DropdownMenuItem(value: 'motor', child: Text('Motor')),
        DropdownMenuItem(value: 'property', child: Text('Property')),
        DropdownMenuItem(value: 'travel', child: Text('Travel')),
        DropdownMenuItem(value: 'other', child: Text('Other')),
      ],
      onChanged: _isSaving
          ? null
          : (value) => setState(() {
              _selectedInsuranceType = value;
              _updateCoverageDates();
            }),
    );
  }

  Widget _buildPolicyNumberField() {
    return TextFormField(
      key: _policyNumberKey,
      controller: _policyNumber,
      readOnly: _isSaving,
      decoration: _decoration('Policy Number', Icons.badge_outlined),
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.next,
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      validator: (value) {
        final text = value?.trim() ?? '';
        if (text.isEmpty) return 'Policy number is required.';
        return RegExp(r'^[0-9]+$').hasMatch(text)
            ? null
            : 'Policy number must contain only digits.';
      },
    );
  }

  Widget _buildInsurerField() {
    return DropdownButtonFormField<String>(
      initialValue: _selectedInsurerId,
      isExpanded: true,
      decoration: _decoration('Insurer', Icons.business_outlined),
      validator: (value) => value == null ? 'Select an insurer.' : null,
      items: [
        const DropdownMenuItem(child: Text('Select insurer')),
        for (final insurer in widget.options.insurers)
          DropdownMenuItem(
            value: insurer.id,
            child: Text(insurer.name, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: _isSaving
          ? null
          : (value) {
              if (_selectedInsurerId == value) return;
              setState(() {
                _selectedInsurerId = value;
                _selectedPlanId = null;
              });
            },
    );
  }

  Widget _buildPlanField() {
    final filteredPlans = [
      for (final plan in widget.options.plans)
        if (plan.insurerId == _selectedInsurerId)
          (id: plan.id, name: plan.name, code: plan.code),
    ];
    return DropdownButtonFormField<String>(
      key: ValueKey(_selectedInsurerId),
      initialValue: _selectedPlanId,
      isExpanded: true,
      decoration: _decoration('Plan Code', Icons.description_outlined),
      items: [
        const DropdownMenuItem(child: Text('Select plan code')),
        for (final plan in filteredPlans)
          DropdownMenuItem(
            value: plan.id,
            child: Text(
              plan.code != null && plan.code!.isNotEmpty
                  ? '${plan.code} - ${plan.name}'
                  : plan.name,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: _selectedInsurerId == null || _isSaving
          ? null
          : (value) => setState(() => _selectedPlanId = value),
    );
  }

  Widget _buildCoverageStartDateField() => _buildDateField(
    'Coverage Start Date',
    Icons.calendar_today_outlined,
    _coverageStartDate,
    requiredError: 'Choose a coverage start date.',
    onChanged: _updateCoverageDates,
  );

  Widget _buildCoverageEndDateField() {
    const label = 'Coverage End Date';
    const icon = Icons.event_outlined;
    if (_coverageEndIsEstimated ||
        (_isLifeInsurance && _coverageEndDate.text.isEmpty)) {
      final colors = Theme.of(context).colorScheme;
      return TextField(
        controller: _coverageEndDate,
        readOnly: true,
        canRequestFocus: false,
        decoration: _decoration(label, icon).copyWith(
          suffixIcon: _coverageEndIsEstimated
              ? Align(
                  alignment: AlignmentDirectional.centerEnd,
                  widthFactor: 1,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(end: 12),
                    child: Badge(
                      label: const Text('Estimated'),
                      backgroundColor: colors.secondaryContainer,
                      textColor: colors.onSecondaryContainer,
                    ),
                  ),
                )
              : null,
        ),
      );
    }

    return _buildDateField(
      label,
      icon,
      _coverageEndDate,
      onChanged: _updateCoverageDates,
      requiredError: 'Choose a coverage end date.',
      validate: (end) => _validateDateAfterStart(end, 'end date'),
    );
  }

  String? _validateDateAfterStart(DateTime date, String label) {
    final start = DateTime.tryParse(_coverageStartDate.text);
    return start != null && date.isBefore(start)
        ? 'The $label must be on or after the coverage start date.'
        : null;
  }

  Widget _buildInstallmentPremiumField() {
    return TextFormField(
      controller: _installmentPremium,
      readOnly: _isSaving,
      decoration: _decoration(
        'Premium Amount (₹)',
        Icons.currency_rupee_outlined,
      ),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textInputAction: TextInputAction.next,
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      inputFormatters: [IndianNumberFormatter()],
      validator: (value) => _validateRequiredAmount(
        IndianNumberFormatter.stripFormatting(value ?? ''),
        'Enter the premium amount.',
      ),
    );
  }

  Widget _buildPremiumFrequencyField() {
    return DropdownButtonFormField<String>(
      initialValue: _selectedPremiumFrequency,
      isExpanded: true,
      decoration: _decoration('Premium Frequency', Icons.repeat_outlined),
      validator: (value) =>
          value == null ? 'Select a premium frequency.' : null,
      items: [
        const DropdownMenuItem(child: Text('None')),
        for (final frequency in premiumFrequencyLabels.entries)
          DropdownMenuItem(value: frequency.key, child: Text(frequency.value)),
      ],
      onChanged: _isSaving
          ? null
          : (value) => setState(() => _selectedPremiumFrequency = value),
    );
  }

  Widget _buildPremiumDueDayField() {
    final isOptional = _selectedPremiumFrequency == 'single';
    return TextFormField(
      key: _premiumDueDayKey,
      controller: _premiumDueDay,
      readOnly: _isSaving,
      decoration: _decoration('Premium Due Date', Icons.event_available_outlined)
          .copyWith(
            helperText: isOptional
                ? 'Optional. Enter a date from 1 to 31.'
                : 'Enter a valid date from 1-31.',
            helperMaxLines: 2,
          ),
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.next,
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      validator: (value) {
        if (isOptional && (value?.isEmpty ?? true)) return null;
        final day = int.tryParse(value ?? '', radix: 10);
        return day == null || day < 1 || day > 31
            ? 'Enter a date from 1 to 31.'
            : null;
      },
    );
  }

  Widget _buildPolicyholderField() {
    return FormField<Policyholder>(
      key: _policyholderKey,
      initialValue:
          widget.initialData?['selected_policyholder'] as Policyholder?,
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      validator: (holder) => holder == null ? 'Select a policyholder.' : null,
      builder: (field) {
        final holder = field.value;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            if (holder != null) ...[
              Text(holder.name, style: Theme.of(context).textTheme.titleMedium),
              if (holder.contact case final contact?) Text(contact),
            ] else if (_policyholderPrefill.isNotEmpty)
              const Text(
                'Open "Add New" to finish the policyholder details saved in this draft.',
              ),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _isSaving ? null : () => _pickPolicyholder(field),
                  icon: Icon(
                    holder == null
                        ? Icons.person_add_outlined
                        : Icons.swap_horiz,
                  ),
                  label: Text(holder == null ? 'Add Policyholder' : 'Change'),
                ),
                if (holder != null)
                  TextButton(
                    onPressed: _isSaving ? null : () => field.didChange(null),
                    child: const Text('Clear'),
                  ),
              ],
            ),
            if (field.errorText case final error?)
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _pickPolicyholder(FormFieldState<Policyholder> field) async {
    final holder = await showDialog<Policyholder>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PolicyholderPicker(
        load: widget.loadPolicyholders,
        create: widget.createPolicyholder,
        prefill: _policyholderPrefill,
      ),
    );
    if (holder == null || !field.mounted) return;
    _policyholderPrefill = const {};
    field.didChange(holder);
  }

  Widget _buildNomineeSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionHeader('Nominees'),
        const Text('At least one nominee is required to save a policy.'),
        for (final (index, nominee) in _nominees.indexed)
          Padding(
            key: ObjectKey(nominee),
            padding: const EdgeInsets.only(top: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Nominee ${index + 1}',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    Text('${_nomineeShare(index).toStringAsFixed(2)}% share'),
                    if (_nominees.length > 1)
                      IconButton(
                        tooltip: 'Remove nominee ${index + 1}',
                        onPressed: _isSaving
                            ? null
                            : () => _removeNominee(nominee),
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: nominee.name,
                  readOnly: _isSaving,
                  decoration: _decoration('Full Name', Icons.person_outline),
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                  validator: (name) => (name?.trim().isEmpty ?? true)
                      ? 'Enter the nominee’s full name.'
                      : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: nominee.relationship,
                  isExpanded: true,
                  decoration: _decoration('Relationship', Icons.people_outline),
                  autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                  validator: (value) => value == null
                      ? 'Select the nominee’s relationship.'
                      : null,
                  items: [
                    const DropdownMenuItem(child: Text('None')),
                    if (nominee.relationship case final saved?
                        when !nomineeRelationships.contains(saved))
                      DropdownMenuItem(
                        value: saved,
                        child: Text(saved, overflow: TextOverflow.ellipsis),
                      ),
                    for (final relationship in nomineeRelationships)
                      DropdownMenuItem(
                        value: relationship,
                        child: Text(relationship),
                      ),
                  ],
                  onChanged: _isSaving
                      ? null
                      : (value) =>
                            _editDraft(() => nominee.relationship = value),
                ),
                const SizedBox(height: 12),
                _buildDateField(
                  'Nominee Date of Birth',
                  Icons.cake_outlined,
                  nominee.dateOfBirth,
                  isBirthDate: true,
                  requiredError: 'Choose a date of birth.',
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            onPressed: _isSaving || _nominees.length >= _totalShareHundredths
                ? null
                : () => _editDraft(() => _nominees.add(_NomineeFields())),
            icon: const Icon(Icons.add),
            label: const Text('Add nominee'),
          ),
        ),
      ],
    );
  }

  double _nomineeShare(int index) {
    final count = _nominees.length;
    final baseShare = _totalShareHundredths ~/ count;
    final remainder = _totalShareHundredths % count;
    return (baseShare + (index < remainder ? 1 : 0)) / 100;
  }

  void _removeNominee(_NomineeFields nominee) {
    _editDraft(() => _nominees.remove(nominee));
    WidgetsBinding.instance.addPostFrameCallback((_) => nominee.dispose());
  }

  void _editDraft(VoidCallback edit) {
    setState(() {
      edit();
      _hasUnsavedChanges = true;
      _saveError = null;
    });
  }

  Widget _buildRiderSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionHeader('Riders'),
        if (_riders.isNotEmpty && _coverageStartDate.text.isNotEmpty)
          Text('Rider coverage starts on ${_coverageStartDate.text}.'),
        for (final (index, rider) in _riders.indexed)
          Padding(
            key: ObjectKey(rider),
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: Text('Rider ${index + 1}')),
                    IconButton(
                      tooltip: 'Remove rider ${index + 1}',
                      onPressed: _isSaving
                          ? null
                          : () {
                              _editDraft(() => _riders.remove(rider));
                              WidgetsBinding.instance.addPostFrameCallback(
                                (_) => rider.dispose(),
                              );
                            },
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                  ],
                ),
                TextFormField(
                  controller: rider.name,
                  readOnly: _isSaving,
                  decoration: _decoration('Rider Name', Icons.shield_outlined),
                  textInputAction: TextInputAction.next,
                  textCapitalization: TextCapitalization.words,
                  autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                  validator: (value) => (value?.trim().isEmpty ?? true)
                      ? 'Enter the rider name.'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: rider.premium,
                  readOnly: _isSaving,
                  decoration: _decoration(
                    'Installment Premium (₹)',
                    Icons.currency_rupee_outlined,
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [_RiderFields.amountFormatter],
                  autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                  validator: _RiderFields.validateAmount,
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            onPressed: _isSaving
                ? null
                : () => _editDraft(() => _riders.add(_RiderFields())),
            icon: const Icon(Icons.add),
            label: const Text('Add Rider'),
          ),
        ),
      ],
    );
  }

  // Life Policy Details Fields
  Widget _buildBasicSumAssuredField() {
    return TextFormField(
      controller: _basicSumAssured,
      readOnly: _isSaving,
      decoration: _decoration(
        'Basic Sum Assured (₹)',
        Icons.account_balance_outlined,
      ),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textInputAction: TextInputAction.next,
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      inputFormatters: [IndianNumberFormatter()],
      validator: (value) => _validateRequiredAmount(
        IndianNumberFormatter.stripFormatting(value ?? ''),
        'Enter the basic sum assured.',
      ),
    );
  }

  Widget _buildMaturityDateField() => _buildDateField(
    'Maturity Date',
    Icons.flag_outlined,
    _maturityDate,
    defaultValue: _optionalText(_coverageEndDate),
    onChanged: _updateMaturityPreference,
    requiredError: 'Choose a maturity date.',
    validate: (date) => _validateDateAfterStart(date, 'maturity date'),
  );

  Widget _buildDateField(
    String label,
    IconData icon,
    TextEditingController controller, {
    String? defaultValue,
    VoidCallback? onChanged,
    String? Function(DateTime)? validate,
    bool isBirthDate = false,
    String? requiredError,
  }) {
    return TextFormField(
      controller: controller,
      readOnly: true,
      decoration: _decoration(label, icon).copyWith(
        suffixIcon: controller.text.isEmpty || controller.text == defaultValue
            ? null
            : IconButton(
                tooltip: defaultValue == null
                    ? 'Clear $label'
                    : 'Use Coverage End Date',
                onPressed: _isSaving
                    ? null
                    : () => setState(() {
                        controller.text = defaultValue ?? '';
                        onChanged?.call();
                      }),
                icon: Icon(
                  defaultValue == null ? Icons.clear : Icons.restart_alt,
                ),
              ),
      ),
      onTap: _isSaving
          ? null
          : () => _pickDate(controller, onChanged, isBirthDate: isBirthDate),
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      validator: (value) {
        final text = value?.trim() ?? '';
        if (text.isEmpty) {
          return requiredError;
        }
        final date = DateTime.tryParse(text);
        if (date == null || _formatDate(date) != text) {
          return 'Choose a valid date.';
        }
        if (isBirthDate && date.isAfter(DateTime.now())) {
          return 'Choose a date of birth on or before today.';
        }
        return validate?.call(date);
      },
    );
  }

  Widget _buildPolicyTermYearsField() {
    return TextFormField(
      controller: _policyTermYears,
      readOnly: _isSaving,
      decoration: _decoration('Policy Term (years)', Icons.timeline_outlined),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textInputAction: TextInputAction.next,
      onChanged: (_) => setState(_updateCoverageDates),
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      validator: (value) => _validateTerm(
        value,
        minimum: 1,
        requiredError: 'Enter the policy term.',
      ),
    );
  }

  Widget _buildPremiumPayingTermYearsField() {
    return TextFormField(
      controller: _premiumPayingTermYears,
      readOnly: _isSaving,
      decoration: _decoration(
        'Premium Paying Term (years)',
        Icons.payments_outlined,
      ),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textInputAction: TextInputAction.next,
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      validator: (value) {
        final error = _validateTerm(
          value,
          minimum: 0,
          requiredError: 'Enter the premium paying term.',
        );
        if (error != null) return error;
        final policyMonths = parsePolicyTermMonths(
          _policyTermYears.text,
          minimum: 1,
        );
        final payingMonths = parsePolicyTermMonths(value, minimum: 0)!;
        return policyMonths != null && payingMonths > policyMonths
            ? 'The premium paying term cannot exceed the policy term.'
            : null;
      },
    );
  }

  static String? _validateRequiredAmount(String? value, String requiredError) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return requiredError;

    final amount = double.tryParse(text);
    if (amount == null ||
        !amount.isFinite ||
        amount < 0.01 ||
        amount > 999999999999.99) {
      return 'Use an amount from ₹0.01 to ₹999,999,999,999.99.';
    }
    if (amount != double.parse(amount.toStringAsFixed(2))) {
      return 'Use up to two decimal places.';
    }
    return null;
  }

  static String _formatTermYears(Object? value) {
    final months = int.tryParse(value?.toString() ?? '');
    if (months == null) return '';
    if (months % monthsPerYear == 0) {
      return (months ~/ monthsPerYear).toString();
    }
    // Two decimal places distinguish every whole month when converted back.
    return (months / monthsPerYear)
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'0$'), '');
  }

  static String? _validateTerm(
    String? value, {
    required int minimum,
    required String requiredError,
  }) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return requiredError;
    if (parsePolicyTermMonths(text, minimum: minimum) == null) {
      final minimumYears = minimum == 0 ? '0' : '$minPolicyTermYears';
      return 'Enter a term from $minimumYears to 2,730.58 years.';
    }
    return null;
  }

  static InputDecoration _decoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon),
      errorMaxLines: 2,
      border: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
      ),
    );
  }
}

class _RiderFields {
  _RiderFields([Map<String, dynamic>? data])
    : name = TextEditingController(text: data?['name']?.toString()),
      premium = TextEditingController(
        text: _formatAmount(data?['installment_premium_inr']?.toString() ?? ''),
      );

  static final _amountInput = RegExp(r'^[0-9]*\.?[0-9]*$');
  static final _validAmount = RegExp(
    r'^(?:[0-9]+(?:\.[0-9]{1,2})?|\.[0-9]{1,2})$',
  );
  static final amountFormatter = TextInputFormatter.withFunction((_, value) {
    final text = _formatAmount(value.text);
    return text == value.text
        ? value
        : TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
          );
  });

  final TextEditingController name;
  final TextEditingController premium;

  static String _formatAmount(String text) {
    final digits = IndianNumberFormatter.stripFormatting(text);
    return _amountInput.hasMatch(digits)
        ? IndianNumberFormatter.formatIndian(digits)
        : text;
  }

  static String? validateAmount(String? value) {
    final amount = IndianNumberFormatter.stripFormatting(value?.trim() ?? '');
    if (amount.isEmpty) return 'Enter the rider premium.';
    if (!_validAmount.hasMatch(amount) ||
        double.parse(amount) > 999999999999.99) {
      return 'Use ₹0 to ₹999,999,999,999.99 with up to two decimal places.';
    }
    return null;
  }

  Map<String, String?> toJson() => {
    'name': _PolicyFormScreenState._optionalText(name),
    'installment_premium_inr': _PolicyFormScreenState._optionalMoney(premium),
  };

  void dispose() {
    name.dispose();
    premium.dispose();
  }
}

class _NomineeFields {
  _NomineeFields([Map<String, dynamic>? data])
    : id = data?['id'] as String? ?? PolicyRepository.newId(),
      name = TextEditingController(text: data?['full_name'] as String?),
      dateOfBirth = TextEditingController(
        text: data?['date_of_birth'] as String?,
      ) {
    final savedRelationship = (data?['relationship'] as String? ?? '').trim();
    relationship = savedRelationship.isEmpty ? null : savedRelationship;
  }

  final String id;
  final TextEditingController name;
  String? relationship;
  final TextEditingController dateOfBirth;

  Map<String, dynamic> toJson() => {
    'id': id,
    'full_name': name.text.trim(),
    'relationship': relationship ?? '',
    'date_of_birth': dateOfBirth.text.trim(),
  };

  void dispose() {
    name.dispose();
    dateOfBirth.dispose();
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
