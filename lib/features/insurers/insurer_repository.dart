import 'package:supabase_flutter/supabase_flutter.dart';

class Insurer {
  const Insurer({
    required this.id,
    required this.name,
    this.websiteUrl,
    this.logoUrl,
  });

  Insurer.fromRow(Map<String, dynamic> row)
    : id = row['id'] as String,
      name = row['name'] as String,
      websiteUrl = row['website_url'] as String?,
      logoUrl = row['logo_url'] as String?;

  final String id;
  final String name;
  final String? websiteUrl;
  final String? logoUrl;
}

class InsurerRepository {
  const InsurerRepository(this._client);

  final SupabaseClient _client;

  Future<List<Insurer>> list() async {
    final rows = await _client
        .from('insurers')
        .select('id, name, website_url, logo_url')
        .order('name', ascending: true);
    return rows.map(Insurer.fromRow).toList();
  }

  Future<void> add({
    required String name,
    String? websiteUrl,
    String? logoUrl,
  }) async {
    await _client.from('insurers').insert({
      'name': name,
      'website_url': websiteUrl,
      'logo_url': logoUrl,
    });
  }

  Future<bool> remove(String id) async {
    final deleted = await _client
        .from('insurers')
        .delete()
        .eq('id', id)
        .select('id');
    return deleted.isNotEmpty;
  }
}
