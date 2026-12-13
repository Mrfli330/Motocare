/// Model pesan chat di dalam sebuah percakapan.
///
/// Terhubung ke tabel Supabase `public.messages`. `attachment_url` menyimpan
/// path dalam-bucket bucket `chat-attachments` (format
/// `{senderId}/{conversationId}/{fileName}`), bukan URL publik.
class MessageModel {
  final String id;
  final String conversationId;
  final String senderId;
  final String message;
  final String? attachmentUrl;
  final bool isRead;
  final DateTime? createdAt;

  const MessageModel({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.message,
    this.attachmentUrl,
    this.isRead = false,
    this.createdAt,
  });

  factory MessageModel.fromJson(Map<String, dynamic> json) {
    return MessageModel(
      id: json['id'] as String,
      conversationId: json['conversation_id'] as String,
      senderId: json['sender_id'] as String,
      message: json['message'] as String,
      attachmentUrl: json['attachment_url'] as String?,
      isRead: json['is_read'] as bool? ?? false,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
    );
  }

  Map<String, dynamic> toInsertMap() {
    final map = <String, dynamic>{
      'conversation_id': conversationId,
      'sender_id': senderId,
      'message': message,
    };
    if (attachmentUrl != null) {
      map['attachment_url'] = attachmentUrl;
    }
    return map;
  }

  /// True bila [userId] adalah pengirim pesan ini.
  bool isOwnMessage(String userId) => senderId == userId;

  /// Gabungkan [existing] dengan snapshot [incomingRows] dari Realtime stream,
  /// deduplikasi berdasarkan `id` (baris terbaru menimpa), lalu urutkan menaik
  /// menurut `createdAt`.
  static List<MessageModel> mergeRealtimeRows({
    required List<MessageModel> existing,
    required List<Map<String, dynamic>> incomingRows,
  }) {
    final byId = <String, MessageModel>{
      for (final m in existing) m.id: m,
    };
    for (final row in incomingRows) {
      final parsed = MessageModel.fromJson(row);
      byId[parsed.id] = parsed;
    }
    final list = byId.values.toList()
      ..sort((a, b) {
        final ta = a.createdAt?.millisecondsSinceEpoch ?? 0;
        final tb = b.createdAt?.millisecondsSinceEpoch ?? 0;
        return ta.compareTo(tb);
      });
    return list;
  }
}
