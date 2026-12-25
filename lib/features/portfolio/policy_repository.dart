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

class Policyholder {
  const Policyholder({
    required this.id,
    required this.name,
    this.phone,
    this.email,
  });

  Policyholder.fromRow(Map<String, dynamic> row)
    : id = row['id'] as String,
      name = row['full_name'] as String,
      phone = row['phone'] as String?,
      email = row['email'] as String?;

  final String id;
  final String name;
  final String? phone;
  final String? email;

  String? get contact => (phone?.trim().isNotEmpty ?? false) ? phone : email;
}

class ActivePolicy {
  const ActivePolicy({
    required this.id,
    required this.policyNumber,
    this.policyholderName,
    this.insurerName,
  });

  ActivePolicy.fromRow(Map<String, dynamic> row)
    : id = row['id'] as String,
      policyNumber = row['policy_number'] as String,
      policyholderName =
          (row['policyholders'] as Map<String, dynamic>?)?['full_name']
              as String?,
      insurerName =
          (row['insurers'] as Map<String, dynamic>?)?['name'] as String?;

  final String id;
  final String policyNumber;
  final String? policyholderName;
  final String? insurerName;
}

class PremiumDue {
  const PremiumDue({
    required this.policyId,
    required this.dueOn,
    this.policyNumber,
    this.policyholderName,
    this.totalInr,
  });

  PremiumDue.fromRow(Map<String, dynamic> row)
    : policyId = row['id'] as String,
      dueOn = DateTime.parse('${row['due_on']}T00:00:00Z'),
      policyNumber = row['policy_number'] as String?,
      policyholderName = row['policyholder_name'] as String?,
      totalInr = row['total_inr'] as String?;

  final String policyId;
  final DateTime dueOn;
  final String? policyNumber;
  final String? policyholderName;
  final String? totalInr;

  bool get canRecordPayment =>
      (policyNumber?.trim().isNotEmpty ?? false) && totalInr != null;
}

class PortfolioOverview {
  const PortfolioOverview({
    required this.asOf,
    required this.dueThisMonthInr,
    required this.collectedThisMonthInr,
    required this.collectedLastMonthInr,
    required this.activePolicyCount,
    required this.upcomingDues,
  });

  PortfolioOverview.fromRow(Map<String, dynamic> row)
    : asOf = DateTime.parse('${row['as_of']}T00:00:00Z'),
      dueThisMonthInr = row['due_this_month_inr'] as String?,
      collectedThisMonthInr = row['collected_this_month_inr'] as String,
      collectedLastMonthInr = row['collected_last_month_inr'] as String,
      activePolicyCount = row['active_policy_count'] as int,
      upcomingDues = (row['upcoming_dues'] as List)
          .cast<Map<String, dynamic>>()
          .map(PremiumDue.fromRow)
          .toList();

  final DateTime asOf;
  final String? dueThisMonthInr;
  final String collectedThisMonthInr;
  final String collectedLastMonthInr;
  final int activePolicyCount;
  final List<PremiumDue> upcomingDues;
}

enum PremiumPaymentResult { recorded, alreadyRecorded, stale, unavailable }

class PolicyRepository {
  const PolicyRepository(this._client);

  final SupabaseClient _client;

  Future<List<ActivePolicy>> listActive() => _listPolicies('approved');

  Future<List<ActivePolicy>> listArchived() => _listPolicies('archived');

  Future<PortfolioOverview> getPortfolioOverview() async =>
      PortfolioOverview.fromRow(
        await _client.rpc<Map<String, dynamic>>('get_portfolio_overview'),
      );

  Future<List<PremiumDue>> listUpcomingDues(int days) async {
    final dues = <PremiumDue>[];
    String? afterId;
    while (true) {
      final page = await _client.rpc<PostgrestList>(
        'list_upcoming_premium_dues',
        params: {'p_days': days, 'p_after_id': afterId},
      );
      if (page.isEmpty) break;
      dues.addAll(page.map(PremiumDue.fromRow));
      afterId = dues.last.policyId;
    }
    return dues..sort((left, right) {
      final dueOrder = left.dueOn.compareTo(right.dueOn);
      return dueOrder == 0
          ? left.policyId.compareTo(right.policyId)
          : dueOrder;
    });
  }

