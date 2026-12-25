import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/auth/auth_repository.dart';
import '../features/auth/auth_state_controller.dart';
import '../features/auth/onboarding_screen.dart';
import '../features/auth/sign_in_screen.dart';
import '../features/insurers/insurance_plan_repository.dart';
import '../features/insurers/insurer_info_screen.dart';
import '../features/insurers/insurer_repository.dart';
import '../features/insurers/plan_info_screen.dart';
import '../features/portfolio/policy_repository.dart';
import '../features/portfolio/portfolio_screen.dart';
import '../features/profile/profile_screen.dart';
import 'app_branding.dart';

class InsureSathiApp extends StatefulWidget {
  const InsureSathiApp({
    super.key,
    required this.initializeAuth,
    this.createInsurerRepository = _createInsurerRepository,
    this.createInsurancePlanRepository = _createInsurancePlanRepository,
    this.createPolicyRepository = _createPolicyRepository,
  });

  final Future<AuthRepository> Function() initializeAuth;
  final InsurerRepository Function() createInsurerRepository;
  final InsurancePlanRepository Function() createInsurancePlanRepository;
  final PolicyRepository Function() createPolicyRepository;

  static InsurerRepository _createInsurerRepository() =>
      InsurerRepository(Supabase.instance.client);

  static InsurancePlanRepository _createInsurancePlanRepository() =>
      InsurancePlanRepository(Supabase.instance.client);

  static PolicyRepository _createPolicyRepository() =>
      PolicyRepository(Supabase.instance.client);

  @override
  State<InsureSathiApp> createState() => _InsureSathiAppState();
}

class _InsureSathiAppState extends State<InsureSathiApp> {
  var _navigatorKey = GlobalKey<NavigatorState>();
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  late final AuthStateController _authController;
  String? _userId;
  String? _avatarPath;
  Future<Uint8List?>? _profilePhoto;
  bool _wasLoadingSession = true;
  bool _showOnboarding = true;

  @override
  void initState() {
    super.initState();
    _authController = AuthStateController(_showSignInError);
    _authController.addListener(_onAuthStateChange);
    _afterFrame(() => unawaited(_initializeAuth()));
  }

  Future<void> _initializeAuth() async {
    await _authController.loadSignInHint();
    if (!mounted) return;

    if (_authController.showsPortfolio) {
      // Let the dashboard paint before starting Supabase setup.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    await _authController.initialize(widget.initializeAuth);
  }

  @override
  void dispose() {
    _authController.dispose();
    super.dispose();
  }

  void _onAuthStateChange() {
    final user = _authController.session?.user;
    final avatarPath = user == null
        ? null
        : AuthRepository.profileAvatarPath(user);
    final accountChanged = _userId != user?.id;
    final completingStartup = _wasLoadingSession;
    setState(() {
      _wasLoadingSession = _authController.isLoading;
      _userId = user?.id;
      if (accountChanged || avatarPath != _avatarPath) {
        _avatarPath = avatarPath;
        _profilePhoto = avatarPath == null
            ? null
            : _authController.repository?.loadProfilePhoto(user!.id);
      }
      if (accountChanged && !completingStartup) {
        // Start with a fresh route stack whenever the active account changes.
        _navigatorKey = GlobalKey<NavigatorState>();
        if (user == null) _showOnboarding = true;
      }
    });
    if (!accountChanged || completingStartup) return;

    _messengerKey.currentState?.clearSnackBars();
    if (user != null) {
      _afterFrame(() {
        if (_authController.session?.user.id == user.id) _showGreeting(user);
      });
    }
  }

  void _afterFrame(VoidCallback callback) {
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      if (mounted) callback();
    });
    binding.ensureVisualUpdate();
  }

  void _showSignInError(Object error) {
    _afterFrame(() {
      if (_authController.session != null) return;
      _messengerKey.currentState?.showSnackBar(
        SnackBar(
          content: Text(
            error is AuthRetryableFetchException
                ? 'Could not reach the account service. Check your connection and try again.'
                : 'Could not complete sign-in. Try again. If you used an email '
                      'confirmation link, open the latest one on the device you signed up on.',
          ),
        ),
      );
    });
  }

  static String? _profileName(User user) {
    final metadata = user.userMetadata;
    for (final name in [metadata?['full_name'], metadata?['name']]) {
      if (name is String && name.trim().isNotEmpty) {
        return name.trim();
      }
    }
    return null;
  }

  static String _profilePhone(User user) {
    final phone = user.userMetadata?['phone'];
    return phone is String ? phone.trim() : '';
  }

  void _showGreeting(User user) {
    final displayName =
        _profileName(user) ?? user.email?.split('@').first ?? '';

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

  void _openProfile() {
    final user = _authController.session?.user;
    final repository = _authController.repository;
    if (user == null || repository == null) return;

    final photo = _profilePhoto;
    _navigatorKey.currentState?.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ProfileScreen(
          fullName: _profileName(user) ?? '',
          phone: _profilePhone(user),
          email: user.email ?? '',
          photo: photo,
          onSave: ({fullName, phone, photo}) => repository.updateProfile(
            userId: user.id,
            fullName: fullName,
            phone: phone,
            photo: photo,
          ),
        ),
      ),
    );
  }

  void _openInsurerInfo() {
    if (_authController.session == null) return;

    final repository = widget.createInsurerRepository();
    _navigatorKey.currentState?.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => InsurerInfoScreen(repository: repository),
      ),
    );
  }

  void _openPlanInfo() {
    if (_authController.session == null) return;

    final planRepository = widget.createInsurancePlanRepository();
    final insurerRepository = widget.createInsurerRepository();
    _navigatorKey.currentState?.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => PlanInfoScreen(
          planRepository: planRepository,
          insurerRepository: insurerRepository,
        ),
      ),
    );
  }

  Widget _buildHome() {
    if (_authController.startupFailed) {
      return const Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Could not load your session. Restart the app to try again.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }
    final user = _authController.session?.user;
    if (user != null) {
      return PortfolioScreen(
        profileName: _profileName(user) ?? '',
        profilePhone: _profilePhone(user),
        profilePhoto: _profilePhoto,
        onOpenProfile: _openProfile,
        onOpenInsurerInfo: _openInsurerInfo,
        onOpenPlanInfo: _openPlanInfo,
        onSignOut: _authController.signOut,
        createPolicyRepository: widget.createPolicyRepository,
      );
    }
    if (_authController.showsPortfolio) {
      return const PortfolioScreen.restoringSession();
    }
    final repository = _authController.repository;
    if (_authController.isLoading || repository == null) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(semanticsLabel: 'Restoring session'),
        ),
      );
    }
    if (_showOnboarding) {
      return OnboardingScreen(
        onComplete: () => setState(() => _showOnboarding = false),
      );
    }
    return SignInScreen(authRepository: repository, themeColor: appThemeColor);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: appName,
      debugShowCheckedModeBanner: false,
      theme: appTheme,
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _messengerKey,
      home: _buildHome(),
    );
  }
}
