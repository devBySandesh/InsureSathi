import 'dart:async';

import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _appName = 'InsureSathi';
const _appThemeColor = Color(0xFF164E63);
final _emailConfirmationRedirect = Uri.parse(
  'dev.insuresathi.app://auth-callback',
);
final _confirmationParameter = RegExp(
  r'(?:^|&)(?:code|error|error_code|error_description)=',
);

bool _isEmailConfirmationCallback(Uri uri) {
  if (uri.scheme != _emailConfirmationRedirect.scheme ||
      uri.authority != _emailConfirmationRedirect.authority ||
      (uri.path.isNotEmpty && uri.path != '/')) {
    return false;
  }

  return _confirmationParameter.hasMatch(uri.query) ||
      _confirmationParameter.hasMatch(uri.fragment);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  const supabaseUrl = 'https://kmmxbidfbqfwgtacvfid.supabase.co';
  const supabasePublishableKey =
      'sb_publishable_kFADKvhP0IwJ9LpUatkajg_NPhYia_t';
  if (supabaseUrl.isEmpty || supabasePublishableKey.isEmpty) {
    throw StateError(
      'Set SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY with --dart-define.',
    );
  }

  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: supabasePublishableKey,
    authOptions: const FlutterAuthClientOptions(
      detectSessionInUriPredicate: _isEmailConfirmationCallback,
    ),
  );
  runApp(const InsureSathiApp());
}

class InsureSathiApp extends StatefulWidget {
  const InsureSathiApp({super.key});

  @override
  State<InsureSathiApp> createState() => _InsureSathiAppState();
}

class _InsureSathiAppState extends State<InsureSathiApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  late final StreamSubscription<AuthState> _authSubscription;
  bool _portfolioOpen = false;

  @override
  void initState() {
    super.initState();
    _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen(
      _onAuthStateChange,
      onError: (Object _, StackTrace _) => _showConfirmationError(),
    );
  }

  @override
  void dispose() {
    unawaited(_authSubscription.cancel());
    super.dispose();
  }

  void _onAuthStateChange(AuthState state) {
    final session = state.session;
    if (state.event != AuthChangeEvent.signedIn || session == null) {
      return;
    }

    _afterFrame(() {
      final navigator = _navigatorKey.currentState;
      final currentSession = Supabase.instance.client.auth.currentSession;
      if (_portfolioOpen ||
          navigator == null ||
          currentSession == null ||
          currentSession.isExpired ||
          currentSession.user.id != session.user.id) {
        return;
      }

      _portfolioOpen = true;
      unawaited(
        navigator
            .pushAndRemoveUntil<void>(
              MaterialPageRoute<void>(builder: (_) => const PortfolioScreen()),
              (route) => route.isFirst,
            )
            .whenComplete(() {
              _portfolioOpen = false;
            }),
      );
      _showGreeting(currentSession.user);
    });
  }

  void _afterFrame(VoidCallback callback) {
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      if (mounted) callback();
    });
    binding.ensureVisualUpdate();
  }

  void _showConfirmationError() {
    _afterFrame(() {
      if (_portfolioOpen) return;
      _messengerKey.currentState?.showSnackBar(
        const SnackBar(
          content: Text(
            'Could not finish confirmation. Open the latest link on the '
            'device you signed up on, or try signing in.',
          ),
        ),
      );
    });
  }

  void _showGreeting(User user) {
    final metadata = user.userMetadata;
    var displayName = user.email?.split('@').first ?? '';
    for (final name in [metadata?['full_name'], metadata?['name']]) {
      if (name is String && name.trim().isNotEmpty) {
        displayName = name.trim();
        break;
      }
    }

    _messengerKey.currentState
      ?..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            displayName.isEmpty ? 'Hi' : 'Hi $displayName',
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          behavior: SnackBarBehavior.floating,
          width: 220,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: _appName,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: _appThemeColor),
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _messengerKey,
      home: const SignInScreen(),
    );
  }
}

class SignInScreen extends StatelessWidget {
  const SignInScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return _AccountScreen(
      greeting: 'Welcome back!',
      submitLabel: 'Sign In',
      footerPrompt: "Don't have an account?",
      footerLabel: 'Create an account',
      onFooterPressed: () => Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const SignUpScreen())),
    );
  }
}

class SignUpScreen extends StatelessWidget {
  const SignUpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return _AccountScreen(
      greeting: 'Create your account',
      submitLabel: 'Sign Up',
      footerPrompt: 'Already have an account?',
      footerLabel: 'Log in',
      onFooterPressed: () => Navigator.of(context).pop(),
      isSignUp: true,
    );
  }
}

class _AccountScreen extends StatefulWidget {
  const _AccountScreen({
    required this.greeting,
    required this.submitLabel,
    required this.footerPrompt,
    required this.footerLabel,
    required this.onFooterPressed,
    this.isSignUp = false,
  });

  final String greeting;
  final String submitLabel;
  final String footerPrompt;
  final String footerLabel;
  final VoidCallback onFooterPressed;
  final bool isSignUp;

