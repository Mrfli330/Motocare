import 'package:motocare/data/models/message_model.dart';
import 'package:motocare/services/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Repository pesan chat — Supabase `public.messages`.
///
/// RLS memastikan hanya peserta percakapan yang dapat membaca/menulis.
class MessageRepository {
  final SupabaseClient? _clientOverride;

  MessageRepository({SupabaseClient? clientOverride})
      : _clientOverride = clientOverride;

  SupabaseClient? get _client =>
      _clientOverride ?? SupabaseService.instance?.client;

  bool get isOnline => _client != null;

  /// Pesan-pesan di percakapan [conversationId], urut terlama dulu.
  Future<List<MessageModel>> listForConversation(String conversationId) async {
    final client = _client;
    if (client == null) return const <MessageModel>[];
    final rows = await client
        .from('messages')
        .select()
        .eq('conversation_id', conversationId)
        .order('created_at', ascending: true);
    return rows.map(MessageModel.fromJson).toList();
  }

  /// Kirim pesan baru ke percakapan.
  Future<MessageModel> send({
    required String conversationId,
    required String senderId,
    required String message,
    String? attachmentUrl,
  }) async {
    final client = _client;
    if (client == null) {
      throw Exception('Supabase belum terkonfigurasi (offline).');
    }
    final row = await client
        .from('messages')
        .insert(
          MessageModel(
            id: '',
            conversationId: conversationId,
            senderId: senderId,
            message: message,
            attachmentUrl: attachmentUrl,
          ).toInsertMap(),
        )
        .select()
        .single();
    return MessageModel.fromJson(row);
  }

  Future<void> markRead(String messageId) async {
    final client = _client;
    if (client == null) {
      throw Exception('Supabase belum terkonfigurasi (offline).');
    }
    await client.from('messages').update({'is_read': true}).eq('id', messageId);
  }

  /// Stream Realtime (Supabase) untuk tabel `messages` pada satu percakapan.
  /// Mengembalikan stream baris baru/diperbarui (list Map), atau null saat
  /// offline. Pemanggil wajib membatalkan langganan (subscription.cancel)
  /// dan melepas channel saat tidak dipakai.
  Stream<List<Map<String, dynamic>>>? streamForConversation(
    String conversationId,
  ) {
    final client = _client;
    if (client == null) return null;
    return client
        .from('messages')
        .stream(primaryKey: ['id'])
        .eq('conversation_id', conversationId)
        .order('created_at', ascending: true);
  }
}
