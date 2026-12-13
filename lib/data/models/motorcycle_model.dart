/// Model kendaraan bermotor milik User.
///
/// Terhubung ke tabel Supabase `public.motorcycles`. RLS: hanya pemilik
/// (`user_id = auth.uid()`) yang dapat membacanya.
class MotorcycleModel {
  final String id;
  final String userId;
  final String brand;
  final String model;
  final int year;
  final String licensePlate;
  final int odometer;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  MotorcycleModel({
    required this.id,
    required this.userId,
    required this.brand,
    required this.model,
    required this.year,
    required this.licensePlate,
    required this.odometer,
    this.createdAt,
    this.updatedAt,
  });

  /// Label tampilan sederhana, mis. "Honda Vario 160".
  String get displayName => '$brand $model'.trim();

  /// Kolom untuk insert (tanpa id / created_at).
  Map<String, dynamic> toInsertMap() => {
    'user_id': userId,
    'brand': brand,
    'model': model,
    'year': year,
    'license_plate': licensePlate,
    'odometer': odometer,
  };

  factory MotorcycleModel.fromJson(Map<String, dynamic> json) {
    return MotorcycleModel(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      brand: (json['brand'] as String?) ?? '',
      model: (json['model'] as String?) ?? '',
      year: (json['year'] as num?)?.toInt() ?? 0,
      licensePlate: (json['license_plate'] as String?) ?? '',
      odometer: (json['odometer'] as num?)?.toInt() ?? 0,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'] as String)
          : null,
    );
  }
}
