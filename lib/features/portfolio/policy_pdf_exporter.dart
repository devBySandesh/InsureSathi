import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../../app/app_branding.dart';
import 'premium_due_clock.dart' show premiumDateInIndia;

abstract final class PolicyPdfExporter {
  static const _title = 'Policy Summary';
  static final _ink = PdfColor.fromInt(appTextColor.toARGB32());
  static final _muted = PdfColor.fromInt(appMutedTextColor.toARGB32());
  static final _bronze = PdfColor.fromInt(appThemeColor.toARGB32());
  static final _green = PdfColor.fromInt(appGreen.toARGB32());
  static final _cream = PdfColor.fromInt(appBackgroundColor.toARGB32());
  static final _sand = PdfColor.fromInt(appSandColor.toARGB32());
  static final _mint = PdfColor.fromInt(appLightGreen.toARGB32());

  static Future<void> sharePolicyPdf({
    required BuildContext context,
    required Map<String, dynamic> policy,
    required ({String name, String phone}) agent,
  }) async {
    final anchor = context.findRenderObject() as RenderBox?;
    final origin = anchor == null
        ? null
        : anchor.localToGlobal(Offset.zero) & anchor.size;
    final number = _value(policy['policy_number']);
    final holder = _value(policy['policyholder_name'], missing: '');
    final plan = PolicyDetailFormat.planName(policy, includeCode: false);
    final agentName = _value(agent.name, missing: 'your agent');
    final archived = policy['record_status'] == 'archived';

    final logo = await rootBundle.loadString('assets/icons/app_icon.svg');
    final font = pw.Font.ttf(
      await rootBundle.load('assets/fonts/InstrumentSans.ttf'),
    );
    final doc = pw.Document(
      title: _title,
      creator: appName,
      theme: pw.ThemeData.withFont(
        base: font,
        bold: pw.Font.helveticaBold(),
        fontFallback: [font],
      ),
    );
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                _header(logo, agent),
                pw.SizedBox(height: 14),
                _banner(policy, number, plan),
                pw.SizedBox(height: 14),
                _details(policy, archived: archived),
              ],
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                pw.SizedBox(height: 10),
                _rule(_sand),
                pw.SizedBox(height: 8),
                _line('Prepared by $agentName via $appName', 14, color: _muted),
              ],
            ),
          ],
        ),
      ),
    );

    final bytes = await doc.save();
    final cache = await getTemporaryDirectory();
    final staging = await cache.createTemp('insuresathi-policy-');
    try {
      final safeNumber = number.replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_');
      final prefix = safeNumber == '_' ? 'Policy' : safeNumber;
      final filename =
          '${prefix.substring(0, math.min(prefix.length, 72))}_Summary.pdf';
      final file = await File('${staging.path}/$filename').writeAsBytes(bytes);
      final greeting = holder.isEmpty ? 'Hi' : 'Hi $holder';
      final planLabel = plan == PolicyDetailFormat.missing ? '' : '$plan ';
      if (!context.mounted || ModalRoute.of(context)?.isCurrent == false) {
        return;
      }
      await SharePlus.instance.share(
        ShareParams(
          title: _title,
          files: [XFile(file.path, mimeType: 'application/pdf')],
          text: '$greeting, here is your ${planLabel}policy summary.',
          sharePositionOrigin: origin,
        ),
      );
    } finally {
      try {
        await staging.delete(recursive: true);
      } on FileSystemException {
        // The system can also clear the temporary directory.
      }
    }
  }

  static pw.Widget _header(String logo, ({String name, String phone}) agent) {
    return pw.Row(
      children: [
        pw.Expanded(
          child: pw.Row(
            children: [
              pw.SvgImage(svg: logo, width: 44, height: 44),
              pw.SizedBox(width: 8),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: [
                    _line(appName, 24, bold: true, color: _bronze),
                    _line(_title, 19),
                  ],
                ),
              ),
            ],
          ),
        ),
        pw.SizedBox(width: 16),
        pw.Expanded(
          child: pw.Container(
            decoration: pw.BoxDecoration(
              color: _cream,
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(12)),
            ),
            padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                _line('Agent contact', 13, color: _muted),
                _line(
                  _value(agent.name, missing: 'Your agent'),
                  18,
                  bold: true,
                ),
                pw.SizedBox(height: 3),
                _line('Phone / WhatsApp  ${_value(agent.phone)}', 14),
              ],
            ),
          ),
        ),
      ],
    );
  }

  static pw.Widget _banner(
    Map<String, dynamic> policy,
    String number,
    String plan,
  ) {
    final status = _status(policy);
    final badgeColor = switch (status) {
      'Due Soon' => const PdfColor.fromInt(0xFFFFE4A3),
      'Overdue' => const PdfColor.fromInt(0xFFFFD9D2),
      'Active' => _mint,
      _ => _cream,
    };
    final planCode = _value(policy['plan']?['plan_code'], missing: '');

    pw.Widget field(String label, String value, {double size = 18}) => _field(
      label,
      value,
      size: size,
      bold: true,
      labelColor: _mint,
      valueColor: PdfColors.white,
    );

    return pw.Container(
      decoration: pw.BoxDecoration(
        color: _green,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(14)),
      ),
      padding: const pw.EdgeInsets.symmetric(horizontal: 17, vertical: 12),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Row(
            children: [
              pw.Expanded(child: field('Policy number', number, size: 29)),
              pw.SizedBox(width: 10),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                decoration: pw.BoxDecoration(
                  color: badgeColor,
                  borderRadius: const pw.BorderRadius.all(
                    pw.Radius.circular(16),
                  ),
                ),
                child: _line(status, 15, bold: true),
              ),
            ],
          ),
          pw.SizedBox(height: 9),
          _rule(_mint),
          pw.SizedBox(height: 9),
          _columns(
            field('Policyholder', _value(policy['policyholder_name'])),
            field('Insurer', _value(policy['insurer']?['name'])),
          ),
          pw.SizedBox(height: 7),
          _columns(
            field(
              'Date of birth',
              PolicyDetailFormat.date(policy['policyholder_dob']),
            ),
            field('Mobile', _value(policy['policyholder_phone'])),
          ),
          pw.SizedBox(height: 7),
          if (planCode.isEmpty)
            field('Plan', _value(plan))
          else
            _columns(
              field('Plan', _value(plan)),
              field('Plan code', planCode),
              leftFlex: 3,
            ),
        ],
      ),
    );
  }

  static pw.Widget _details(
    Map<String, dynamic> policy, {
    required bool archived,
  }) {
    final life = policy['life_policy_details'] as Map?;
    final isLife = policy['insurance_type'] == 'life' || life != null;
    final date = PolicyDetailFormat.date;
    final term = PolicyDetailFormat.termMonths;
    final nominees = policy['nominees'] as List? ?? const [];
    final riders = policy['riders'] as List? ?? const [];

    return pw.Container(
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _sand),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(14)),
      ),
      padding: const pw.EdgeInsets.all(14),
      child: _columns(
        _section('Coverage', [
          if (isLife) ...[
            _field(
              'Sum assured',
              _inr(life?['basic_sum_assured_inr']),
              size: 22,
              bold: true,
            ),
            _columns(
              _field('Policy term', term(life?['policy_term_months'])),
              _field('Paying term', term(life?['premium_paying_term_months'])),
            ),
          ],
          _field('Start date', date(policy['coverage_start_date'])),
          if (isLife)
            _field('Maturity date', date(life?['maturity_date']))
          else
            _field('Coverage end date', date(policy['coverage_end_date'])),
          _entries('Nominees', nominees, (nominee) {
            final name = _value(nominee['full_name']);
            final relation = _value(nominee['relationship'], missing: '');
            return _line(relation.isEmpty ? name : '$name ($relation)', 17);
          }),
        ]),
        _section('Premium & renewal', [
          _field(
            'Total premium per payment',
            PolicyDetailFormat.totalPremium(
              policy['premium_installment_total_inr'],
            ),
            size: 22,
            bold: true,
          ),
          _field(
            'Payment frequency',
            PolicyDetailFormat.frequency(
              policy['premium_frequency'] as String?,
            ),
          ),
          if (!archived)
            _field('Next due date', date(policy['next_premium_due_date'])),
          _entries('Riders', riders, (rider) {
            return _columns(
              _line(_value(rider['name']), 17),
              _line(
                _inr(rider['installment_premium_inr']),
                17,
                align: pw.Alignment.centerRight,
              ),
              leftFlex: 3,
              rightFlex: 2,
              gap: 7,
            );
          }),
        ]),
        gap: 26,
      ),
    );
  }

  static pw.Widget _section(String title, List<pw.Widget> children) =>
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          _line(title, 20, bold: true, color: _bronze),
          pw.SizedBox(height: 5),
          _rule(_sand),
          for (final child in children) ...[pw.SizedBox(height: 7), child],
        ],
      );

  static pw.Widget _entries(
    String label,
    List entries,
    pw.Widget Function(Map entry) build,
  ) {
    // shortcut: the first six entries fit on one page, show the remaining count.
    const limit = 6;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.SizedBox(height: 4),
        _line(label, 15, bold: true, color: _bronze),
        pw.SizedBox(height: 3),
        for (final entry in entries.take(limit)) build(entry as Map),
        if (entries.isEmpty) _line('None recorded', 15, color: _muted),
        if (entries.length > limit)
          _line('+${entries.length - limit} more', 15, color: _muted),
      ],
    );
  }

  static pw.Widget _columns(
    pw.Widget left,
    pw.Widget right, {
    int leftFlex = 1,
    int rightFlex = 1,
    double gap = 14,
  }) => pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Expanded(flex: leftFlex, child: left),
      pw.SizedBox(width: gap),
      pw.Expanded(flex: rightFlex, child: right),
    ],
  );

  static pw.Widget _field(
    String label,
    String value, {
    double size = 18,
    bool bold = false,
    PdfColor? labelColor,
    PdfColor? valueColor,
  }) => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      _line(label, 14, color: labelColor ?? _muted),
      pw.SizedBox(height: 1),
      _line(value, size, bold: bold, color: valueColor),
    ],
  );

  static pw.Widget _line(
    String value,
    double size, {
    bool bold = false,
    PdfColor? color,
    pw.Alignment align = pw.Alignment.centerLeft,
  }) => pw.SizedBox(
    height: size * 1.18,
    child: pw.FittedBox(
      fit: pw.BoxFit.scaleDown,
      alignment: align,
      child: pw.Text(
        value,
        softWrap: false,
        style: pw.TextStyle(
          color: color ?? _ink,
          fontSize: size,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    ),
  );

  static pw.Widget _rule(PdfColor color) =>
      pw.Container(height: 0.8, color: color);

  static String _value(
    Object? value, {
    String missing = PolicyDetailFormat.missing,
  }) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? missing : text.replaceAll(RegExp(r'\s+'), ' ');
  }

  static String _inr(Object? value) =>
      PolicyDetailFormat.currency(value, symbol: 'Rs.');

  static String _status(Map<String, dynamic> policy) {
    final recordStatus = policy['record_status'] as String?;
    if (recordStatus == 'approved') {
      final due = DateTime.tryParse(
        policy['next_premium_due_date']?.toString() ?? '',
      );
      if (due != null) {
        final today = premiumDateInIndia(DateTime.now());
        final days = DateTime.utc(
          due.year,
          due.month,
          due.day,
        ).difference(today).inDays;
        if (days < 0) return 'Overdue';
        if (days < 15) return 'Due Soon';
      }
    }
    return PolicyDetailFormat.status(recordStatus);
  }
}

