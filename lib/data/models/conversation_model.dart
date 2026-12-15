/// Model percakapan antara User dan Owner bengkel.
///
/// Terhubung ke tabel Supabase `public.conversations`. RLS memastikan hanya
/// peserta (user_id dan owner bengkel) yang dapat membaca baris tersebut.
class ConversationModel {
  final String id;
  final String userId;
  final String workshopId;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? userName;
  final String? userEmail;
  final String? workshopName;
  final String? lastMessage;
  final String? lastMessageSenderId;
  final DateTime? lastMessageAt;
  final int messageCount;

  const ConversationModel({
    required this.id,
    required this.userId,
    required this.workshopId,
    this.createdAt,
    this.updatedAt,
    this.userName,
    this.userEmail,
    this.workshopName,
    this.lastMessage,
    this.lastMessageSenderId,
    this.lastMessageAt,
    this.messageCount = 0,
  });

  factory ConversationModel.fromJson(Map<String, dynamic> json) {
    final profileMap = json['profiles'];
    final workshopMap = json['workshops'];
    final messagesRaw = json['messages'];

    String? parsedLastMessage;
    String? parsedLastSenderId;
    DateTime? parsedLastAt;
    int parsedCount = 0;

    if (messagesRaw is List && messagesRaw.isNotEmpty) {
      final parsedMessages = messagesRaw
          .whereType<Map<String, dynamic>>()
          .toList()
        ..sort((a, b) {
          final da = a['created_at'] != null
              ? DateTime.tryParse(a['created_at'] as String)
              : null;
          final db = b['created_at'] != null
              ? DateTime.tryParse(b['created_at'] as String)
              : null;
          return (db?.millisecondsSinceEpoch ?? 0)
              .compareTo(da?.millisecondsSinceEpoch ?? 0);
        });
      parsedCount = parsedMessages.length;
      if (parsedMessages.isNotEmpty) {
        final latest = parsedMessages.first;
        parsedLastMessage = latest['message'] as String?;
        parsedLastSenderId = latest['sender_id'] as String?;
        parsedLastAt = latest['created_at'] != null
            ? DateTime.tryParse(latest['created_at'] as String)
            : null;
      }
    }

    return ConversationModel(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      workshopId: json['workshop_id'] as String,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'] as String)
          : null,
      userName: profileMap is Map<String, dynamic>
          ? profileMap['full_name'] as String?
          : null,
      userEmail: profileMap is Map<String, dynamic>
          ? profileMap['email'] as String?
          : null,
      workshopName: workshopMap is Map<String, dynamic>
          ? workshopMap['name'] as String?
          : null,
      lastMessage: parsedLastMessage,
      lastMessageSenderId: parsedLastSenderId,
      lastMessageAt: parsedLastAt,
      messageCount: parsedCount,
    );
  }

  Map<String, dynamic> toInsertMap() => {
        'user_id': userId,
        'workshop_id': workshopId,
      };

  /// Pengguna [id] adalah peserta jika cocok dengan user atau owner bengkel.
  bool isParticipant(String id, {required String ownerId}) =>
      id == userId || id == ownerId;
}
