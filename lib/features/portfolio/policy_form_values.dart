const premiumFrequencyLabels = {
  'monthly': 'Monthly',
  'quarterly': 'Quarterly',
  'half_yearly': 'Half-yearly',
  'annual': 'Annual',
  'single': 'Single Payment',
};

const nomineeRelationships = [
  'Spouse',
  'Son',
  'Daughter',
  'Father',
  'Mother',
  'Brother',
  'Sister',
  'Grandfather',
  'Grandmother',
  'Grandson',
  'Granddaughter',
  'Friend',
  'Other',
];

const monthsPerYear = 12;
// The shortest positive term and largest smallint term, in decimal years.
const minPolicyTermYears = 0.08;
const maxPolicyTermYears = 2730.58;

int? parsePolicyTermMonths(String? value, {required int minimum}) {
  final years = double.tryParse(value?.trim() ?? '');
  final minimumYears = minimum == 0 ? 0 : minPolicyTermYears;
  if (years == null ||
      !years.isFinite ||
      years < minimumYears ||
      years > maxPolicyTermYears) {
    return null;
  }
  return (years * monthsPerYear).round();
}

bool isValidPolicyholderPhone(String phone) {
  final digits = phone.replaceAll(RegExp(r'\D'), '');
  return RegExp(r'^[+]?[0-9 .()-]+$').hasMatch(phone) &&
      digits.length >= 7 &&
      digits.length <= 15;
}

bool isValidPolicyholderEmail(String email) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);
