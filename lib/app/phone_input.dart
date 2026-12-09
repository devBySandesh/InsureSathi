import 'package:material_ui/material_ui.dart';
import 'package:phone_form_field/phone_form_field.dart';

final _phonePattern = RegExp(r'^\+?[0-9 .()-]+$');

PhoneNumber? parseContactPhone(String? value, {IsoCode? selectedCountry}) {
  final input = value?.trim() ?? '';
  if (!_phonePattern.hasMatch(input)) return null;

  try {
    final parsed = PhoneNumber.parse(
      input,
      callerCountry: selectedCountry ?? IsoCode.IN,
    );
    if (selectedCountry == null) return parsed;
    final selected = PhoneNumber(isoCode: selectedCountry, nsn: parsed.nsn);
    return parsed.countryCode == selected.countryCode ? selected : null;
  } on Exception {
    return null;
  }
}

String? validateOptionalPhone(String? value, IsoCode country) {
  if (value?.trim().isNotEmpty != true) return null;
  final number = parseContactPhone(value, selectedCountry: country);
  if (number != null && !number.isValidLength()) {
    return 'Check the number of digits for the selected country.';
  }
  return number?.isValid() == true
      ? null
      : 'Enter a valid phone number for the selected country.';
}

class PhoneCountryButton extends StatelessWidget {
  const PhoneCountryButton({
    super.key,
    required this.country,
    required this.onChanged,
    this.textStyle,
    this.dividerColor,
  });

  final IsoCode country;
  final ValueChanged<IsoCode>? onChanged;
  final TextStyle? textStyle;
  final Color? dividerColor;

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    return CountryButton(
      isoCode: country,
      enabled: change != null,
      onTap: change == null
          ? null
          : () async {
              final selected = await const CountrySelectorNavigator.page(
                sortCountries: true,
              ).show(context);
              if (context.mounted && selected != null && selected != country) {
                change(selected);
              }
            },
      flagSize: 18,
      padding: const EdgeInsets.only(left: 14, right: 8),
      textStyle: textStyle,
      suffix: SizedBox(
        height: 30,
        child: VerticalDivider(width: 1, color: dividerColor),
      ),
    );
  }
}