  Future<PremiumPaymentResult> markPremiumPaid(PremiumDue due) async {
    final result = await _client.rpc<String>(
      'mark_premium_paid',
      params: {
        'p_policy_id': due.policyId,
        'p_due_on': due.dueOn.toIso8601String().split('T').first,
        'p_expected_total_inr': due.totalInr,
      },
    );
    return switch (result) {
      'recorded' => PremiumPaymentResult.recorded,
      'already_recorded' => PremiumPaymentResult.alreadyRecorded,
      'stale' => PremiumPaymentResult.stale,
      'unavailable' => PremiumPaymentResult.unavailable,
      _ => throw StateError('Unexpected premium payment result'),
    };
  }

  Future<List<ActivePolicy>> _listPolicies(String status) async {
    final rows = await _readAll(
      _client
          .from('policies')
          .select('''
            id, policy_number, insurers(name),
            policyholders!policies_policyholder_same_advisor(full_name)
          ''')
          .eq('record_status', status),
    );
    return rows.map(ActivePolicy.fromRow).toList()
      ..sort((a, b) => a.policyNumber.compareTo(b.policyNumber));
  }

  Future<Map<String, dynamic>?> getActivePolicyDetails(String policyId) =>
      _getPolicyDetails(policyId, 'approved');

  Future<Map<String, dynamic>?> getArchivedPolicyDetails(String policyId) =>
      _getPolicyDetails(policyId, 'archived');

  Future<bool> setPolicyArchived(String id, {required bool archived}) =>
      _client.rpc<bool>(
        'set_policy_archived',
        params: {'p_policy_id': id, 'p_archived': archived},
      );

  Future<Map<String, dynamic>?> _getPolicyDetails(
    String policyId,
    String status,
  ) async {
    // Fetch policy with joins that work (noting that some tables need separate queries)
    final rows = await _readAll(
      _client
          .from('policies')
          .select('''
            id, policy_number, insurance_type, insurer_id, plan_id, plan_name_as_printed,
            coverage_start_date, coverage_end_date, installment_premium_inr, premium_frequency,
            next_premium_due_date:upcoming_premium_due_date, premium_installment_total_inr, record_status,
            insurers!policies_insurer_id_fkey(id, name, website_url, logo_url),
            policyholders!policies_policyholder_same_advisor(
              id, full_name, date_of_birth, phone, email, address),
            policy_nominees(id, full_name, relationship, date_of_birth, share_percent),
            policy_riders(id, name, coverage_start_date, installment_premium_inr)
          ''')
          .eq('id', policyId)
          .eq('record_status', status),
    );

    if (rows.isEmpty) return null;

    final policy = rows.first;

    // Fetch plan separately since composite FK doesn't work with PostgREST
    final planId = policy['plan_id'] as String?;
    final insurerId = policy['insurer_id'] as String?;
    Map<String, dynamic>? plan;
    if (planId != null && insurerId != null) {
      final planRows = await _readAll(
        _client
            .from('insurance_plans')
            .select('id, name, plan_code, insurer_id')
            .eq('id', planId)
            .eq('insurer_id', insurerId),
      );
      if (planRows.isNotEmpty) {
        plan = planRows.first;
      }
    }

    // Fetch life policy details separately (life_policy_details uses policy_id as primary key)
    Map<String, dynamic>? lifeDetails;
    if (policy['insurance_type'] == 'life') {
      try {
        final lifeRow = await _client
            .from('life_policy_details')
            .select('''
              basic_sum_assured_inr, proposal_date, maturity_date,
              policy_term_months, premium_paying_term_months
            ''')
            .eq('policy_id', policyId)
            .single();
        lifeDetails = Map<String, dynamic>.from(lifeRow);
      } catch (e) {
        // No life policy details found or other error
      }
    }

    return _policyDetailFromRow(policy, plan, lifeDetails);
  }

