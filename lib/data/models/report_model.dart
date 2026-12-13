class ReportModel {
  final int? id;
  final int userId;
  final String title;
  final String reportType;
  final String filePath;
  final String createdAt;
  final String? startDate;
  final String? endDate;

  ReportModel({
    this.id,
    required this.userId,
    required this.title,
    required this.reportType,
    required this.filePath,
    required this.createdAt,
    this.startDate,
    this.endDate,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'user_id': userId,
      'title': title,
      'report_type': reportType,
      'file_path': filePath,
      'created_at': createdAt,
      'start_date': startDate,
      'end_date': endDate,
    };
  }

  factory ReportModel.fromMap(Map<String, dynamic> map) {
    return ReportModel(
      id: map['id'] as int?,
      userId: (map['user_id'] as int?) ?? 0,
      title: map['title'] as String,
      reportType: map['report_type'] as String,
      filePath: map['file_path'] as String,
      createdAt: map['created_at'] as String,
      startDate: map['start_date'] as String?,
      endDate: map['end_date'] as String?,
    );
  }
}