abstract final class PolicyDetailFormat {
  static const missing = '—';

  static String date(Object? date) {
    final value = date?.toString() ?? '';
    if (value.isEmpty) return missing;
    final parsed = DateTime.tryParse(value);
    return parsed == null
        ? value
        : '${parsed.day}/${parsed.month}/${parsed.year}';
  }

  static String status(String? status) {
    if (status == 'approved') return 'Active';
    return _capitalized(status);
  }

  static String planName(
    Map<String, dynamic> policy, {
    bool includeCode = true,
  }) {
    final printed = (policy['plan_name_as_printed'] as String?)?.trim();
    if (printed != null && printed.isNotEmpty) return printed;
    final plan = policy['plan'] as Map?;
    final name = (plan?['name'] as String?) ?? missing;
    final code = plan?['plan_code'] as String?;
    return includeCode && code != null && code.isNotEmpty
        ? '$code - $name'
        : name;
  }

  static String totalPremium(Object? value) {
    final total = value?.toString() ?? '';
    return total.isEmpty
        ? missing
        : 'Rs. ${IndianNumberFormatter.formatIndian(total)}';
  }

  static String currency(Object? value, {String symbol = '₹'}) {
    final text = value?.toString() ?? '';
    if (text.isEmpty) return missing;
    final amount = double.tryParse(text);
    if (amount == null) return '$symbol $text';
    return '$symbol ${IndianNumberFormatter.formatIndian(amount.toStringAsFixed(2))}';
  }