  static Map<String, dynamic> _policyDetailFromRow(
    Map<String, dynamic> row, [
    Map<String, dynamic>? plan,
    Map<String, dynamic>? lifeDetails,
  ]) {
    final holder = row['policyholders'] as Map<String, dynamic>?;
    final nominees =
        (row['policy_nominees'] as List).cast<Map<String, dynamic>>()
          ..sort((a, b) => (a['id'] as String).compareTo(b['id'] as String));
    final riders = (row['policy_riders'] as List).cast<Map<String, dynamic>>()
      ..sort((a, b) => (a['id'] as String).compareTo(b['id'] as String));
    final insurer = row['insurers'] as Map<String, dynamic>?;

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
      ..remove('insurers');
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

  Future<List<Policyholder>> listPolicyholders() async {
    final rows = await _readAll(
      _client.rpc<PostgrestList>('list_agent_policyholders'),
    );
    return rows.map(Policyholder.fromRow).toList()..sort((left, right) {
      final nameOrder = left.name.toLowerCase().compareTo(
        right.name.toLowerCase(),
      );
      return nameOrder == 0 ? left.id.compareTo(right.id) : nameOrder;
    });
  }

  Future<Policyholder> createPolicyholder(
    String id,
    Map<String, String> details,
  ) async {
    final row = await _client.rpc<Map<String, dynamic>>(
      'create_policyholder',
      params: {'p_holder_id': id, 'p_details': details},
    );
    return Policyholder.fromRow(row);
  }

  Future<List<Map<String, dynamic>>> listDrafts() async {
    final (rows, agent) = await (
      _readAll(
        _client
            .from('policies')
            .select('''
            id, policy_number, insurance_type, insurer_id, plan_id, draft_form_data,
            plan_name_as_printed, coverage_start_date, coverage_end_date,
            installment_premium_inr, premium_frequency, next_premium_due_date,
            policyholder_id, agent_id,
            policyholders!policies_policyholder_same_advisor(
              id, agent_id, full_name, date_of_birth, phone, email, address),
            life_policy_details(basic_sum_assured_inr,
              proposal_date, maturity_date, policy_term_months,
              premium_paying_term_months),
            policy_nominees(id, full_name, relationship, date_of_birth, position)
          ''')
            .eq('record_status', 'draft'),
      ),
      _client.from('agents').select('id').maybeSingle(),
    ).wait;
    return rows.map((row) => _draftFromRow(row, agent?['id'])).toList();
  }

  Future<bool> deleteDraft(String id) async =>
      _client.rpc<bool>('delete_policy_draft', params: {'p_policy_id': id});

  Future<int> importDrafts(List<Map<String, dynamic>> drafts) =>
      _client.rpc<int>('import_policy_drafts', params: {'p_drafts': drafts});

  static Map<String, dynamic> _draftFromRow(
    Map<String, dynamic> row,
    Object? agentId,
  ) {
    final holder = row['policyholders'] as Map<String, dynamic>?;
    final draft = row['draft_form_data'] as Map<String, dynamic>? ?? const {};
    const holderFields = {
      'policyholder_name': 'full_name',
      'policyholder_dob': 'date_of_birth',
      'policyholder_phone': 'phone',
      'policyholder_email': 'email',
      'policyholder_address': 'address',
    };
    String detail(Object? value) => value?.toString().trim() ?? '';
    final hasInlineDetails = holderFields.keys.any(
      (key) => detail(draft[key]).isNotEmpty,
    );
    final hasInlineEdits =
        hasInlineDetails &&
        holderFields.entries.any(
          (field) =>
              draft.containsKey(field.key) &&
              detail(draft[field.key]) != detail(holder?[field.value]),
        );
    final selected =
        holder != null &&
            agentId != null &&
            holder['agent_id'] == agentId &&
            (row['agent_id'] == null || row['agent_id'] == agentId) &&
            !hasInlineEdits
        ? Policyholder.fromRow(holder)
        : null;
    final prefill = <String, String>{};
    if (selected == null && (holder != null || hasInlineDetails)) {
      for (final field in holderFields.entries) {
        prefill[field.key] = detail(
          hasInlineDetails && draft.containsKey(field.key)
              ? draft[field.key]
              : holder?[field.value],
        );
      }
    }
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
        'policy_nominees': nominees,
        ...draft,
        'policyholder_id': row['policyholder_id'],
        'selected_policyholder': selected,
        'policyholder_prefill': prefill,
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
    final form = Map<String, dynamic>.of(data);
    final riders = form.remove('policy_riders') ?? const [];
    final savedId = switch (mode) {
      PolicySaveMode.draft => await _client.rpc<String>(
        'save_policy_form_draft',
        params: {'p_policy_id': id, 'p_form_data': form, 'p_riders': riders},
      ),
      PolicySaveMode.approved => await _client.rpc<String>(
        'approve_policy',
        params: {
          'p_policy_id': id,
          'p_data': form..remove('premium_due_day'),
          'p_riders': riders,
          'p_premium_due_day': data['premium_due_day'],
        },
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
