import 'package:motocare/data/models/conversation_model.dart';
import 'package:motocare/services/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Repository percakapan User–Owner — Supabase `public.conversations`.
///
/// Satu percakapan per pasangan (user_id, workshop_id); RLS memastikan
/// hanya peserta transaksi yang dapat membaca baris.
class ConversationRepository {
  final SupabaseClient? _clientOverride;

  ConversationRepository({this._clientOverride});

  SupabaseClient? get _client =>
      _clientOverride ?? SupabaseService.instance?.client;

  bool get isOnline => _client != null;

  /// Percakapan milik User yang sedang login (RLS memfilter baris).
  Future<List<ConversationModel>> listMine() async {
    final client = _client;
    if (client == null) return const <ConversationModel>[];
    final rows = await client
        .from('conversations')
        .select()
        .order('created_at', ascending: false);
    return rows.map(ConversationModel.fromJson).toList();
  }

  /// Percakapan yang masuk ke bengkel [workshopId] (sisi Owner).
  Future<List<ConversationModel>> listForWorkshop(String workshopId) async {
    final client = _client;
    if (client == null) return const <ConversationModel>[];
    final rows = await client
        .from('conversations')
        .select()
        .eq('workshop_id', workshopId)
        .order('created_at', ascending: false);
    return rows.map(ConversationModel.fromJson).toList();
  }

  /// Cari percakapan existing antara User dan bengkel, atau null.
  Future<ConversationModel?> findByUserAndWorkshop(
    String userId,
    String workshopId,
  ) async {
    final client = _client;
    if (client == null) return null;
    final row = await client
        .from('conversations')
        .select()
        .eq('user_id', userId)
        .eq('workshop_id', workshopId)
        .maybeSingle();
    if (row == null) return null;
    return ConversationModel.fromJson(row);
  }

  /// Ambil percakapan existing, atau buat baru jika belum ada.
  Future<ConversationModel> getOrCreate({
    required String userId,
    required String workshopId,
  }) async {
    final client = _client;
    if (client == null) {
      throw Exception('Supabase belum terkonfigurasi (offline).');
    }
    final existing = await findByUserAndWorkshop(userId, workshopId);
    if (existing != null) return existing;
    final row = await client
        .from('conversations')
        .insert(
          ConversationModel(
            id: '',
            userId: userId,
            workshopId: workshopId,
          ).toInsertMap(),
        )
        .select()
        .single();
    return ConversationModel.fromJson(row);
  }
}
