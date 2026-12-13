/// Status booking — kolom `status` di `public.bookings`.
///
/// CHECK constraint: pending / accepted / rejected / reschedule_requested /
/// cancelled / completed.
enum BookingStatus {
  pending('pending', 'Menunggu'),
  accepted('accepted', 'Disetujui'),
  rejected('rejected', 'Ditolak'),
  rescheduleRequested('reschedule_requested', 'Reschedule'),
  cancelled('cancelled', 'Dibatalkan'),
  completed('completed', 'Selesai');

  const BookingStatus(this.code, this.label);

  final String code;
  final String label;

  static BookingStatus fromCode(String code) {
    return BookingStatus.values.firstWhere(
      (s) => s.code == code,
      orElse: () => BookingStatus.pending,
    );
  }

  /// Status yang masih aktif (menunggu atau sudah disetujui).
  bool get isActive =>
      this == BookingStatus.pending || this == BookingStatus.accepted;
}

/// Model booking servis — tabel Supabase `public.bookings`.
class BookingModel {
  final String id;
  final String userId;
  final String workshopId;
  final String motorcycleId;
  final String? serviceRequestId;
  final DateTime? scheduledDate;
  final String? notes;
  final BookingStatus status;
  final DateTime? proposedDate;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const BookingModel({
    required this.id,
    required this.userId,
    required this.workshopId,
    required this.motorcycleId,
    this.serviceRequestId,
    this.scheduledDate,
    this.notes,
    required this.status,
    this.proposedDate,
    this.createdAt,
    this.updatedAt,
  });

  factory BookingModel.fromJson(Map<String, dynamic> json) {
    return BookingModel(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      workshopId: json['workshop_id'] as String,
      motorcycleId: json['motorcycle_id'] as String,
      serviceRequestId: json['service_request_id'] as String?,
      scheduledDate: json['scheduled_date'] != null
          ? DateTime.tryParse(json['scheduled_date'] as String)
          : null,
      notes: json['notes'] as String?,
      status: BookingStatus.fromCode(json['status'] as String),
      proposedDate: json['proposed_date'] != null
          ? DateTime.tryParse(json['proposed_date'] as String)
          : null,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'] as String)
          : null,
    );
  }

  Map<String, dynamic> toInsertMap() {
    final map = <String, dynamic>{
      'user_id': userId,
      'workshop_id': workshopId,
      'motorcycle_id': motorcycleId,
      'status': status.code,
    };
    if (serviceRequestId != null) {
      map['service_request_id'] = serviceRequestId;
    }
    if (scheduledDate != null) {
      map['scheduled_date'] = scheduledDate!.toIso8601String();
    }
    if (notes != null) {
      map['notes'] = notes;
    }
    return map;
  }

  /// Payload update status (dipakai Owner: terima/tolak/reschedule).
  static Map<String, dynamic> toUpdateStatusMap({
    required BookingStatus status,
    DateTime? proposedDate,
  }) {
    final map = <String, dynamic>{'status': status.code};
    if (proposedDate != null) {
      map['proposed_date'] = proposedDate.toIso8601String();
    }
    return map;
  }
}
