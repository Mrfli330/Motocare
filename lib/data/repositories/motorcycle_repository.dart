import 'package:motocare/data/models/motorcycle_model.dart';
import 'package:motocare/services/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Repository kendaraan User — Supabase `public.motorcycles`.
///
/// RLS memastikan hanya baris milik `auth.uid()` yang terlihat/terubah.
class MotorcycleRepository {
  final SupabaseClient? _clientOverride;

  MotorcycleRepository({SupabaseClient? clientOverride})
      : _clientOverride = clientOverride;

  SupabaseClient? get _client =>
      _clientOverride ?? SupabaseService.instance?.client;

  bool get isOnline => _client != null;

  Future<List<MotorcycleModel>> listMine() async {
    final client = _client;
    if (client == null) return const <MotorcycleModel>[];
    final rows = await client
        .from('motorcycles')
        .select()
        .order('created_at', ascending: false);
    return rows.map(MotorcycleModel.fromJson).toList();
  }

  Future<MotorcycleModel> add(MotorcycleModel motorcycle) async {
    final client = _client;
    if (client == null) {
      throw Exception('Supabase belum terkonfigurasi (offline).');
    }
    final row = await client
        .from('motorcycles')
        .insert(motorcycle.toInsertMap())
        .select()
        .single();
    return MotorcycleModel.fromJson(row);
  }

  Future<void> update({
    required String id,
    required Map<String, dynamic> fields,
  }) async {
    final client = _client;
    if (client == null) {
      throw Exception('Supabase belum terkonfigurasi (offline).');
    }
    await client
        .from('motorcycles')
        .update({
          ...fields,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', id);
  }

  Future<void> delete(String id) async {
    final client = _client;
    if (client == null) {
      throw Exception('Supabase belum terkonfigurasi (offline).');
    }
    await client.from('motorcycles').delete().eq('id', id);
  }
}
