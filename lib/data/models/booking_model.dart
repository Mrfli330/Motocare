/// Status booking — kolom `status` di `public.bookings`.
///
/// CHECK constraint: pending / accepted / rejected / reschedule_requested /
/// in_progress / cancelled / completed.
enum BookingStatus {
  pending('pending', 'Menunggu'),
  accepted('accepted', 'Disetujui'),
  rejected('rejected', 'Ditolak'),
  rescheduleRequested('reschedule_requested', 'Reschedule'),
  inProgress('in_progress', 'Sedang Dikerjakan'),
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

  /// Status yang masih aktif (menunggu, disetujui, atau sedang dikerjakan).
  bool get isActive =>
      this == BookingStatus.pending ||
      this == BookingStatus.accepted ||
      this == BookingStatus.inProgress;

  /// Validasi transisi status booking yang diizinkan sesuai alur bisnis.
  bool canTransitionTo(BookingStatus next) {
    switch (this) {
      case BookingStatus.pending:
        return next == BookingStatus.accepted ||
            next == BookingStatus.rejected ||
            next == BookingStatus.rescheduleRequested ||
            next == BookingStatus.cancelled;
      case BookingStatus.rescheduleRequested:
        return next == BookingStatus.accepted ||
            next == BookingStatus.rejected ||
            next == BookingStatus.cancelled;
      case BookingStatus.accepted:
        return next == BookingStatus.inProgress ||
            next == BookingStatus.cancelled;
      case BookingStatus.inProgress:
        return next == BookingStatus.completed;
      case BookingStatus.rejected:
      case BookingStatus.cancelled:
      case BookingStatus.completed:
        return false;
    }
  }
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

  /// Field display opsional dari hasil join relasi (tidak wajib ada di DB).
  final String? workshopName;
  final String? motorcycleName;
  final String? customerName;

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
    this.workshopName,
    this.motorcycleName,
    this.customerName,
  });

  factory BookingModel.fromJson(Map<String, dynamic> json) {
    final wsMap = json['workshops'];
    final motoMap = json['motorcycles'];
    final profileMap = json['profiles'];

    String? parsedWorkshopName;
    if (wsMap is Map<String, dynamic>) {
      parsedWorkshopName = wsMap['name'] as String?;
    }

    String? parsedMotoName;
    if (motoMap is Map<String, dynamic>) {
      final brand = (motoMap['brand'] as String? ?? '').trim();
      final model = (motoMap['model'] as String? ?? '').trim();
      final plate = (motoMap['license_plate'] as String? ?? '').trim();
      final base = [brand, model].where((e) => e.isNotEmpty).join(' ');
      if (base.isNotEmpty) {
        parsedMotoName = plate.isNotEmpty ? '$base ($plate)' : base;
      }
    }

    String? parsedCustomerName;
    if (profileMap is Map<String, dynamic>) {
      parsedCustomerName = profileMap['full_name'] as String?;
    }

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
      workshopName: parsedWorkshopName,
      motorcycleName: parsedMotoName,
      customerName: parsedCustomerName,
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
      map['scheduled_date'] = scheduledDate!.toUtc().toIso8601String();
    }
    if (notes != null) {
      map['notes'] = notes;
    }
    return map;
  }

  /// Payload update status (dipakai Owner/User: terima/tolak/reschedule/batal/proses/selesai).
  static Map<String, dynamic> toUpdateStatusMap({
    required BookingStatus status,
    DateTime? proposedDate,
    DateTime? scheduledDate,
  }) {
    final map = <String, dynamic>{
      'status': status.code,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (proposedDate != null) {
      map['proposed_date'] = proposedDate.toUtc().toIso8601String();
    }
    if (scheduledDate != null) {
      map['scheduled_date'] = scheduledDate.toUtc().toIso8601String();
    }
    return map;
  }

  /// Payload update detail booking (dipakai User saat mengedit pesanan booking).
  static Map<String, dynamic> toUpdateDetailsMap({
    String? workshopId,
    String? motorcycleId,
    String? serviceRequestId,
    bool clearServiceRequest = false,
    DateTime? scheduledDate,
    String? notes,
    BookingStatus? status,
  }) {
    final map = <String, dynamic>{
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (workshopId != null) {
      map['workshop_id'] = workshopId;
    }
    if (motorcycleId != null) {
      map['motorcycle_id'] = motorcycleId;
    }
    if (clearServiceRequest) {
      map['service_request_id'] = null;
    } else if (serviceRequestId != null) {
      map['service_request_id'] = serviceRequestId;
    }
    if (scheduledDate != null) {
      map['scheduled_date'] = scheduledDate.toUtc().toIso8601String();
    }
    if (notes != null) {
      map['notes'] = notes.isEmpty ? null : notes;
    }
    if (status != null) {
      map['status'] = status.code;
    }
    return map;
  }
}
