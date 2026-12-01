import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'insurance_plan_repository.dart';
import 'insurer_repository.dart';

const _contentWidthFactor = 0.9;

class PlanInfoScreen extends StatefulWidget {
  const PlanInfoScreen({
    super.key,
    required this.planRepository,
    required this.insurerRepository,
  });

  final InsurancePlanRepository planRepository;
  final InsurerRepository insurerRepository;

  @override
  State<PlanInfoScreen> createState() => _PlanInfoScreenState();
}

class _PlanInfoScreenState extends State<PlanInfoScreen> {
  late Future<_LoadedData> _data;
  String? _removingId;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() {
      _data = _loadData();
    });
  }

  Future<_LoadedData> _loadData() async {
    final (plans, insurers) = await (
      widget.planRepository.list(),
      widget.insurerRepository.list(),
    ).wait;
    return _LoadedData(plans: plans, insurers: insurers);
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _addPlan() async {
    final data = await _loadData();
    if (!mounted) return;

    final added = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => FractionallySizedBox(
        widthFactor: _contentWidthFactor,
        child: _AddPlanDialog(
          repository: widget.planRepository,
          insurers: data.insurers,
        ),
      ),
    );
    if (!mounted || added != true) return;

    _reload();
    _showMessage('Plan added.');
  }

  Future<void> _removePlan(InsurancePlan plan) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Remove plan?'),
        content: Text('Remove ${plan.name} from the shared plan list?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _removingId != null) return;

    setState(() => _removingId = plan.id);
    final bool removed;
    try {
      removed = await widget.planRepository.remove(plan.id);
    } catch (error) {
      if (!mounted) return;

      _showMessage(
        error is PostgrestException && error.code == '23503'
            ? 'This plan is linked to a policy.'
            : 'Could not remove the plan. Try again.',
      );
      return;
    } finally {
      if (mounted) setState(() => _removingId = null);
    }
    if (!mounted) return;

    _reload();
    _showMessage(
      removed ? 'Plan removed.' : 'Could not remove this plan.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colors.surfaceContainerLow,
      appBar: AppBar(
        title: const Text('Plan Info'),
        backgroundColor: colors.surfaceContainerLow,
      ),
      body: SafeArea(
        child: Center(
          child: FractionallySizedBox(
            widthFactor: _contentWidthFactor,
            child: FutureBuilder<_LoadedData>(
              future: _data,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(
                    child: CircularProgressIndicator(
                      semanticsLabel: 'Loading plans',
                    ),
                  );
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 12,
                        children: [
                          const Text('Could not load plans.'),
                          FilledButton.tonal(
                            onPressed: _reload,
                            child: const Text('Try again'),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final data = snapshot.requireData;
                final plansByInsurer = <String, List<InsurancePlan>>{};
                for (final plan in data.plans) {
                  plansByInsurer.putIfAbsent(plan.insurerId, () => []).add(plan);
                }

                if (data.plans.isEmpty) {
                  return const Center(child: Text('No plans yet.'));
                }

                return ListView.separated(
                  padding: const EdgeInsets.only(top: 12, bottom: 92),
                  itemCount: data.insurers.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 24),
                  itemBuilder: (context, index) {
                    final insurer = data.insurers[index];
                    final plans = plansByInsurer[insurer.id] ?? [];
                    if (plans.isEmpty) return const SizedBox.shrink();

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(left: 4, bottom: 8),
                          child: Text(
                            insurer.name,
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: colors.primary,
                            ),
                          ),
                        ),
                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          padding: EdgeInsets.zero,
                          itemCount: plans.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 10),
                          itemBuilder: (context, planIndex) {
                            final plan = plans[planIndex];
                            return _PlanTile(
                              key: ValueKey(plan.id),
                              plan: plan,
                              isRemoving: _removingId == plan.id,
                              onRemove: _removingId == null
                                  ? () => _removePlan(plan)
                                  : null,
                            );
                          },
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _removingId == null ? _addPlan : null,
        icon: const Icon(Icons.add),
        label: const Text('Add plan'),
      ),
    );
  }
}

class _LoadedData {
  const _LoadedData({
    required this.plans,
    required this.insurers,
  });

  final List<InsurancePlan> plans;
  final List<Insurer> insurers;
}

class _PlanTile extends StatelessWidget {
  const _PlanTile({
    super.key,
    required this.plan,
    required this.isRemoving,
    required this.onRemove,
  });

  final InsurancePlan plan;
  final bool isRemoving;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Card.outlined(
      margin: EdgeInsets.zero,
      child: ListTile(
        contentPadding: const EdgeInsetsDirectional.fromSTEB(14, 8, 8, 8),
        leading: CircleAvatar(
          backgroundColor: colors.primaryContainer,
          child: Icon(
            Icons.description_outlined,
            color: colors.onPrimaryContainer,
          ),
        ),
        title: Text(plan.name),
        subtitle: plan.code != null && plan.code!.isNotEmpty
            ? Text('Code: ${plan.code}')
            : null,
        trailing: isRemoving
            ? const Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox.square(
                  dimension: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    semanticsLabel: 'Removing plan',
                  ),
                ),
              )
            : IconButton(
                tooltip: 'Remove ${plan.name}',
                onPressed: onRemove,
                icon: const Icon(Icons.delete_outline),
              ),
      ),
    );
  }
}

