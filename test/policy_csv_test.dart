import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insure_sathi/features/portfolio/policy_csv.dart';
import 'package:insure_sathi/features/portfolio/policy_repository.dart';
import 'package:insure_sathi/features/portfolio/portfolio_screen.dart';
import 'package:material_ui/material_ui.dart';

const _options = PolicyDraftOptions(
  insurers: [
    (id: 'insurer-id', name: 'Example Insurer'),
    (id: 'second-insurer-id', name: 'Other Insurer'),
  ],
  plans: [
    (id: 'plan-id', name: 'Example Plan', insurerId: 'insurer-id', code: '011'),
    (
      id: 'other-plan-id',
      name: 'Other Plan',
      insurerId: 'second-insurer-id',
      code: '077',
    ),
  ],
);

const _example = {
  'insurer': 'Example Insurer',
  'plan_code': '011',
  'policy_number': '00123',
  'policy_holder_name': '"Asha, Rao"',
  'dob': '18-06-1985',
  'phone': '+91 00000 00000',
  'email': 'asha@example.com',
  'address': '"12 Example Road, Pune"',
  'coverage_start_date': '15-06-2026',
  'policy_term': '20',
  'paying_term': '15',
  'basic_sum_assured': '500000',
  'base_premium_amount': '2400.00',
  'premium_frequency': 'Half-yearly',
  'nominee_name': 'Vijay Rao',
  'nominee_relation': 'Spouse',
  'nominee_dob': '1984-08-10',
  'rider1_name': 'Accident Benefit',
  'rider1_premium': '100.00',
};

String _csv(
  List<Map<String, String>> rows, {
  List<String> headers = policyCsvColumns,
  String lineEnding = '\n',
}) => [
  headers.join(','),
  for (final row in rows)
    headers.map((key) => row[key] ?? _example[key] ?? '').join(','),
].join(lineEnding);