  @override
  State<_AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<_AccountScreen> {
  static const _ink = Color(0xFF16181B);
  static const _muted = Color(0xFF696C71);
  static const _border = Color(0xFFE8E9EB);
  static const _bodyStyle = TextStyle(
    fontSize: 14,
    letterSpacing: 0,
    color: _muted,
  );
  static const _fadeSteps = 32;
  static final _edgeFade = BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      // Ease into the fade and taper it to transparent at the inner edge.
      colors: List<Color>.generate(_fadeSteps + 1, (step) {
        final distance = step / _fadeSteps;
        final fade = 1 - distance * distance;
        return _appThemeColor.withValues(alpha: fade * fade * fade);
      }, growable: false),
    ),
  );
  static final _emailPattern = RegExp(
    r"^[\p{L}\p{M}\p{N}!#$%&'*+/=?^_\x60{|}~-]+"
    r"(?:\.[\p{L}\p{M}\p{N}!#$%&'*+/=?^_\x60{|}~-]+)*"
    r'@(?:[\p{L}\p{N}](?:[\p{L}\p{M}\p{N}-]{0,61}[\p{L}\p{M}\p{N}])?\.)+'
    r'\p{L}(?:[\p{L}\p{M}\p{N}-]{0,61}[\p{L}\p{M}\p{N}])?$',
    unicode: true,
  );

  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _isSubmitting = false;
  String? _authError;
  bool _needsEmailConfirmation = false;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit(BuildContext context) async {
    if (_isSubmitting || !Form.of(context).validate()) {
      return;
    }
    FocusScope.of(context).unfocus();

    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final fullName = _nameController.text.trim();
    final phone = _phoneController.text.trim();

    setState(() {
      _isSubmitting = true;
      _authError = null;
      _needsEmailConfirmation = false;
    });

    AuthResponse? response;
    String? errorMessage;
    try {
      final auth = Supabase.instance.client.auth;
      response = widget.isSignUp
          ? await auth.signUp(
              email: email,
              password: password,
              emailRedirectTo: _emailConfirmationRedirect.toString(),
              data: {
                'full_name': fullName,
                if (phone.isNotEmpty) 'phone': phone,
              },
            )
          : await auth.signInWithPassword(email: email, password: password);
      if (response.session == null &&
          (!widget.isSignUp || response.user == null)) {
        throw AuthSessionMissingException();
      }
    } on AuthRetryableFetchException catch (error) {
      errorMessage = error.statusCode == null
          ? 'Check your internet connection and try again.'
          : 'The account service is temporarily unavailable. Try again shortly.';
    } on AuthException catch (error) {
      errorMessage = switch (error.code) {
        'invalid_credentials' => 'Email or password is incorrect.',
        'email_not_confirmed' => 'Confirm your email before signing in.',
        'email_exists' || 'user_already_exists' =>
          'This email already has an account. Please log in.',
        'signup_disabled' => 'New account registration is currently closed.',
        'weak_password' => 'Choose a stronger password.',
        'over_email_send_rate_limit' =>
          'Too many email requests. Try again shortly.',
        _ =>
          widget.isSignUp
              ? 'Could not create your account. Try again.'
              : 'Could not sign in. Try again.',
      };
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _authError = errorMessage;
          _needsEmailConfirmation =
              errorMessage == null &&
              response?.user != null &&
              response?.session == null;
        });
      }
    }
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
            icon: Icons.person_outline_rounded,
            keyboardType: TextInputType.name,
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            validator: _validateName,
          ),
          const SizedBox(height: 10),
          _accountField(
            hint: 'Phone number (optional)',
            icon: Icons.phone_outlined,
            keyboardType: TextInputType.phone,
            controller: _phoneController,
          ),
          const SizedBox(height: 10),
        ],
        _accountField(
          hint: 'Enter your email address',
          icon: Icons.mail_outline_rounded,
          keyboardType: TextInputType.emailAddress,
          controller: _emailController,
          validator: _validateEmail,
        ),
        const SizedBox(height: 10),
        _accountField(
          hint: 'Enter your password',
          icon: Icons.lock_outline_rounded,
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
            onPressed: _isSubmitting ? null : () => _submit(context),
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
          onPressed: null,
          style: googleButtonStyle,
          icon: SvgPicture.asset(
            'assets/icons/google_g.svg',
            width: 18,
            height: 18,
            excludeFromSemantics: true,
          ),
          label: const Text(
            'Continue with Google',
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
              onPressed: _isSubmitting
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
    required String hint,
    required IconData icon,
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
        controller: controller,
        readOnly: _isSubmitting,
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
          prefixIcon: Padding(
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
          ),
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

  static String? _validateName(String? value) {
    return value?.trim().isNotEmpty == true ? null : 'Enter your name.';
  }

  static String? _validateEmail(String? value) {
    return _emailPattern.hasMatch(value?.trim() ?? '')
        ? null
        : 'Enter a valid email address.';
  }

  static String? _requirePassword(String? value) {
    return value?.isNotEmpty == true ? null : 'Enter your password.';
  }

  static String? _validatePassword(String? value) {
    return (value?.characters.length ?? 0) >= 6
        ? null
        : 'Use at least 6 characters.';
  }
}

class PortfolioScreen extends StatefulWidget {
  const PortfolioScreen({super.key});

  @override
  State<PortfolioScreen> createState() => _PortfolioScreenState();
}

class _PortfolioScreenState extends State<PortfolioScreen> {
  int _tab = 0;

  static const _titles = ['Upcoming Dues', 'Active', 'Drafts'];
  static const _emptyMessages = [
    'No premiums due in the next 15 days.',
    'No active policies yet.',
    'No saved drafts yet.',
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_titles[_tab])),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_emptyMessages[_tab], textAlign: TextAlign.center),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (index) => setState(() => _tab = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.calendar_today_outlined),
            label: 'Upcoming Dues',
          ),
          NavigationDestination(
            icon: Icon(Icons.policy_outlined),
            label: 'Active',
          ),
          NavigationDestination(icon: Icon(Icons.edit_note), label: 'Drafts'),
        ],
      ),
    );
  }
}
