import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'insurer_repository.dart';

const _contentWidthFactor = 0.9;

class InsurerInfoScreen extends StatefulWidget {
  const InsurerInfoScreen({super.key, required this.repository});

  final InsurerRepository repository;

  @override
  State<InsurerInfoScreen> createState() => _InsurerInfoScreenState();
}

class _InsurerInfoScreenState extends State<InsurerInfoScreen> {
  late Future<List<Insurer>> _insurers = widget.repository.list();
  String? _removingId;

  void _reload() {
    setState(() {
      _insurers = widget.repository.list();
    });
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _addInsurer() async {
    final added = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => FractionallySizedBox(
        widthFactor: _contentWidthFactor,
        child: _AddInsurerDialog(repository: widget.repository),
      ),
    );
    if (!mounted || added != true) return;

    _reload();
    _showMessage('Insurer added.');
  }

  Future<void> _removeInsurer(Insurer insurer) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Remove insurer?'),
        content: Text('Remove ${insurer.name} from the shared insurer list?'),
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

    setState(() => _removingId = insurer.id);
    final bool removed;
    try {
      removed = await widget.repository.remove(insurer.id);
    } catch (error) {
      if (!mounted) return;

      _showMessage(
        error is PostgrestException && error.code == '23503'
            ? 'This insurer is linked to an insurance plan or policy.'
            : 'Could not remove the insurer. Try again.',
      );
      return;
    } finally {
      if (mounted) setState(() => _removingId = null);
    }
    if (!mounted) return;

    _reload();
    _showMessage(
      removed ? 'Insurer removed.' : 'Could not remove this insurer.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colors.surfaceContainerLow,
      appBar: AppBar(
        title: const Text('Insurer Info'),
        backgroundColor: colors.surfaceContainerLow,
      ),
      body: SafeArea(
        child: Center(
          child: FractionallySizedBox(
            widthFactor: _contentWidthFactor,
            child: FutureBuilder<List<Insurer>>(
              future: _insurers,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(
                    child: CircularProgressIndicator(
                      semanticsLabel: 'Loading insurers',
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
                          const Text('Could not load insurers.'),
                          FilledButton.tonal(
                            onPressed: _reload,
                            child: const Text('Try again'),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final insurers = snapshot.requireData;
                if (insurers.isEmpty) {
                  return const Center(child: Text('No insurers yet.'));
                }

                return ListView.separated(
                  padding: const EdgeInsets.only(top: 12, bottom: 92),
                  itemCount: insurers.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final insurer = insurers[index];
                    return _InsurerTile(
                      key: ValueKey(insurer.id),
                      insurer: insurer,
                      isRemoving: _removingId == insurer.id,
                      onRemove: _removingId == null
                          ? () => _removeInsurer(insurer)
                          : null,
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _removingId == null ? _addInsurer : null,
        icon: const Icon(Icons.add),
        label: const Text('Add insurer'),
      ),
    );
  }
}

class _InsurerTile extends StatelessWidget {
  const _InsurerTile({
    super.key,
    required this.insurer,
    required this.isRemoving,
    required this.onRemove,
  });

  final Insurer insurer;
  final bool isRemoving;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final websiteUrl = insurer.websiteUrl?.trim() ?? '';
    final logoUrl = insurer.logoUrl?.trim() ?? '';
    final fallback = Icon(
      Icons.business_outlined,
      color: colors.onPrimaryContainer,
    );

    return Card.outlined(
      margin: EdgeInsets.zero,
      child: ListTile(
        contentPadding: const EdgeInsetsDirectional.fromSTEB(14, 8, 8, 8),
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: ColoredBox(
            color: colors.primaryContainer,
            child: SizedBox.square(
              dimension: 44,
              child: _isWebUrl(logoUrl)
                  ? Image.network(
                      logoUrl,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => fallback,
                    )
                  : fallback,
            ),
          ),
        ),
        title: Text(insurer.name),
        subtitle: websiteUrl.isEmpty ? null : Text(websiteUrl),
        trailing: isRemoving
            ? const Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox.square(
                  dimension: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    semanticsLabel: 'Removing insurer',
                  ),
                ),
              )
            : IconButton(
                tooltip: 'Remove ${insurer.name}',
                onPressed: onRemove,
                icon: const Icon(Icons.delete_outline),
              ),
      ),
    );
  }
}

class _AddInsurerDialog extends StatefulWidget {
  const _AddInsurerDialog({required this.repository});

  final InsurerRepository repository;

  @override
  State<_AddInsurerDialog> createState() => _AddInsurerDialogState();
}

class _AddInsurerDialogState extends State<_AddInsurerDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _website = TextEditingController();
  final _logo = TextEditingController();
  bool _isSaving = false;
  String? _saveError;

  @override
  void dispose() {
    _name.dispose();
    _website.dispose();
    _logo.dispose();
    super.dispose();
  }

  static String? _optionalValue(String? value) {
    final trimmed = value?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }

  static String? _validateUrl(String? value) {
    final url = _optionalValue(value);
    if (url == null || _isWebUrl(url)) return null;
    return 'Enter a URL starting with https:// or http://.';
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
        websiteUrl: _optionalValue(_website.text),
        logoUrl: _optionalValue(_logo.text),
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _saveError = error is PostgrestException && error.code == '23505'
              ? 'An insurer with this name already exists.'
              : 'Could not add the insurer. Try again.';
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
        title: const Text('Add insurer'),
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
              TextFormField(
                controller: _name,
                readOnly: _isSaving,
                decoration: _decoration(
                  'Insurer name',
                  Icons.business_outlined,
                ),
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                validator: (value) => _optionalValue(value) == null
                    ? 'Enter the insurer name.'
                    : null,
              ),
              TextFormField(
                controller: _website,
                readOnly: _isSaving,
                decoration: _decoration(
                  'Website URL (optional)',
                  Icons.language,
                ),
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.next,
                autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                validator: _validateUrl,
              ),
              TextFormField(
                controller: _logo,
                readOnly: _isSaving,
                decoration: _decoration(
                  'Logo URL (optional)',
                  Icons.image_outlined,
                ),
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _save(),
                autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                validator: _validateUrl,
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
            child: Text(_isSaving ? 'Adding…' : 'Add insurer'),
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

bool _isWebUrl(String value) {
  final uri = Uri.tryParse(value);
  return uri != null &&
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.host.isNotEmpty;
}
