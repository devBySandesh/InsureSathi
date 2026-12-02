import 'dart:async';
import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../insurers/insurer_repository.dart';

typedef PolicyOption = ({String id, String name});
typedef PolicyPlanOption = ({
  String id,
  String name,
  String insurerId,
  String? code,
});

enum PolicySaveMode { draft, approved }

class PolicyDraftOptions {
  const PolicyDraftOptions({this.insurers = const [], this.plans = const []});

  final List<PolicyOption> insurers;
  final List<PolicyPlanOption> plans;
}

class ActivePolicy {
  const ActivePolicy({
    required this.policyNumber,
    this.policyholderName,
    this.insurerName,
  });

  ActivePolicy.fromRow(Map<String, dynamic> row)
    : policyNumber = row['policy_number'] as String,
      policyholderName =
          (row['policyholders'] as Map<String, dynamic>?)?['full_name']
              as String?,
      insurerName =
          (row['insurers'] as Map<String, dynamic>?)?['name'] as String?;

  final String policyNumber;
  final String? policyholderName;
  final String? insurerName;
}

class PolicyRepository {
  const PolicyRepository(this._client);

  final SupabaseClient _client;

  Future<List<ActivePolicy>> listActive() async {
    final rows = await _readAll(
      _client
          .from('policies')
          .select('''
            id, policy_number, insurers(name),
            policyholders!policies_policyholder_same_advisor(full_name)
          ''')
          .eq('record_status', 'approved'),
    );
    return rows.map(ActivePolicy.fromRow).toList()
      ..sort((a, b) => a.policyNumber.compareTo(b.policyNumber));
  }

  /// Loads a single active policy with all its details.
  Future<Map<String, dynamic>?> getActivePolicyDetails(String policyId) async {
    final rows = await _readAll(
      _client
          .from('policies')
          .select('''
            id, policy_number, insurance_type, insurer_id, plan_id, plan_name_as_printed,
            coverage_start_date, coverage_end_date, installment_premium_inr, premium_frequency,
            next_premium_due_date, record_status,
            insurers!policies_insurer_id_fkey(id, name, website_url, logo_url),
            insurance_plans!policies_plan_id_fkey(id, name, plan_code, insurer_id),
            policyholders!policies_policyholder_same_advisor(
              id, full_name, date_of_birth, phone, email, address),
            life_policy_details(
              basic_sum_assured_inr, proposal_date, maturity_date,
              policy_term_months, premium_paying_term_months),
            policy_nominees(id, full_name, relationship, date_of_birth, share_percent),
            policy_riders(id, name, coverage_start_date, installment_premium_inr)
          ''')
          .eq('id', policyId)
          .eq('record_status', 'approved'),
    );

    if (rows.isEmpty) return null;
    return _policyDetailFromRow(rows.first);
  }

  static Map<String, dynamic> _policyDetailFromRow(Map<String, dynamic> row) {
    final holder = row['policyholders'] as Map<String, dynamic>?;
    final nominees = (row['policy_nominees'] as List).cast<Map<String, dynamic>>()
      ..sort((a, b) => (a['id'] as String).compareTo(b['id'] as String));
    final riders = (row['policy_riders'] as List).cast<Map<String, dynamic>>()
      ..sort((a, b) => (a['id'] as String).compareTo(b['id'] as String));
    final lifeDetails = row['life_policy_details'] as Map<String, dynamic>?;
    final insurer = row['insurers'] as Map<String, dynamic>?;
    final plan = row['insurance_plans'] as Map<String, dynamic>?;

    return {
      ...row,
      'policyholder_name': holder?['full_name'],
      'policyholder_dob': holder?['date_of_birth'],
      'policyholder_phone': holder?['phone'],
      'policyholder_email': holder?['email'],
      'policyholder_address': holder?['address'],
      'policyholder_id': holder?['id'],
      'nominees': nominees,
      'riders': riders,
      'life_policy_details': lifeDetails,
      'insurer': insurer,
      'plan': plan,
    }
      ..remove('policyholders')
      ..remove('policy_nominees')
      ..remove('policy_riders')
      ..remove('life_policy_details')
      ..remove('insurers')
      ..remove('insurance_plans');
  }

