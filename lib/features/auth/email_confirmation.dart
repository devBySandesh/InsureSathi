final emailConfirmationRedirect = Uri.parse(
  'dev.insuresathi.app://auth-callback',
);
final _confirmationParameter = RegExp(
  r'(?:^|&)(?:code|error|error_code|error_description)=',
);

bool isEmailConfirmationCallback(Uri uri) {
  if (uri.scheme != emailConfirmationRedirect.scheme ||
      uri.authority != emailConfirmationRedirect.authority ||
      (uri.path.isNotEmpty && uri.path != '/')) {
    return false;
  }

  return _confirmationParameter.hasMatch(uri.query) ||
      _confirmationParameter.hasMatch(uri.fragment);
}
