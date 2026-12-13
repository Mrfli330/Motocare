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

  const ConversationModel({
    required this.id,
    required this.userId,
    required this.workshopId,
    this.createdAt,
    this.updatedAt,
  });

  factory ConversationModel.fromJson(Map<String, dynamic> json) {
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
