/// Model laporan kerusakan milik User.
///
/// Terhubung ke tabel Supabase `public.service_requests`. RLS membatasi
/// pembacaan: pemilik request (user) dan bengkel terkait (workshop).
class ServiceRequestModel {
  final String id;
  final String requestNumber;
  final String userId;
  final String workshopId;
  final String motorcycleId;
  final String title;
  final String description;
  final String status;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  ServiceRequestModel({
    required this.id,
    required this.requestNumber,
    required this.userId,
    required this.workshopId,
    required this.motorcycleId,
    required this.title,
    required this.description,
    this.status = 'submitted',
    this.createdAt,
    this.updatedAt,
  });

  /// Kolom untuk insert (tanpa id / created_at / updated_at).
  Map<String, dynamic> toInsertMap() => {
        'request_number': requestNumber,
        'user_id': userId,
        'workshop_id': workshopId,
        'motorcycle_id': motorcycleId,
        'title': title,
        'description': description,
        'status': status,
      };

  factory ServiceRequestModel.fromJson(Map<String, dynamic> json) {
    return ServiceRequestModel(
      id: json['id'] as String,
      requestNumber: (json['request_number'] as String?) ?? '',
      userId: json['user_id'] as String,
      workshopId: json['workshop_id'] as String,
      motorcycleId: json['motorcycle_id'] as String,
      title: (json['title'] as String?) ?? '',
      description: (json['description'] as String?) ?? '',
      status: (json['status'] as String?) ?? 'submitted',
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'] as String)
          : null,
    );
  }
}
