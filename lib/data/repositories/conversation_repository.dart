import 'package:motocare/data/models/conversation_model.dart';
import 'package:motocare/services/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Repository percakapan User–Owner — Supabase `public.conversations`.
///
/// Satu percakapan per pasangan (user_id, workshop_id); RLS memastikan
/// hanya peserta transaksi yang dapat membaca baris.
class ConversationRepository {
  final SupabaseClient? _clientOverride;

  ConversationRepository({SupabaseClient? clientOverride})
      : _clientOverride = clientOverride;

  SupabaseClient? get _client =>
      _clientOverride ?? SupabaseService.instance?.client;

  bool get isOnline => _client != null;

  static const _selectWithRelations =
      '*, profiles(full_name, email), workshops(name), messages(id, sender_id, message, is_read, created_at)';
  static const _selectProfileWorkshop =
      '*, profiles(full_name, email), workshops(name)';

  List<ConversationModel> _parseSorted(List<dynamic> rows) {
    final list = rows
        .whereType<Map<String, dynamic>>()
        .map(ConversationModel.fromJson)
        .toList();
    list.sort((a, b) {
      final ta = (a.lastMessageAt ?? a.updatedAt ?? a.createdAt)
              ?.millisecondsSinceEpoch ??
          0;
      final tb = (b.lastMessageAt ?? b.updatedAt ?? b.createdAt)
              ?.millisecondsSinceEpoch ??
          0;
      return tb.compareTo(ta);
    });
    return list;
  }

  /// Percakapan milik User yang sedang login (difilter eksplisit ke user_id).
  Future<List<ConversationModel>> listMine() async {
    final client = _client;
    if (client == null) return const <ConversationModel>[];
    final authUid = client.auth.currentUser?.id;
    try {
      final base = client.from('conversations').select(_selectWithRelations);
      final filtered = authUid != null ? base.eq('user_id', authUid) : base;
      final rows = await filtered.order('created_at', ascending: false);
      return _parseSorted(rows);
    } catch (_) {
      try {
        final base = client.from('conversations').select(_selectProfileWorkshop);
        final filtered = authUid != null ? base.eq('user_id', authUid) : base;
        final rows = await filtered.order('created_at', ascending: false);
        return _parseSorted(rows);
      } catch (_) {
        final base = client.from('conversations').select();
        final filtered = authUid != null ? base.eq('user_id', authUid) : base;
        final rows = await filtered.order('created_at', ascending: false);
        return _parseSorted(rows);
      }
    }
  }

  /// Percakapan yang masuk ke bengkel [workshopId] (sisi Owner).
  Future<List<ConversationModel>> listForWorkshop(String workshopId) async {
    final client = _client;
    if (client == null) return const <ConversationModel>[];
    try {
      final rows = await client
          .from('conversations')
          .select(_selectWithRelations)
          .eq('workshop_id', workshopId)
          .order('created_at', ascending: false);
      return _parseSorted(rows);
    } catch (_) {
      try {
        final rows = await client
            .from('conversations')
            .select(_selectProfileWorkshop)
            .eq('workshop_id', workshopId)
            .order('created_at', ascending: false);
        return _parseSorted(rows);
      } catch (_) {
        final rows = await client
            .from('conversations')
            .select()
            .eq('workshop_id', workshopId)
            .order('created_at', ascending: false);
        return _parseSorted(rows);
      }
    }
  }

  /// Percakapan yang masuk ke seluruh lokasi bengkel milik Owner.
  Future<List<ConversationModel>> listForWorkshops(
    List<String> workshopIds,
  ) async {
    final client = _client;
    if (client == null || workshopIds.isEmpty) {
      return const <ConversationModel>[];
    }
    try {
      final rows = await client
          .from('conversations')
          .select(_selectWithRelations)
          .inFilter('workshop_id', workshopIds)
          .order('created_at', ascending: false);
      return _parseSorted(rows);
    } catch (_) {
      try {
        final rows = await client
            .from('conversations')
            .select(_selectProfileWorkshop)
            .inFilter('workshop_id', workshopIds)
            .order('created_at', ascending: false);
        return _parseSorted(rows);
      } catch (_) {
        final rows = await client
            .from('conversations')
            .select()
            .inFilter('workshop_id', workshopIds)
            .order('created_at', ascending: false);
        return _parseSorted(rows);
      }
    }
  }

  /// Cari percakapan existing antara User dan bengkel, atau null.
  Future<ConversationModel?> findByUserAndWorkshop(
    String userId,
    String workshopId,
  ) async {
    final client = _client;
    if (client == null) return null;
    try {
      final row = await client
          .from('conversations')
          .select(_selectProfileWorkshop)
          .eq('user_id', userId)
          .eq('workshop_id', workshopId)
          .maybeSingle();
      if (row == null) return null;
      return ConversationModel.fromJson(row);
    } catch (_) {
      final row = await client
          .from('conversations')
          .select()
          .eq('user_id', userId)
          .eq('workshop_id', workshopId)
          .maybeSingle();
      if (row == null) return null;
      return ConversationModel.fromJson(row);
    }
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
    final effectiveUserId = client.auth.currentUser?.id ?? userId;
    final existing =
        await findByUserAndWorkshop(effectiveUserId, workshopId);
    if (existing != null) return existing;
    try {
      final row = await client
          .from('conversations')
          .insert(
            ConversationModel(
              id: '',
              userId: effectiveUserId,
              workshopId: workshopId,
            ).toInsertMap(),
          )
          .select(_selectProfileWorkshop)
          .single();
      return ConversationModel.fromJson(row);
    } catch (_) {
      final row = await client
          .from('conversations')
          .insert(
            ConversationModel(
              id: '',
              userId: effectiveUserId,
              workshopId: workshopId,
            ).toInsertMap(),
          )
          .select()
          .single();
      return ConversationModel.fromJson(row);
    }
  }
}
