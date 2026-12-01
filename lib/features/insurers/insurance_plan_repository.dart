import 'package:supabase_flutter/supabase_flutter.dart';

class InsurancePlan {
  const InsurancePlan({
    required this.id,
    required this.name,
    required this.insurerId,
    this.code,
  });

  InsurancePlan.fromRow(Map<String, dynamic> row)
    : id = row['id'] as String,
      name = row['name'] as String,
      insurerId = row['insurer_id'] as String,
      code = row['plan_code'] as String?;

  final String id;
  final String name;
  final String insurerId;
  final String? code;
}

class InsurancePlanRepository {
  const InsurancePlanRepository(this._client);

  final SupabaseClient _client;

  Future<List<InsurancePlan>> list() async {
    final rows = await _client
        .from('insurance_plans')
        .select('id, name, plan_code, insurer_id')
        .order('insurer_id', ascending: true)
        .order('name', ascending: true);
    return rows.map(InsurancePlan.fromRow).toList();
  }

  Future<void> add({
    required String name,
    required String insurerId,
    String? code,
  }) async {
    await _client.from('insurance_plans').insert({
      'name': name,
      'insurer_id': insurerId,
      'plan_code': code,
    });
  }

  Future<bool> remove(String id) async {
    final deleted = await _client
        .from('insurance_plans')
        .delete()
        .eq('id', id)
        .select('id');
    return deleted.isNotEmpty;
  }
}