  static String frequency(String? value) => switch (value) {
    'half_yearly' => 'Half-yearly',
    'single' => 'Single Payment',
    _ => _capitalized(value),
  };

  static String termMonths(Object? months) {
    final count = int.tryParse(months?.toString() ?? '');
    if (count == null) return missing;
    final years = count ~/ 12;
    final remaining = count % 12;
    return [
      if (years > 0) '$years year${years == 1 ? '' : 's'}',
      if (remaining > 0 || years == 0)
        '$remaining month${remaining == 1 ? '' : 's'}',
    ].join(' ');
  }

  static String _capitalized(String? value) => value == null || value.isEmpty
      ? missing
      : value[0].toUpperCase() + value.substring(1);
}

/// Formats a plain digit string with Indian commas (lakhs, crores).
class IndianNumberFormatter {
  static String formatIndian(String digits) {
    final parts = digits.split('.');
    final integerPart = parts[0];
    final decimalPart = parts.length > 1 ? '.${parts[1]}' : '';
    if (integerPart.length <= 3) return '$integerPart$decimalPart';

    final reversed = integerPart.split('').reversed.join();
    final chunks = [reversed.substring(0, 3)];
    for (var i = 3; i < reversed.length; i += 2) {
      chunks.add(reversed.substring(i, math.min(i + 2, reversed.length)));
    }
    final formatted = chunks.reversed.map(
      (chunk) => chunk.split('').reversed.join(),
    );
    return '${formatted.join(',')}$decimalPart';
  }
}