  Future<PolicyDraftOptions> loadOptions() async {
    final (insurers, plans) = await (
      InsurerRepository(_client).list(),
      _readAll(
        _client
            .from('insurance_plans')
            .select('id, name, plan_code, insurer_id'),
      ),
    ).wait;

    return PolicyDraftOptions(
      insurers: [
        for (final insurer in insurers) (id: insurer.id, name: insurer.name),
      ],
      plans: [
        for (final plan in plans)
          (
            id: plan['id'] as String,
            name: plan['name'] as String,
            insurerId: plan['insurer_id'] as String,
            code: plan['plan_code'] as String?,
          ),
      ]..sort((a, b) => a.name.compareTo(b.name)),
    );
  }

  Future<List<Map<String, dynamic>>> listDrafts() async {
    final rows = await _readAll(
      _client
          .from('policies')
          .select('''
            id, policy_number, insurance_type, insurer_id, plan_id, draft_form_data,
            plan_name_as_printed, coverage_start_date, coverage_end_date,
            installment_premium_inr, premium_frequency, next_premium_due_date,
            policyholder_id,
            policyholders!policies_policyholder_same_advisor(
              full_name, date_of_birth, phone, email, address),
            life_policy_details(basic_sum_assured_inr,
              proposal_date, maturity_date, policy_term_months,
              premium_paying_term_months),
            policy_nominees(id, full_name, relationship, date_of_birth, position)
          ''')
          .eq('record_status', 'draft'),
    );
    return rows.map(_draftFromRow).toList();
  }

  static Map<String, dynamic> _draftFromRow(Map<String, dynamic> row) {
    final holder = row['policyholders'] as Map<String, dynamic>?;
    final nominees =
        (row['policy_nominees'] as List).cast<Map<String, dynamic>>()
          ..sort((a, b) {
            final position = (a['position'] as int).compareTo(
              b['position'] as int,
            );
            return position != 0
                ? position
                : (a['id'] as String).compareTo(b['id'] as String);
          });
    return {
        ...row,
        ...?row['life_policy_details'] as Map<String, dynamic>?,
        'policyholder_name': holder?['full_name'],
        'policyholder_dob': holder?['date_of_birth'],
        'policyholder_phone': holder?['phone'],
        'policyholder_email': holder?['email'],
        'policyholder_address': holder?['address'],
        'policy_nominees': nominees,
        ...?row['draft_form_data'] as Map<String, dynamic>?,
        'id': row['id'],
      }
      ..remove('draft_form_data')
      ..remove('life_policy_details')
      ..remove('policyholders');
  }

  Future<bool> save(
    String id,
    Map<String, dynamic> data,
    PolicySaveMode mode,
  ) async {
    final savedId = switch (mode) {
      PolicySaveMode.draft => await _client.rpc<String>(
        'save_policy_form_draft',
        params: {'p_policy_id': id, 'p_form_data': data},
      ),
      PolicySaveMode.approved => await _client.rpc<String>(
        'approve_policy',
        params: {'p_policy_id': id, 'p_data': data},
      ),
    };
    return savedId == id;
  }

  // Reuse the ID while retrying a save, including after a lost response.
  static String newId() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  Future<PostgrestList> _readAll(
    PostgrestFilterBuilder<PostgrestList> query,
  ) async {
    const pageSize = 500;
    final rows = <Map<String, dynamic>>[];
    var pageQuery = query;
    while (true) {
      final page = await pageQuery.order('id', ascending: true).limit(pageSize);
      if (page.isEmpty) return rows;
      rows.addAll(page);
      if (page.length < pageSize) return rows;
      pageQuery = query.gt('id', page.last['id'] as String);
    }
  }
}