import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insure_sathi/features/portfolio/policy_detail_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the policy details action shares one PDF attachment', (
    tester,
  ) async {
    final cache = Directory.systemTemp.createTempSync('policy-pdf-test-');
    addTearDown(() => cache.deleteSync(recursive: true));
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => cache.path,
    );
    const shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
    late File attachment;
    late String pdf;
    late Map<Object?, Object?> arguments;

    await tester.pumpWidget(
      MaterialApp(
        home: PolicyDetailScreen(
          agent: const (name: 'Mira Fernandes', phone: '+91 98800 11000'),
          policy: {
            'policy_number': 'P/01',
            'record_status': 'approved',
            'policyholder_name': 'Asha Rao',
            'policyholder_dob': '1989-08-03',
            'policyholder_phone': '+91 98765 43210',
            'insurance_type': 'life',
            'insurer': {'name': 'Sample Life Insurance'},
            'plan': {'name': 'Lifetime Protection Plan', 'plan_code': 'LP01'},
            'coverage_start_date': '2024-02-29',
            'premium_frequency': 'annual',
            'premium_installment_total_inr': '1581.07',
            'next_premium_due_date': '2099-02-28',
            'life_policy_details': {
              'basic_sum_assured_inr': 1234567.89,
              'policy_term_months': 240,
              'premium_paying_term_months': 120,
              'maturity_date': '2044-02-29',
            },
            'nominees': [
              for (var i = 0; i < 7; i++)
                {'full_name': 'Nominee ${i + 1}', 'relationship': 'Child'},
            ],
            'riders': [
              {'name': 'Accident cover', 'installment_premium_inr': '50.10'},
              {'name': 'Term rider', 'installment_premium_inr': 30.72},
            ],
          },
        ),
      ),
    );

    final share = find.byWidgetPredicate(
      (widget) => widget is IconButton && widget.tooltip == 'Share policy PDF',
    );
    await tester.runAsync(() async {
      final shared = Completer<void>();
      messenger.setMockMethodCallHandler(shareChannel, (call) async {
        expect(call.method, 'share');
        arguments = call.arguments as Map<Object?, Object?>;
        attachment = File((arguments['paths'] as List).single as String);
        pdf = latin1.decode(attachment.readAsBytesSync());
        shared.complete();
        return 'dev.fluttercommunity.plus/share/dismissed';
      });
      await tester.tap(share);
      await shared.future.timeout(const Duration(seconds: 5));
      for (
        var attempt = 0;
        attempt < 20 && attachment.existsSync();
        attempt++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pumpAndSettle();

    expect(attachment.uri.pathSegments.last, 'P_01_Summary.pdf');
    expect(attachment.existsSync(), isFalse);
    expect(arguments, containsPair('mimeTypes', ['application/pdf']));
    expect(
      arguments['text'],
      'Hi Asha Rao, here is your Lifetime Protection Plan policy summary.',
    );
    expect(arguments['originWidth'], greaterThan(0));
    expect(pdf, startsWith('%PDF-'));
    expect(RegExp(r'/Type\s*/Page\b').allMatches(pdf), hasLength(1));
    expect(tester.widget<IconButton>(share).onPressed, isNotNull);
  });
}
