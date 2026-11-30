import 'package:material_ui/material_ui.dart';

import 'account_form.dart';
import 'auth_repository.dart';

class SignUpScreen extends StatelessWidget {
  const SignUpScreen({
    super.key,
    required this.authRepository,
    required this.themeColor,
  });

  final AuthRepository authRepository;
  final Color themeColor;

  @override
  Widget build(BuildContext context) {
    return AccountForm(
      authRepository: authRepository,
      themeColor: themeColor,
      greeting: 'Create your account',
      submitLabel: 'Sign Up',
      footerPrompt: 'Already have an account?',
      footerLabel: 'Log in',
      onFooterPressed: () => Navigator.of(context).pop(),
      isSignUp: true,
    );
  }
}
