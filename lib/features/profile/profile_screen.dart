import 'package:material_ui/material_ui.dart';
import 'package:phone_form_field/phone_form_field.dart'
    show IsoCode, PhoneNumber;

import '../../app/app_branding.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.fullName,
    required this.phone,
    required this.email,
    required this.onSave,
  });

  final String fullName;
  final String phone;
  final String email;
  final Future<void> Function({String? fullName, String? phone}) onSave;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static final _phonePattern = RegExp(r'^\+?[0-9 .()-]+$');
  static final _nameSeparator = RegExp(r'\s+');
  static const _cardRadius = BorderRadius.all(Radius.circular(24));

  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.fullName);
  late final _phone = TextEditingController(text: widget.phone);
  late String _savedName = widget.fullName;
  late String _savedPhone = widget.phone;
  bool _isSaving = false;
  bool _saveFailed = false;

  bool get _hasChanges =>
      _name.text.trim() != _savedName || _phone.text.trim() != _savedPhone;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  static String? _normalizePhone(String value) {
    if (value.isEmpty) return '';
    if (!_phonePattern.hasMatch(value)) return null;

    try {
      final number = PhoneNumber.parse(value, callerCountry: IsoCode.IN);
      return number.isValid() ? number.international : null;
    } on Exception {
      return null;
    }
  }

  String? _validatePhone(String? value) {
    final phone = value?.trim() ?? '';
    if (phone == _savedPhone || _normalizePhone(phone) != null) return null;
    return 'Enter a valid phone number.';
  }

  void _onEdit(String _) => setState(() => _saveFailed = false);

  Future<void> _save() async {
    if (_isSaving || !_hasChanges || !_formKey.currentState!.validate()) return;

    final name = _name.text.trim();
    final phone = _phone.text.trim();
    final changedPhone = phone == _savedPhone ? null : _normalizePhone(phone);
    FocusScope.of(context).unfocus();
    setState(() {
      _isSaving = true;
      _saveFailed = false;
    });

    try {
      await widget.onSave(
        fullName: name == _savedName ? null : name,
        phone: changedPhone,
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _saveFailed = true;
        });
      }
      return;
    }
    if (!mounted) return;

    setState(() {
      _isSaving = false;
      _savedName = name;
      _savedPhone = changedPhone ?? _savedPhone;
    });
    _name.text = _savedName;
    _phone.text = _savedPhone;
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Profile updated.')));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      backgroundColor: colors.surfaceContainerLow,
      appBar: AppBar(
        title: const Text('Profile'),
        backgroundColor: colors.surfaceContainerLow,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeader(theme),
                  const SizedBox(height: 20),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.surface,
                      border: Border.all(color: colors.outlineVariant),
                      borderRadius: _cardRadius,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: _buildForm(theme),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(ThemeData theme) {
    final initials = _savedName.isEmpty
        ? ''
        : _savedName
              .split(_nameSeparator)
              .take(2)
              .map((word) => word.characters.first)
              .join()
              .toUpperCase();

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: const BoxDecoration(
        borderRadius: _cardRadius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [appThemeColor, Color(0xFF22666C)],
        ),
      ),
      child: Row(
        spacing: 16,
        children: [
          ExcludeSemantics(
            child: CircleAvatar(
              radius: 28,
              backgroundColor: Colors.white24,
              foregroundColor: Colors.white,
              child: initials.isEmpty
                  ? const Icon(Icons.person_outline_rounded)
                  : Text(initials),
            ),
          ),
          Expanded(
            child: Text(
              _savedName.isEmpty ? 'Your account' : _savedName,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildForm(ThemeData theme) {
    final colors = theme.colorScheme;
    return Form(
      key: _formKey,
      child: Column(
        spacing: 16,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Personal details', style: theme.textTheme.titleMedium),
          TextFormField(
            controller: _name,
            readOnly: _isSaving,
            onChanged: _onEdit,
            validator: (value) =>
                value?.trim().isNotEmpty == true ? null : 'Enter your name.',
            autovalidateMode: AutovalidateMode.onUserInteractionIfError,
            keyboardType: TextInputType.name,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: _decoration('Full name', Icons.person_outline_rounded),
          ),
          TextFormField(
            controller: _phone,
            readOnly: _isSaving,
            onChanged: _onEdit,
            validator: _validatePhone,
            autovalidateMode: AutovalidateMode.onUserInteractionIfError,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.done,
            decoration:
                _decoration(
                  'Phone number (optional)',
                  Icons.phone_outlined,
                ).copyWith(
                  helperText: 'For international numbers, include + and the country code.',
                ),
          ),
          TextFormField(
            initialValue: widget.email,
            readOnly: true,
            maxLines: null,
            decoration: _decoration('Email address', Icons.mail_outline_rounded)
                .copyWith(
                  fillColor: colors.surfaceContainerLow,
                  filled: true,
                  hintText: 'No email on file',
                  suffixIcon: const Icon(
                    Icons.lock_outline_rounded,
                    semanticLabel: 'Read only',
                  ),
                ),
          ),
          FilledButton(
            onPressed: _isSaving || !_hasChanges ? null : _save,
            style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
            child: Text(_isSaving ? 'Saving…' : 'Save changes'),
          ),
          if (_saveFailed)
            Semantics(
              liveRegion: true,
              child: Text(
                'Could not save your profile. Try again.',
                style: TextStyle(color: colors.error),
              ),
            ),
        ],
      ),
    );
  }

  static InputDecoration _decoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon),
      helperMaxLines: 2,
      border: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
      ),
    );
  }
}
