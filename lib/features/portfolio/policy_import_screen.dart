import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart' show ListToCsvConverter;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

import '../../app/page_header.dart';
import 'policy_csv.dart';
import 'policy_repository.dart';

typedef PolicyImportResult = ({int imported, int skipped});

class PolicyImportScreen extends StatefulWidget {
  const PolicyImportScreen({super.key, required this.repository});

  final PolicyRepository repository;

  @override
  State<PolicyImportScreen> createState() => _PolicyImportScreenState();
}

class _PolicyImportScreenState extends State<PolicyImportScreen> {
  static const _maxFileBytes = 1024 * 1024;
  static final _numericPlanCode = RegExp(r'^[0-9]+$');
  static const _exampleFields = {
    'policy_number': '000123456',
    'policy_holder_name': 'Asha Rao',
    'dob': '18-06-1985',
    'phone': '0000000000',
    'email': 'asha@example.com',
    'address': '12 Example Road, Pune',
    'coverage_start_date': '15-06-2026',
    'policy_term': '20',
    'paying_term': '15',
    'basic_sum_assured': '500000',
    'base_premium_amount': '2400.00',
    'premium_frequency': 'Monthly',
    'nominee_name': 'Vijay Rao',
    'nominee_relation': 'Spouse',
    'nominee_dob': '10-08-1984',
    'rider1_name': 'Accident Benefit',
    'rider1_premium': '100.00',
  };

  late final _exampleOptions = widget.repository.loadOptions();
  List<PolicyCsvRow> _rows = const [];
  String? _fileName;
  String? _error;
  bool _loading = false;
  bool _saving = false;

