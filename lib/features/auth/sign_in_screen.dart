import 'package:material_ui/material_ui.dart';

import 'account_form.dart';
import 'auth_repository.dart';
import 'sign_up_screen.dart';

class SignInScreen extends StatelessWidget {
  const SignInScreen({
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
      greeting: 'Welcome back!',
      submitLabel: 'Sign In',
      footerPrompt: "Don't have an account?",
      footerLabel: 'Create an account',
      onFooterPressed: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SignUpScreen(
            authRepository: authRepository,
            themeColor: themeColor,
          ),
        ),
      ),
    );
  }
}
