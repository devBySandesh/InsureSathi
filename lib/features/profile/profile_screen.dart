import 'dart:typed_data';

import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_form_field/phone_form_field.dart' show IsoCode;

import '../../app/page_header.dart';
import '../../app/phone_input.dart';
import 'profile_avatar.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.fullName,
    required this.phone,
    required this.email,
    required this.onSave,
    this.photo,
    this.pickAndCropPhoto,
  });

  final String fullName;
  final String phone;
  final String email;
  final Future<Uint8List?>? photo;
  final Future<Uint8List?> Function()? pickAndCropPhoto;
  final Future<void> Function({
    String? fullName,
    String? phone,
    Uint8List? photo,
  })
  onSave;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const _cardRadius = BorderRadius.all(Radius.circular(24));

  final _formKey = GlobalKey<FormState>();
  final _phoneFieldKey = GlobalKey<FormFieldState<String>>();
  late final _name = TextEditingController(text: widget.fullName);
  late final TextEditingController _phone;
  late String _savedName = widget.fullName;
  late ({String input, IsoCode country}) _savedPhone;
  late IsoCode _phoneCountry;
  late Future<Uint8List?>? _photo = widget.photo;
  Uint8List? _pendingPhoto;
  bool _isPickingPhoto = false;
  bool _isSaving = false;
  bool _saveFailed = false;

  bool get _phoneChanged {
    final input = _phone.text.trim();
    return input != _savedPhone.input ||
        (input.isNotEmpty && _phoneCountry != _savedPhone.country);
  }

  bool get _hasChanges =>
      _name.text.trim() != _savedName || _phoneChanged || _pendingPhoto != null;

  @override
  void initState() {
    super.initState();
    final parsed = parseContactPhone(widget.phone);
    final initial = parsed?.isValid() == true ? parsed : null;
    _phoneCountry = initial?.isoCode ?? IsoCode.IN;
    _savedPhone = (
      input: initial?.nsn ?? widget.phone.trim(),
      country: _phoneCountry,
    );
    _phone = TextEditingController(text: _savedPhone.input);
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _setPhoneCountry(IsoCode country) {
    setState(() {
      _phoneCountry = country;
      _saveFailed = false;
    });
    _phoneFieldKey.currentState?.validate();
  }

  void _onEdit(String _) => setState(() => _saveFailed = false);

  Future<Uint8List?> _pickAndCropPhoto() async {
    final source = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      requestFullMetadata: false,
    );
    if (!mounted || source == null) return null;

    final colors = Theme.of(context).colorScheme;
    final crop = await ImageCropper().cropImage(
      sourcePath: source.path,
      aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
      maxWidth: 512,
      maxHeight: 512,
      compressFormat: ImageCompressFormat.jpg,
      compressQuality: 85,
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: 'Crop profile photo',
          toolbarColor: colors.primary,
          toolbarWidgetColor: colors.onPrimary,
          statusBarLight: false,
          cropStyle: CropStyle.circle,
          lockAspectRatio: true,
        ),
      ],
    );
    return crop == null ? null : await crop.readAsBytes();
  }

  Future<void> _choosePhoto() async {
    if (_isSaving || _isPickingPhoto) return;
    FocusScope.of(context).unfocus();
    setState(() => _isPickingPhoto = true);
    try {
      final photo = await (widget.pickAndCropPhoto ?? _pickAndCropPhoto)();
      if (!mounted || photo == null) return;
      setState(() {
        _pendingPhoto = photo;
        _photo = Future.value(photo);
        _saveFailed = false;
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..removeCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Could not crop the photo. Try another image.'),
            ),
          );
      }
    } finally {
      if (mounted) setState(() => _isPickingPhoto = false);
    }
  }

  Future<void> _save() async {
    if (_isSaving ||
        _isPickingPhoto ||
        !_hasChanges ||
        !_formKey.currentState!.validate()) {
      return;
    }

    final name = _name.text.trim();
    final phoneChanged = _phoneChanged;
    final phone = phoneChanged
        ? parseContactPhone(_phone.text, selectedCountry: _phoneCountry)
        : null;
    FocusScope.of(context).unfocus();
    setState(() {
      _isSaving = true;
      _saveFailed = false;
    });

    try {
      await widget.onSave(
        fullName: name == _savedName ? null : name,
        phone: phoneChanged ? phone?.international ?? '' : null,
        photo: _pendingPhoto,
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
      if (phoneChanged) {
        _savedPhone = (input: phone?.nsn ?? '', country: _phoneCountry);
      }
      _pendingPhoto = null;
    });
    _name.text = _savedName;
    _phone.text = _savedPhone.input;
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
      appBar: const PageHeader(title: 'Profile'),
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
    final colors = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: _cardRadius,
        color: colors.primary,
      ),
      child: Row(
        spacing: 16,
        children: [
          ProfileAvatar(fullName: _savedName, photo: _photo),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _savedName.isEmpty ? 'Your account' : _savedName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: colors.onPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                TextButton.icon(
                  onPressed: _isSaving || _isPickingPhoto ? null : _choosePhoto,
                  style: TextButton.styleFrom(
                    foregroundColor: colors.onPrimary,
                    disabledForegroundColor: colors.onPrimary.withValues(
                      alpha: .7,
                    ),
                    padding: EdgeInsets.zero,
                  ),
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: Text(_photo == null ? 'Add photo' : 'Change photo'),
                ),
              ],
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
            decoration: _decoration(
              'Full name',
              const Icon(Icons.person_outline_rounded),
            ),
          ),
          TextFormField(
            key: _phoneFieldKey,
            controller: _phone,
            readOnly: _isSaving,
            onChanged: _onEdit,
            validator: (value) => _phoneChanged
                ? validateOptionalPhone(value, _phoneCountry)
                : null,
            autovalidateMode: AutovalidateMode.onUserInteractionIfError,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.done,
            decoration: _decoration(
              'Phone number (optional)',
              PhoneCountryButton(
                country: _phoneCountry,
                onChanged: _isSaving ? null : _setPhoneCountry,
              ),
            ),
          ),
          TextFormField(
            initialValue: widget.email,
            readOnly: true,
            maxLines: null,
            decoration: _decoration(
              'Email address',
              const Icon(Icons.mail_outline_rounded),
            ).copyWith(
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
            onPressed: _isSaving || _isPickingPhoto || !_hasChanges
                ? null
                : _save,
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

  static InputDecoration _decoration(String label, Widget prefixIcon) {
    return InputDecoration(
      labelText: label,
      prefixIcon: prefixIcon,
      helperMaxLines: 2,
      border: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
      ),
    );
  }
}
