import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_form_field/phone_form_field.dart';

import '../../app/app_branding.dart';
import 'account_controller.dart';
import 'auth_repository.dart';

class AccountForm extends StatefulWidget {
  const AccountForm({
    super.key,
    required this.authRepository,
    required this.themeColor,
    required this.greeting,
    required this.submitLabel,
    required this.footerPrompt,
    required this.footerLabel,
    required this.onFooterPressed,
    this.isSignUp = false,
  });

  final AuthRepository authRepository;
  final Color themeColor;
  final String greeting;
  final String submitLabel;
  final String footerPrompt;
  final String footerLabel;
  final VoidCallback onFooterPressed;
  final bool isSignUp;

  @override
  State<AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends State<AccountForm> {
  static const _ink = Color(0xFF16181B);
  static const _muted = Color(0xFF696C71);
  static const _border = Color(0xFFE8E9EB);
  static const _bodyStyle = TextStyle(
    fontSize: 14,
    letterSpacing: 0,
    color: _muted,
  );
  late final _edgeFade = appEdgeFade(widget.themeColor);
  static final _emailPattern = RegExp(
    r"^[\p{L}\p{M}\p{N}!#$%&'*+/=?^_\x60{|}~-]+"
    r"(?:\.[\p{L}\p{M}\p{N}!#$%&'*+/=?^_\x60{|}~-]+)*"
    r'@(?:[\p{L}\p{N}](?:[\p{L}\p{M}\p{N}-]{0,61}[\p{L}\p{M}\p{N}])?\.)+'
    r'\p{L}(?:[\p{L}\p{M}\p{N}-]{0,61}[\p{L}\p{M}\p{N}])?$',
    unicode: true,
  );
  static final _phonePattern = RegExp(r'^\+?[0-9 .()-]+$');

  late final _accountController = AccountController(widget.authRepository);
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _phoneFieldKey = GlobalKey<FormFieldState<String>>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  IsoCode _phoneCountry = IsoCode.IN;
  bool _obscurePassword = true;
  bool _isSubmitting = false;
  bool _isLaunchingGoogle = false;
  String? _authError;
  bool _needsEmailConfirmation = false;

  bool get _isBusy => _isSubmitting || _isLaunchingGoogle;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit(BuildContext context) async {
    if (_isBusy || !Form.of(context).validate()) {
      return;
    }
    FocusScope.of(context).unfocus();

    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final fullName = _nameController.text.trim();
    final phone =
        _parsePhone(_phoneController.text.trim())?.international ?? '';

    setState(() {
      _isSubmitting = true;
      _authError = null;
      _needsEmailConfirmation = false;
    });

    AccountSubmissionResult? result;
    try {
      result = await _accountController.submit(
        isSignUp: widget.isSignUp,
        email: email,
        password: password,
        fullName: fullName,
        phone: phone,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _authError = result?.errorMessage;
          _needsEmailConfirmation = result?.needsEmailConfirmation ?? false;
        });
      }
    }
  }

  Future<void> _continueWithGoogle() async {
    if (_isBusy) return;
    FocusScope.of(context).unfocus();

    setState(() {
      _isLaunchingGoogle = true;
      _authError = null;
      _needsEmailConfirmation = false;
    });

    final errorMessage = await _accountController.signInWithGoogle();
    if (!mounted) return;
    setState(() {
      _isLaunchingGoogle = false;
      _authError = errorMessage;
    });
  }

  @override
  Widget build(BuildContext context) {
    final form = SafeArea(
      child: LayoutBuilder(
        builder: (context, viewport) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: viewport.maxHeight),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 340),
                  child: DefaultTextStyle.merge(
                    style: _bodyStyle,
                    child: Form(child: Builder(builder: _buildContent)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: ColoredBox(
        color: Colors.white,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 108,
              child: DecoratedBox(decoration: _edgeFade),
            ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              height: 56,
              child: RotatedBox(
                quarterTurns: 2,
                child: DecoratedBox(decoration: _edgeFade),
              ),
            ),
            Scaffold(backgroundColor: Colors.transparent, body: form),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    final feedback =
        _authError ??
        (_needsEmailConfirmation
            ? 'Open the confirmation link from your email on this device to finish signing up.'
            : null);
    final buttonTextStyle = Theme.of(context).textTheme.labelLarge!
        .copyWith(fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0);
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(15),
    );
    const buttonSize = Size.fromHeight(52);
    final secondaryButtonStyle = TextButton.styleFrom(
      foregroundColor: _ink,
      disabledForegroundColor: _ink,
      textStyle: buttonTextStyle,
      padding: const EdgeInsets.symmetric(vertical: 8),
      minimumSize: Size.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    final googleButtonStyle = OutlinedButton.styleFrom(
      backgroundColor: Colors.white,
      foregroundColor: _ink,
      disabledBackgroundColor: Colors.white,
      disabledForegroundColor: _ink,
      disabledIconColor: _ink,
      textStyle: buttonTextStyle,
      side: const BorderSide(color: _border),
      shape: buttonShape,
      minimumSize: buttonSize,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: SvgPicture.asset(
              'assets/icons/app_icon.svg',
              width: 70,
              height: 70,
              excludeFromSemantics: true,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          widget.greeting,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: _ink,
            fontSize: 22,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          widget.isSignUp
              ? 'Enter your details to get started.'
              : 'Enter email & password to continue.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 28),
        if (widget.isSignUp) ...[
          _accountField(
            hint: 'Full name',
            prefixIcon: _fieldIcon(Icons.person_outline_rounded),
            keyboardType: TextInputType.name,
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            validator: _validateName,
          ),
          const SizedBox(height: 10),
          _accountField(
            fieldKey: _phoneFieldKey,
            hint: 'Phone number (optional)',
            prefixIcon: CountryButton(
              isoCode: _phoneCountry,
              onTap: _isBusy ? null : () => _selectPhoneCountry(context),
              enabled: !_isBusy,
              flagSize: 18,
              padding: const EdgeInsets.only(left: 14, right: 8),
              textStyle: _bodyStyle.copyWith(color: _ink),
              suffix: const SizedBox(
                height: 30,
                child: VerticalDivider(width: 1, color: _border),
              ),
            ),
            keyboardType: TextInputType.phone,
            controller: _phoneController,
            validator: _validatePhone,
          ),
          const SizedBox(height: 10),
        ],
        _accountField(
          hint: 'Enter your email address',
          prefixIcon: _fieldIcon(Icons.mail_outline_rounded),
          keyboardType: TextInputType.emailAddress,
          controller: _emailController,
          validator: _validateEmail,
        ),
        const SizedBox(height: 10),
        _accountField(
          hint: 'Enter your password',
          prefixIcon: _fieldIcon(Icons.lock_outline_rounded),
          keyboardType: TextInputType.visiblePassword,
          controller: _passwordController,
          validator: widget.isSignUp ? _validatePassword : _requirePassword,
          isPassword: true,
        ),
        if (!widget.isSignUp) ...[
          const SizedBox(height: 12),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              onPressed: null,
              style: secondaryButtonStyle,
              child: const Text('Forgot password'),
            ),
          ),
        ],
        const SizedBox(height: 34),
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: buttonShape.borderRadius,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF2B3036), Color(0xFF101012)],
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x38000000),
                blurRadius: 22,
                offset: Offset(0, 12),
              ),
            ],
          ),
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: Colors.white,
              disabledForegroundColor: Colors.white70,
              minimumSize: buttonSize,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              shape: buttonShape,
              textStyle: buttonTextStyle,
            ),
            onPressed: _isBusy ? null : () => _submit(context),
            child: Text(
              _isSubmitting
                  ? (widget.isSignUp ? 'Signing up…' : 'Signing in…')
                  : widget.submitLabel,
            ),
          ),
        ),
        if (feedback != null) ...[
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Text(
              feedback,
              style: _bodyStyle.copyWith(
                color: _authError == null
                    ? _muted
                    : Theme.of(context).colorScheme.error,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
        const SizedBox(height: 32),
        const Stack(
          alignment: Alignment.center,
          children: [
            Divider(height: 1, color: _border),
            ColoredBox(
              color: Colors.white,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 22),
                child: Text('or', textAlign: TextAlign.center),
              ),
            ),
          ],
        ),
        const SizedBox(height: 34),
        OutlinedButton.icon(
          onPressed: _isBusy ? null : _continueWithGoogle,
          style: googleButtonStyle,
          icon: SvgPicture.asset(
            'assets/icons/google_g.svg',
            width: 18,
            height: 18,
            excludeFromSemantics: true,
          ),
          label: Text(
            _isLaunchingGoogle ? 'Opening Google…' : 'Continue with Google',
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 34),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          children: [
            Text(widget.footerPrompt),
            TextButton(
              onPressed: _isBusy
                  ? null
                  : () {
                      FocusScope.of(context).unfocus();
                      widget.onFooterPressed();
                    },
              style: secondaryButtonStyle,
              child: Text(
                widget.footerLabel,
                style: const TextStyle(decoration: TextDecoration.underline),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _accountField({
    Key? fieldKey,
    required String hint,
    required Widget prefixIcon,
    required TextInputType keyboardType,
    TextEditingController? controller,
    FormFieldValidator<String>? validator,
    TextCapitalization textCapitalization = TextCapitalization.none,
    bool isPassword = false,
  }) {
    final border = OutlineInputBorder(
      borderSide: const BorderSide(color: _border),
      borderRadius: BorderRadius.circular(14),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: border.borderRadius,
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: TextFormField(
        key: fieldKey,
        controller: controller,
        readOnly: _isBusy,
        autovalidateMode: AutovalidateMode.onUserInteractionIfError,
        validator: validator,
        keyboardType: keyboardType,
        textCapitalization: textCapitalization,
        textInputAction: isPassword
            ? TextInputAction.done
            : TextInputAction.next,
        obscureText: isPassword && _obscurePassword,
        smartDashesType: isPassword ? SmartDashesType.disabled : null,
        smartQuotesType: isPassword ? SmartQuotesType.disabled : null,
        autocorrect: false,
        enableSuggestions: false,
        cursorColor: _ink,
        style: _bodyStyle.copyWith(color: _ink),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: _bodyStyle,
          filled: true,
          fillColor: Colors.white,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 18,
          ),
          border: border,
          enabledBorder: border,
          focusedBorder: border.copyWith(
            borderSide: const BorderSide(color: _muted),
          ),
          errorMaxLines: 3,
          prefixIconConstraints: const BoxConstraints(minHeight: 56),
          prefixIcon: prefixIcon,
          suffixIcon: isPassword
              ? SizedBox(
                  width: 60,
                  child: IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                    iconSize: 20,
                    color: _muted,
                    tooltip: _obscurePassword
                        ? 'Show password'
                        : 'Hide password',
                    onPressed: () {
                      setState(() {
                        _obscurePassword = !_obscurePassword;
                      });
                    },
                  ),
                )
              : null,
        ),
      ),
    );
  }

  static Widget _fieldIcon(IconData icon) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 18, end: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 14,
        children: [
          Icon(icon, size: 22, color: _ink),
          const SizedBox(
            height: 30,
            child: VerticalDivider(width: 1, color: _border),
          ),
        ],
      ),
    );
  }

  Future<void> _selectPhoneCountry(BuildContext context) async {
    final country = await const CountrySelectorNavigator.page(
      sortCountries: true,
    ).show(context);
    if (!mounted || country == null || country == _phoneCountry) {
      return;
    }

    setState(() => _phoneCountry = country);
    _phoneFieldKey.currentState?.validate();
  }

  PhoneNumber? _parsePhone(String input) {
    if (!_phonePattern.hasMatch(input)) return null;

    try {
      final parsed = PhoneNumber.parse(input, callerCountry: _phoneCountry);
      final selected = PhoneNumber(isoCode: _phoneCountry, nsn: parsed.nsn);
      return parsed.countryCode == selected.countryCode ? selected : null;
    } on Exception {
      return null;
    }
  }

  String? _validatePhone(String? value) {
    final input = value?.trim() ?? '';
    if (input.isEmpty) return null;

    final number = _parsePhone(input);
    if (number != null && !number.isValidLength()) {
      return 'Enter a valid phone number';
    }
    return number?.isValid() == true ? null : 'Enter a valid phone number';
  }

  static String? _validateName(String? value) {
    return value?.trim().isNotEmpty == true ? null : 'Enter your name.';
  }

  static String? _validateEmail(String? value) {
    return _emailPattern.hasMatch(value?.trim() ?? '')
        ? null
        : 'Enter a valid email address';
  }

  static String? _requirePassword(String? value) {
    return value?.isNotEmpty == true ? null : 'Enter your password';
  }

  static String? _validatePassword(String? value) {
    return (value?.characters.length ?? 0) >= 6
        ? null
        : 'Use at least 6 characters.';
  }
}