void main() {
  test('CSV maps required fields, the nominee and three optional riders', () {
    final rows = parsePolicyCsv(
      '\uFEFF${_csv([
        {'rider2_name': 'Waiver', 'rider3_premium': '0'},
      ], lineEnding: '\r\n')}',
      _options,
    );

    expect(rows.single.error, isNull);
    expect(rows.single.draft, {
      'policy_number': '00123',
      'policyholder_name': 'Asha, Rao',
      'policyholder_dob': '1985-06-18',
      'policyholder_phone': '+91 00000 00000',
      'policyholder_email': 'asha@example.com',
      'policyholder_address': '12 Example Road, Pune',
      'insurer_id': 'insurer-id',
      'plan_id': 'plan-id',
      'insurance_type': 'life',
      'coverage_start_date': '2026-06-15',
      'policy_term_years': '20',
      'premium_paying_term_years': '15',
      'basic_sum_assured_inr': '500000',
      'installment_premium_inr': '2400.00',
      'premium_frequency': 'half_yearly',
      'policy_nominees': [
        {
          'full_name': 'Vijay Rao',
          'relationship': 'Spouse',
          'date_of_birth': '1984-08-10',
        },
      ],
      'policy_riders': [
        {'name': 'Accident Benefit', 'installment_premium_inr': '100.00'},
        {'name': 'Waiver'},
        {'installment_premium_inr': '0'},
      ],
    });
  });

  test('CSV requires every header and value except email and riders', () {
    final required = policyCsvColumns
        .where((column) => column != 'email' && !column.startsWith('rider'))
        .toList();
    final source = _csv([{}], headers: required).replaceFirst(
      'insurer,plan_code,policy_number,policy_holder_name',
      'Insurer,Plan code,Policy number,Policy holder name',
    );
    final row = parsePolicyCsv(source, _options).single;
    expect(row.error, isNull);
    expect(row.draft.containsKey('policyholder_email'), isFalse);
    expect(row.draft['policy_riders'], isEmpty);
    for (final column in required) {
      expect(
        () => parsePolicyCsv(
          _csv([
            {},
          ], headers: required.where((other) => other != column).toList()),
          _options,
        ),
        throwsFormatException,
      );
      expect(
        parsePolicyCsv(
          _csv([
            {column: ''},
          ]),
          _options,
        ).single.error,
        contains(column),
      );
    }
  });

  test('CSV rejects wrong dropdown labels, dates and row widths', () {
    final invalidValues = <({String column, String value, String message})>[
      (column: 'insurer', value: 'example insurer', message: 'exact insurer'),
      (
        column: 'plan_code',
        value: '011 - Example Plan',
        message: 'numeric plan code',
      ),
      (column: 'plan_code', value: '077', message: 'numeric plan code'),
      (
        column: 'premium_frequency',
        value: 'half_yearly',
        message: 'premium frequency',
      ),
      (
        column: 'nominee_relation',
        value: 'spouse',
        message: 'nominee relationship',
      ),
      (
        column: 'coverage_start_date',
        value: '30-02-2026',
        message: 'DD-MM-YYYY',
      ),
      (
        column: 'coverage_start_date',
        value: '2026-06-15',
        message: 'DD-MM-YYYY',
      ),
      (column: 'nominee_dob', value: '31-12-9999', message: 'earlier date'),
      (column: 'phone', value: '12', message: 'policyholder phone'),
      (column: 'email', value: 'asha', message: 'policyholder email'),
      (column: 'paying_term', value: '21', message: 'cannot exceed'),
      (
        column: 'base_premium_amount',
        value: '0',
        message: 'positive INR amount',
      ),
      (column: 'rider3_premium', value: '-1', message: 'rider3_premium'),
    ];
    for (final invalid in invalidValues) {
      final row = parsePolicyCsv(
        _csv([
          {invalid.column: invalid.value},
        ]),
        _options,
      ).single;
      expect(row.number, 2);
      expect(row.error, contains(invalid.message), reason: invalid.column);
    }
    expect(
      parsePolicyCsv(
        '${policyCsvColumns.join(',')}\n1002',
        _options,
      ).single.error,
      contains('one cell for each column'),
    );
    expect(
      () =>
          parsePolicyCsv('policy_number,policy_holder_name\n1,"Asha', _options),
      throwsFormatException,
    );
  });

  testWidgets('CSV preview blocks bad rows and retries a failed draft import', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 720);
    addTearDown(tester.view.reset);
    final repository = _Repository();
    final picker = _Picker()
      ..source = _csv([
        {'policy_number': 'INVALID'},
      ]);
    final previousPicker = FilePickerPlatform.instance;
    FilePickerPlatform.instance = picker;
    addTearDown(() => FilePickerPlatform.instance = previousPicker);

    await tester.pumpWidget(
      MaterialApp(
        home: PortfolioScreen(
          onOpenProfile: () {},
          onOpenInsurerInfo: () {},
          onOpenPlanInfo: () {},
          onSignOut: () async {},
          createPolicyRepository: () => repository,
        ),
      ),
    );

    await tester.tap(find.bySemanticsLabel('Drafts'));
    await tester.pumpAndSettle();
    final menu = find.byTooltip('Draft actions');
    final anchor = tester.getRect(menu);
    expect(find.text('Import CSV'), findsNothing);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    expect(find.text('New Draft'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('New Draft')).dy,
      greaterThan(anchor.bottom),
    );
    expect(
      tester.widget<AnimatedRotation>(find.byType(AnimatedRotation)).turns,
      0.125,
    );
    await tester.tapAt(anchor.center);
    await tester.pumpAndSettle();
    expect(find.text('Import CSV'), findsNothing);
    expect(
      tester.widget<AnimatedRotation>(find.byType(AnimatedRotation)).turns,
      0,
    );
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import CSV'));
    await tester.pumpAndSettle();
    expect(find.text('Example CSV entry'), findsOneWidget);
    final rawCsv = find.byType(SelectableText);
    final csv = tester.widget<SelectableText>(rawCsv).data!;
    expect(csv.split('\n').first, policyCsvColumns.join(','));
    expect(csv, contains('"12 Example Road, Pune"'));
    final example = parsePolicyCsv(csv, _options).single;
    expect(example.error, isNull);
    expect(example.draft['policyholder_address'], '12 Example Road, Pune');
    expect(
      tester.getTopLeft(rawCsv).dy,
      lessThan(tester.getTopLeft(find.text('Example table')).dy),
    );
    expect(find.text('011'), findsOneWidget);
    expect(find.text('000123456'), findsOneWidget);
    expect(find.text('15-06-2026'), findsOneWidget);
    expect(find.text('12 Example Road, Pune'), findsOneWidget);
    await tester.tap(find.text('Choose CSV'));
    await tester.pumpAndSettle();
    expect(
      find.text('Enter a policy number using digits only.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Import 1 draft'),
          )
          .onPressed,
      isNull,
    );
    expect(repository.attempts, 0);

    picker.source = _csv([
      {},
      {'policy_number': '00124'},
    ]);
    await tester.tap(find.text('Choose CSV'));
    await tester.pumpAndSettle();
    expect(find.text('Row 2 · 00123'), findsOneWidget);
    expect(repository.attempts, 0);

    final importButton = find.text('Import 2 drafts');
    await tester.tap(importButton);
    await tester.pumpAndSettle();
    expect(
      find.text('Could not confirm the import. Try again.'),
      findsOneWidget,
    );
    await tester.tap(importButton);
    await tester.pumpAndSettle();

    expect(repository.attempts, 2);
    expect(find.text('Imported 2 drafts.'), findsOneWidget);
    expect(find.widgetWithText(ListTile, '00123'), findsOneWidget);
    expect(find.widgetWithText(ListTile, '00124'), findsOneWidget);

    await tester.tap(find.widgetWithText(ListTile, '00123'));
    await tester.pumpAndSettle();
    expect(_fieldText(tester, 'Nominee Date of Birth'), '1984-08-10');
    expect(_fieldText(tester, 'Rider Name'), 'Accident Benefit');
    final addHolder = find.text('Add Policyholder');
    await tester.ensureVisible(addHolder);
    await tester.tap(addHolder);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add New'));
    await tester.pumpAndSettle();
    expect(_fieldText(tester, 'Name'), 'Asha, Rao');
    expect(_fieldText(tester, 'Date of Birth'), '1985-06-18');
    expect(_fieldText(tester, 'Phone'), '+91 00000 00000');
    expect(_fieldText(tester, 'Email'), 'asha@example.com');
    expect(_fieldText(tester, 'Address'), '12 Example Road, Pune');
    await tester.tap(find.text('Back to search'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Asha Rao'));
    await tester.pumpAndSettle();
    expect(find.text('Asha Rao'), findsOneWidget);
  });
}

