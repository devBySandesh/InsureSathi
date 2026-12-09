import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'policy_repository.dart';

class PolicyholderPicker extends StatefulWidget {
  const PolicyholderPicker({
    super.key,
    required this.load,
    required this.create,
    required this.prefill,
  });

  final Future<List<Policyholder>> Function() load;
  final Future<Policyholder> Function(String id, Map<String, String> details)
  create;
  final Map<String, String> prefill;

  @override
  State<PolicyholderPicker> createState() => _PolicyholderPickerState();
}

class _PolicyholderPickerState extends State<PolicyholderPicker> {
  final _form = GlobalKey<FormState>();
  late Future<List<Policyholder>> _holders;
  late final _name = TextEditingController(
    text: widget.prefill['policyholder_name'],
  );
  late final _dob = TextEditingController(
    text: widget.prefill['policyholder_dob'],
  );
  late final _phone = TextEditingController(
    text: widget.prefill['policyholder_phone'],
  );
  late final _email = TextEditingController(
    text: widget.prefill['policyholder_email'],
  );
  late final _address = TextEditingController(
    text: widget.prefill['policyholder_address'],
  );
  final _search = TextEditingController();
  bool _adding = false;
  bool _saving = false;
  String? _creationId;
  String? _error;

  @override
  void initState() {
    super.initState();
    _holders = widget.load();
  }

  @override
  void dispose() {
    for (final controller in [_name, _dob, _phone, _email, _address, _search]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final holder = await widget.create(
        _creationId ??= PolicyRepository.newId(),
        {
          'policyholder_name': _name.text.trim(),
          'policyholder_dob': _dob.text.trim(),
          'policyholder_phone': _phone.text.trim(),
          'policyholder_email': _email.text.trim(),
          'policyholder_address': _address.text.trim(),
        },
      );
      if (mounted) Navigator.of(context).pop(holder);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = switch (error) {
          PostgrestException(code: '23503') =>
            'No agent profile is linked to this account.',
          PostgrestException(code: '23505') => 'This attempt already saved a policyholder. Go back to search to select them.',
          _ => 'Could not save the policyholder. Try again.',
        };
      });
    }
  }

  DateTime get _todayInIndia {
    final now = DateTime.now().toUtc().add(
      const Duration(hours: 5, minutes: 30),
    );
    return DateTime(now.year, now.month, now.day);
  }

  Future<void> _pickBirthDate() async {
    final today = _todayInIndia;
    final stored = DateTime.tryParse(_dob.text);
    final current = stored == null || stored.isAfter(today) ? today : stored;
    final minimum = DateTime(1900);
    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: current.isBefore(minimum) ? current : minimum,
      lastDate: today,
    );
    if (date != null && mounted) {
      setState(() => _dob.text = date.toIso8601String().split('T').first);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        title: Text(_adding ? 'New Policyholder' : 'Add Policyholder'),
        scrollable: _adding,
        content: SizedBox(
          width: 420,
          child: _adding ? _buildNewHolder() : _buildSearch(),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          if (_adding) ...[
            TextButton(
              onPressed: _saving
                  ? null
                  : () {
                      setState(() {
                        _adding = false;
                        if (_creationId != null) _holders = widget.load();
                        _creationId = null;
                        _error = null;
                      });
                    },
              child: const Text('Back to search'),
            ),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'Saving…' : 'Save & Select'),
            ),
          ] else
            FilledButton(
              onPressed: () => setState(() => _adding = true),
              child: const Text('Add New'),
            ),
        ],
      ),
    );
  }

  Widget _buildSearch() {
    return SizedBox(
      height: 320,
      child: Column(
        spacing: 8,
        children: [
          TextField(
            controller: _search,
            decoration: _decoration('Search by name', Icons.search),
            onChanged: (_) => setState(() {}),
          ),
          Expanded(
            child: FutureBuilder<List<Policyholder>>(
              future: _holders,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(
                    child: CircularProgressIndicator(
                      semanticsLabel: 'Loading policyholders',
                    ),
                  );
                }
                if (snapshot.hasError) {
                  final error = snapshot.error;
                  final missingAgent =
                      error is PostgrestException && error.code == '23503';
                  return Center(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            missingAgent
                                ? 'No agent profile is linked to this account.'
                                : 'Could not load policyholders.',
                          ),
                          TextButton(
                            onPressed: () =>
                                setState(() => _holders = widget.load()),
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final query = _search.text.trim().toLowerCase();
                final matches = snapshot.data!
                    .where(
                      (holder) => holder.name.toLowerCase().contains(query),
                    )
                    .toList();
                if (matches.isEmpty) {
                  return Center(
                    child: Text(
                      query.isEmpty
                          ? 'No policyholders yet.'
                          : 'No matching policyholders.',
                    ),
                  );
                }
                return ListView.builder(
                  itemCount: matches.length,
                  itemBuilder: (context, index) {
                    final holder = matches[index];
                    final contact = holder.contact;
                    return ListTile(
                      title: Text(holder.name),
                      subtitle: contact == null ? null : Text(contact),
                      onTap: () => Navigator.of(context).pop(holder),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNewHolder() {
    return Form(
      key: _form,
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          TextFormField(
            controller: _name,
            readOnly: _saving,
            decoration: _decoration('Name', Icons.person_outline),
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.words,
            validator: (value) => (value?.trim().isEmpty ?? true)
                ? 'Enter the policyholder’s name.'
                : null,
          ),
          TextFormField(
            controller: _dob,
            readOnly: true,
            onTap: _saving ? null : _pickBirthDate,
            decoration: _decoration('Date of Birth', Icons.cake_outlined)
                .copyWith(
                  suffixIcon: _dob.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear date of birth',
                          icon: const Icon(Icons.clear),
                          onPressed: _saving
                              ? null
                              : () => setState(_dob.clear),
                        ),
                ),
            validator: (value) {
              if (value == null || value.isEmpty) return null;
              final date = DateTime.tryParse(value);
              return date == null || date.isAfter(_todayInIndia)
                  ? 'Choose a valid date of birth.'
                  : null;
            },
          ),
          TextFormField(
            controller: _phone,
            readOnly: _saving,
            decoration: _decoration('Phone', Icons.phone_outlined),
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            validator: (value) {
              final phone = value?.trim() ?? '';
              if (phone.isEmpty) {
                return _email.text.trim().isEmpty
                    ? 'Enter a phone number or email address.'
                    : null;
              }
              final digits = phone.replaceAll(RegExp(r'\D'), '');
              if (!RegExp(r'^[+]?[0-9 .()-]+$').hasMatch(phone) ||
                  digits.length < 7 ||
                  digits.length > 15) {
                return 'Enter a valid phone number.';
              }
              return null;
            },
          ),
          TextFormField(
            controller: _email,
            readOnly: _saving,
            decoration: _decoration('Email', Icons.email_outlined),
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            validator: (value) {
              final email = value?.trim() ?? '';
              if (email.isNotEmpty &&
                  !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
                return 'Enter a valid email address.';
              }
              return null;
            },
          ),
          TextFormField(
            controller: _address,
            readOnly: _saving,
            decoration: _decoration('Address', Icons.location_on_outlined),
          ),
          if (_error case final message?)
            Semantics(
              liveRegion: true,
              child: Text(
                message,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    );
  }

  static InputDecoration _decoration(String label, IconData icon) =>
      InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        errorMaxLines: 2,
        border: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(14)),
        ),
      );
}