class _AddPlanDialog extends StatefulWidget {
  const _AddPlanDialog({
    required this.repository,
    required this.insurers,
  });

  final InsurancePlanRepository repository;
  final List<Insurer> insurers;

  @override
  State<_AddPlanDialog> createState() => _AddPlanDialogState();
}

class _AddPlanDialogState extends State<_AddPlanDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _code = TextEditingController();
  String? _selectedInsurerId;
  bool _isSaving = false;
  String? _saveError;

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    super.dispose();
  }

  static String? _optionalValue(String? value) {
    final trimmed = value?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }

  Future<void> _save() async {
    if (_isSaving || !_formKey.currentState!.validate()) return;

    FocusScope.of(context).unfocus();
    setState(() {
      _isSaving = true;
      _saveError = null;
    });
    try {
      await widget.repository.add(
        name: _name.text.trim(),
        insurerId: _selectedInsurerId!,
        code: _optionalValue(_code.text),
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _saveError = error is PostgrestException && error.code == '23505'
              ? 'A plan with this name already exists for this insurer.'
              : 'Could not add the plan. Try again.';
        });
      }
      return;
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final saveError = _saveError;
    return PopScope(
      canPop: !_isSaving,
      child: AlertDialog(
        constraints: const BoxConstraints(minWidth: double.infinity),
        insetPadding: const EdgeInsets.symmetric(vertical: 24),
        scrollable: true,
        title: const Text('Add Plan'),
        content: Form(
          key: _formKey,
          onChanged: () {
            if (_saveError != null) setState(() => _saveError = null);
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              DropdownButtonFormField<String>(
                initialValue: _selectedInsurerId,
                isExpanded: true,
                decoration: _decoration('Insurer', Icons.business_outlined),
                items: [
                  const DropdownMenuItem(child: Text('Select insurer')),
                  for (final insurer in widget.insurers)
                    DropdownMenuItem(
                      value: insurer.id,
                      child: Text(insurer.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: _isSaving
                    ? null
                    : (value) => setState(() => _selectedInsurerId = value),
                validator: (value) =>
                    value == null ? 'Select an insurer.' : null,
                autovalidateMode: AutovalidateMode.onUserInteractionIfError,
              ),
              TextFormField(
                controller: _name,
                readOnly: _isSaving,
                decoration: _decoration('Plan Name', Icons.description_outlined),
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                validator: (value) => _optionalValue(value) == null
                    ? 'Enter the plan name.'
                    : null,
              ),
              TextFormField(
                controller: _code,
                readOnly: _isSaving,
                decoration: _decoration(
                  'Plan Code',
                  Icons.code_outlined,
                ),
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _save(),
                autovalidateMode: AutovalidateMode.onUserInteractionIfError,
              ),
              if (saveError != null)
                Semantics(
                  liveRegion: true,
                  child: Text(saveError, style: TextStyle(color: colors.error)),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _isSaving ? null : _save,
            child: Text(_isSaving ? 'Adding…' : 'Add plan'),
          ),
        ],
      ),
    );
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