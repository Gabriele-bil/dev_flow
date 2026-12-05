import 'package:supabase_flutter/supabase_flutter.dart';

final class __Name__Datasource {
  const __Name__Datasource(this._client);

  final SupabaseClient _client;

  Future<List<Map<String, dynamic>>> fetchAll() async {
    final rows = await _client
        .from('__table__')
        .select()
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }
}