String _fieldText(WidgetTester tester, String label) => tester
    .widget<TextField>(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.labelText == label,
      ),
    )
    .controller!
    .text;

class _Repository extends Fake implements PolicyRepository {
  final _drafts = <Map<String, dynamic>>[];
  int attempts = 0;

  @override
  Future<PortfolioOverview> getPortfolioOverview() async => PortfolioOverview(
    asOf: DateTime.utc(2026, 12, 10),
    dueThisMonthInr: '0.00',
    collectedThisMonthInr: '0.00',
    collectedLastMonthInr: '0.00',
    activePolicyCount: 0,
    upcomingDues: const [],
  );

  @override
  Future<PolicyDraftOptions> loadOptions() async => _options;

  @override
  Future<List<Policyholder>> listPolicyholders() async => const [
    Policyholder(id: 'holder-id', name: 'Asha Rao'),
  ];

  @override
  Future<List<Map<String, dynamic>>> listDrafts() async => _drafts;

  @override
  Future<int> importDrafts(List<Map<String, dynamic>> drafts) async {
    if (attempts++ == 0) throw StateError('Import unavailable');
    _drafts.addAll([
      for (final draft in drafts)
        {
          ...draft,
          'id': draft['policy_number'],
          'policyholder_prefill': {
            for (final entry in draft.entries)
              if (entry.key.startsWith('policyholder_'))
                entry.key: entry.value as String,
          },
        },
    ]);
    return drafts.length;
  }
}

class _Picker extends FilePickerPlatform {
  late String source;

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => _CsvFile(source);

  @override
  Future<void> clearTemporaryFiles() async {}
}

final class _CsvFile extends PlatformFile {
  _CsvFile(String source) : _bytes = utf8.encode(source);

  final Uint8List _bytes;

  @override
  String get name => 'policies.csv';

  @override
  int lengthSync() => _bytes.length;

  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(_bytes);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
