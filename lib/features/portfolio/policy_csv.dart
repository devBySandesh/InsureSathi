import 'package:csv/csv.dart';

import 'policy_form_values.dart';
import 'policy_repository.dart';

const policyCsvColumns = [
  'insurer',
  'plan_code',
  'policy_number',
  'policy_holder_name',
  'dob',
  'phone',
  'email',
  'address',
  'coverage_start_date',
  'policy_term',
  'paying_term',
  'basic_sum_assured',
  'base_premium_amount',
  'premium_frequency',
  'nominee_name',
  'nominee_relation',
  'nominee_dob',
  'rider1_name',
  'rider1_premium',
  'rider2_name',
  'rider2_premium',
  'rider3_name',
  'rider3_premium',
];
const maxPolicyCsvRows = 500;

final _requiredColumns = [
  for (final column in policyCsvColumns)
    if (column != 'email' && !column.startsWith('rider')) column,
];
final _digits = RegExp(r'^[0-9]+$');
final _date = RegExp(r'^([0-9]{2})-([0-9]{2})-([0-9]{4})$');
final _amount = RegExp(r'^[0-9]{1,12}(\.[0-9]{1,2})?$');

typedef PolicyCsvRow = ({
  int number,
  Map<String, dynamic> draft,
  String? error,
});

List<PolicyCsvRow> parsePolicyCsv(String text, PolicyDraftOptions options) {
  final source = text.startsWith('\uFEFF') ? text.substring(1) : text;
  final firstBreak = RegExp(r'\r\n|\n|\r').firstMatch(source)?.group(0);
  final List<List<String>> records;
  try {
    records = const CsvToListConverter(
      shouldParseNumbers: false,
      allowInvalid: false,
    ).convert<String>(source, eol: firstBreak ?? '\n');
  } on FormatException {
    throw const FormatException('Check the quotation marks in the CSV file.');
  }
  if (records.isEmpty) {
    throw const FormatException('The CSV file is empty.');
  }
  final headers = [
    for (final value in records.first)
      switch (value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '_')) {
        'policyholder_name' => 'policy_holder_name',
        final column => column,
      },
  ];
  if (headers.toSet().length != headers.length ||
      headers.any((header) => !policyCsvColumns.contains(header))) {
    throw const FormatException('Use the supported CSV headers once each.');
  }
  final missingHeaders = _requiredColumns.where(
    (column) => !headers.contains(column),
  );
  if (missingHeaders.isNotEmpty) {
    throw FormatException(
      'Add the required columns ${missingHeaders.join(', ')}.',
    );
  }

  final nowInIndia = DateTime.now().toUtc().add(
    const Duration(hours: 5, minutes: 30),
  );
  final today = DateTime.utc(nowInIndia.year, nowInIndia.month, nowInIndia.day);
  final rows = <PolicyCsvRow>[];
  for (final (index, record) in records.skip(1).indexed) {
    if (record.every((value) => value.trim().isEmpty)) continue;
    if (rows.length == maxPolicyCsvRows) {
      throw const FormatException(
        'Choose a CSV with up to $maxPolicyCsvRows policies.',
      );
    }

    var draft = <String, dynamic>{};
    String? error;
    if (record.length == headers.length) {
      final values = {
        for (final (column, value) in record.indexed)
          if (value.trim().isNotEmpty) headers[column]: value.trim(),
      };
      try {
        draft = _prepareDraft(values, options, today);
      } on FormatException catch (exception) {
        draft['policy_number'] = values['policy_number'];
        error = exception.message;
      }
    } else {
      error = 'Use one cell for each column, including blank cells.';
    }
    rows.add((number: index + 2, draft: draft, error: error));
  }
  if (rows.isEmpty) {
    throw const FormatException(
      'Add at least one policy row below the headers.',
    );
  }
  return rows;
}

