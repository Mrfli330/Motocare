class MaintenanceRecord {
  final int? id;
  final int userId;
  final String? motorcycleId;
  final String serviceType;
  final String? title;
  final String serviceDate;
  final int odometer;
  final int cost;
  final String? notes;
  final String? createdAt;
  final String? updatedAt;

  const MaintenanceRecord({
    this.id,
    required this.userId,
    this.motorcycleId,
    required this.serviceType,
    this.title,
    required this.serviceDate,
    required this.odometer,
    required this.cost,
    this.notes,
    this.createdAt,
    this.updatedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'user_id': userId,
      'motorcycle_id': motorcycleId,
      'service_type': serviceType,
      'title': title,
      'service_date': serviceDate,
      'odometer': odometer,
      'cost': cost,
      'notes': notes,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  factory MaintenanceRecord.fromMap(Map<String, dynamic> map) {
    return MaintenanceRecord(
      id: map['id'] as int?,
      userId: map['user_id'] as int? ?? 0,
      motorcycleId: map['motorcycle_id'] as String?,
      serviceType: map['service_type'] as String? ?? 'Lainnya',
      title: map['title'] as String?,
      serviceDate: map['service_date'] as String? ?? '',
      odometer: (map['odometer'] as int?) ?? 0,
      cost: (map['cost'] as num?)?.toInt() ?? 0,
      notes: map['notes'] as String?,
      createdAt: map['created_at'] as String?,
      updatedAt: map['updated_at'] as String?,
    );
  }

  MaintenanceRecord copyWith({
    int? id,
    int? userId,
    String? motorcycleId,
    String? serviceType,
    String? title,
    String? serviceDate,
    int? odometer,
    int? cost,
    String? notes,
    String? createdAt,
    String? updatedAt,
  }) {
    return MaintenanceRecord(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      motorcycleId: motorcycleId ?? this.motorcycleId,
      serviceType: serviceType ?? this.serviceType,
      title: title ?? this.title,
      serviceDate: serviceDate ?? this.serviceDate,
      odometer: odometer ?? this.odometer,
      cost: cost ?? this.cost,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
