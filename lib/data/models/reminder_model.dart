class ReminderModel {
  final int? id;
  final int userId;
  final String? motorcycleId;
  final String title;
  final String? description;
  final String? targetDate;
  final int? targetOdometer;
  final String status; // 'Akan Datang', 'Hari Ini', 'Terlewat', 'Selesai'
  final String createdAt;

  ReminderModel({
    this.id,
    required this.userId,
    this.motorcycleId,
    required this.title,
    this.description,
    this.targetDate,
    this.targetOdometer,
    required this.status,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'user_id': userId,
      'motorcycle_id': motorcycleId,
      'title': title,
      'description': description,
      'target_date': targetDate,
      'target_odometer': targetOdometer,
      'status': status,
      'created_at': createdAt,
    };
  }

  factory ReminderModel.fromMap(Map<String, dynamic> map) {
    return ReminderModel(
      id: map['id'] as int?,
      userId: map['user_id'] as int? ?? 0,
      motorcycleId: map['motorcycle_id'] as String?,
      title: map['title'] as String? ?? '',
      description: map['description'] as String?,
      targetDate: map['target_date'] as String?,
      targetOdometer: map['target_odometer'] as int?,
      status: map['status'] as String? ?? 'Akan Datang',
      createdAt: map['created_at'] as String? ?? '',
    );
  }

  ReminderModel copyWith({
    int? id,
    int? userId,
    String? motorcycleId,
    String? title,
    String? description,
    String? targetDate,
    int? targetOdometer,
    String? status,
    String? createdAt,
  }) {
    return ReminderModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      motorcycleId: motorcycleId ?? this.motorcycleId,
      title: title ?? this.title,
      description: description ?? this.description,
      targetDate: targetDate ?? this.targetDate,
      targetOdometer: targetOdometer ?? this.targetOdometer,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