Map<String, dynamic> _prepareDraft(
  Map<String, String> values,
  PolicyDraftOptions options,
  DateTime today,
) {
  final missing = _requiredColumns.where(
    (column) => !values.containsKey(column),
  );
  if (missing.isNotEmpty) {
    throw FormatException('Fill in ${missing.join(', ')}.');
  }
  if (values.values.any((value) => value.contains('\u0000'))) {
    throw const FormatException('Remove the invalid characters from this row.');
  }

  final number = values['policy_number']!;
  if (!_digits.hasMatch(number)) {
    throw const FormatException('Enter a policy number using digits only.');
  }
  final insurers = options.insurers.where(
    (insurer) => insurer.name == values['insurer'],
  );
  if (insurers.length != 1) {
    throw const FormatException(
      'Use the exact insurer name shown in the dropdown.',
    );
  }
  final insurerId = insurers.single.id;
  final planCode = values['plan_code']!;
  final plans = options.plans.where(
    (plan) => plan.insurerId == insurerId && plan.code == planCode,
  );
  if (!_digits.hasMatch(planCode) || plans.length != 1) {
    throw const FormatException(
      'Use a numeric plan code listed for that insurer.',
    );
  }
  final frequency = premiumFrequencyLabels.entries
      .where((entry) => entry.value == values['premium_frequency'])
      .firstOrNull;
  if (frequency == null) {
    throw FormatException(
      'Match the premium frequency dropdown (${premiumFrequencyLabels.values.join(', ')}).',
    );
  }
  final relationship = values['nominee_relation']!;
  if (!nomineeRelationships.contains(relationship)) {
    throw const FormatException(
      'Use the exact nominee relationship shown in the dropdown.',
    );
  }

  final phone = values['phone']!;
  if (!isValidPolicyholderPhone(phone)) {
    throw const FormatException('Enter a valid policyholder phone number.');
  }
  final email = values['email'];
  if (email != null && !isValidPolicyholderEmail(email)) {
    throw const FormatException('Enter a valid policyholder email address.');
  }

  final policyTerm = values['policy_term']!;
  final payingTerm = values['paying_term']!;
  final policyMonths = parsePolicyTermMonths(policyTerm, minimum: 1);
  final payingMonths = parsePolicyTermMonths(payingTerm, minimum: 0);
  if (policyMonths == null || payingMonths == null) {
    throw const FormatException(
      'Enter valid policy and paying terms in years.',
    );
  }
  if (payingMonths > policyMonths) {
    throw const FormatException(
      'The paying term cannot exceed the policy term.',
    );
  }

  final riders = <Map<String, String>>[];
  for (var index = 1; index <= 3; index++) {
    final name = values['rider${index}_name'];
    final premiumColumn = 'rider${index}_premium';
    final premium = values[premiumColumn];
    if (name == null && premium == null) continue;
    riders.add({
      'name': ?name,
      if (premium != null)
        'installment_premium_inr': _readAmount(
          premium,
          premiumColumn,
          allowZero: true,
        ),
    });
  }

  return {
    'policy_number': number,
    'insurance_type': 'life',
    'insurer_id': insurerId,
    'plan_id': plans.single.id,
    'policyholder_name': values['policy_holder_name']!,
    'policyholder_dob': _readDate(values['dob']!, 'dob', latest: today),
    'policyholder_phone': phone,
    'policyholder_email': ?email,
    'policyholder_address': values['address']!,
    'coverage_start_date': _readDate(
      values['coverage_start_date']!,
      'coverage_start_date',
    ),
    'policy_term_years': policyTerm,
    'premium_paying_term_years': payingTerm,
    'basic_sum_assured_inr': _readAmount(
      values['basic_sum_assured']!,
      'basic_sum_assured',
    ),
    'installment_premium_inr': _readAmount(
      values['base_premium_amount']!,
      'base_premium_amount',
    ),
    'premium_frequency': frequency.key,
    'policy_nominees': [
      {
        'full_name': values['nominee_name']!,
        'relationship': relationship,
        'date_of_birth': _readDate(
          values['nominee_dob']!,
          'nominee_dob',
          latest: today,
        ),
      },
    ],
    'policy_riders': riders,
  };
}

String _readDate(String value, String column, {DateTime? latest}) {
  final parts = _date.firstMatch(value);
  final iso = parts == null ? value : '${parts[3]}-${parts[2]}-${parts[1]}';
  final date = DateTime.tryParse('${iso}T00:00:00Z');
  if ((parts == null && latest == null) ||
      date == null ||
      date.year < 1 ||
      date.toIso8601String().split('T').first != iso) {
    final format = latest == null ? 'DD-MM-YYYY' : 'DD-MM-YYYY or YYYY-MM-DD';
    throw FormatException('Use a valid $format date for $column.');
  }
  if (latest != null && date.isAfter(latest)) {
    throw FormatException('Use today or an earlier date for $column.');
  }
  return iso;
}

String _readAmount(String value, String column, {bool allowZero = false}) {
  if (!_amount.hasMatch(value) || (!allowZero && double.parse(value) == 0)) {
    final range = allowZero ? 'zero or a positive' : 'a positive';
    throw FormatException(
      'Use $range INR amount with up to two decimals for $column.',
    );
  }
  return value;
}