  Future<void> _chooseCsv() async {
    if (_loading || _saving) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    String? error;
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['csv'],
      );
      if (file == null) return;
      final source = await _readCsv(file);
      if (!mounted) return;
      final options = await widget.repository.loadOptions();
      if (!mounted) return;
      final rows = parsePolicyCsv(source, options);
      setState(() {
        _rows = rows;
        _fileName = file.name;
      });
    } on FormatException catch (exception) {
      error = exception.message;
    } catch (_) {
      error = 'Could not prepare the CSV. Check your connection and try again.';
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          if (error != null) {
            _fileName = null;
            _rows = const [];
            _error = error;
          }
        });
      }
    }
  }

  Future<String> _readCsv(PlatformFile file) async {
    try {
      if (file.extension?.toLowerCase() != 'csv') {
        throw const FormatException('Choose a .csv file.');
      }
      final bytes = BytesBuilder(copy: false);
      if ((file.lengthSync() ?? 0) > _maxFileBytes) {
        throw const FormatException('Choose a CSV file up to 1 MB.');
      }
      await for (final chunk in file.readAsByteStream()) {
        if (bytes.length + chunk.length > _maxFileBytes) {
          throw const FormatException('Choose a CSV file up to 1 MB.');
        }
        bytes.add(chunk);
      }
      try {
        return utf8.decode(bytes.takeBytes());
      } on FormatException {
        throw const FormatException('Save the file as UTF-8 CSV.');
      }
    } finally {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        try {
          await FilePicker.clearTemporaryFiles();
        } catch (_) {
          // A temporary file cleanup failure should not discard the preview.
        }
      }
    }
  }

  Future<void> _import() async {
    if (_loading ||
        _saving ||
        _rows.isEmpty ||
        _rows.any((row) => row.error != null)) {
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final imported = await widget.repository.importDrafts([
        for (final row in _rows) row.draft,
      ]);
      if (!mounted) return;
      Navigator.of(context).pop<PolicyImportResult>((
        imported: imported,
        skipped: _rows.length - imported,
      ));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not confirm the import. Try again.';
      });
    }
  }

  Widget _buildExample(BuildContext context) {
    final theme = Theme.of(context);
    return Card.outlined(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: ValueKey(_rows.isEmpty),
        initiallyExpanded: _rows.isEmpty,
        shape: const Border(),
        collapsedShape: const Border(),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        title: const Text('Example CSV entry'),
        children: [
          FutureBuilder<PolicyDraftOptions>(
            future: _exampleOptions,
            builder: (context, snapshot) {
              final options = snapshot.data ?? const PolicyDraftOptions();
              final plan = options.plans.where((plan) {
                final code = plan.code;
                return code != null &&
                    _numericPlanCode.hasMatch(code) &&
                    options.insurers.any(
                      (insurer) => insurer.id == plan.insurerId,
                    ) &&
                    options.plans
                            .where(
                              (candidate) =>
                                  candidate.insurerId == plan.insurerId &&
                                  candidate.code == code,
                            )
                            .length ==
                        1;
              }).firstOrNull;
              final insurer = options.insurers
                  .where((insurer) => insurer.id == plan?.insurerId)
                  .firstOrNull;
              final example = {
                'insurer': insurer?.name ?? 'Example Insurer',
                'plan_code': plan?.code ?? '815',
                ..._exampleFields,
              };
              final csv = const ListToCsvConverter(eol: '\n').convert([
                policyCsvColumns,
                [for (final column in policyCsvColumns) example[column] ?? ''],
              ]);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  if (plan == null)
                    const Text(
                      'Use an insurer and plan code from your catalogue.',
                    ),
                  Text('Plain CSV', style: theme.textTheme.titleSmall),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.all(12),
                      child: SelectableText(
                        csv,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ),
                  Text('Example table', style: theme.textTheme.titleSmall),
                  Table(
                    columnWidths: const {
                      0: FlexColumnWidth(1.1),
                      1: FlexColumnWidth(),
                    },
                    children: [
                      for (final column in policyCsvColumns)
                        TableRow(
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(
                                top: 3,
                                bottom: 3,
                                right: 8,
                              ),
                              child: Text(
                                column,
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: Text(
                                example[column] ?? '',
                                style: theme.textTheme.bodyMedium,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasErrors = _rows.any((row) => row.error != null);
    final busy = _loading || _saving;
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: const PageHeader(title: 'Import policies'),
        body: SafeArea(
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: _rows.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: [
                    const Text(
                      'Choose a UTF-8 CSV with one policy per row. '
                      'Email and rider fields are optional. '
                      'Use exact dropdown labels, a numeric plan code, and DD-MM-YYYY for coverage start.',
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: busy ? null : _chooseCsv,
                          icon: const Icon(Icons.upload_file_outlined),
                          label: const Text('Choose CSV'),
                        ),
                        TextButton(
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(text: policyCsvColumns.join(',')),
                            );
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('CSV headers copied.'),
                                ),
                              );
                            }
                          },
                          child: const Text('Copy CSV headers'),
                        ),
                      ],
                    ),
                    if (busy)
                      LinearProgressIndicator(
                        semanticsLabel: _saving
                            ? 'Importing drafts'
                            : 'Reading CSV',
                      ),
                    if (_error case final error?)
                      Text(
                        error,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    _buildExample(context),
                    if (_fileName case final fileName?) ...[
                      Text(fileName, style: theme.textTheme.titleMedium),
                      Text(
                        hasErrors
                            ? 'Fix the highlighted rows and choose the CSV again.'
                            : 'Review the drafts below. Matching policies will be skipped.',
                      ),
                    ],
                  ],
                );
              }
              final row = _rows[index - 1];
              final number = row.draft['policy_number'];
              final premium = row.draft['installment_premium_inr'];
              final details = [
                row.draft['policyholder_name'],
                if (premium != null) '₹$premium',
                row.draft['coverage_start_date'],
              ].nonNulls.join(' • ');
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  number == null
                      ? 'Row ${row.number}'
                      : 'Row ${row.number} · $number',
                ),
                subtitle: row.error != null
                    ? Text(
                        row.error!,
                        style: TextStyle(color: theme.colorScheme.error),
                      )
                    : (details.isEmpty ? null : Text(details)),
              );
            },
          ),
        ),
        bottomNavigationBar: _rows.isEmpty
            ? null
            : SafeArea(
                minimum: const EdgeInsets.all(16),
                child: FilledButton(
                  onPressed: busy || hasErrors ? null : _import,
                  child: Text(
                    _rows.length == 1
                        ? 'Import 1 draft'
                        : 'Import ${_rows.length} drafts',
                  ),
                ),
              ),
      ),
    );
  }
}
