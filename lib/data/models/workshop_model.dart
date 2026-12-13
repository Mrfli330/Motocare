// ignore_for_file: public_member_api_docs

import 'dart:math';

/// Model for a workshop (bengkel) backed by Supabase `workshops` table.
class WorkshopModel {
  final String id;
  final String ownerId;
  final String name;
  final String? description;
  final String address;
  final double? latitude;
  final double? longitude;
  final String? phoneNumber;
  final String? photoUrl;
  final String? operatingHours;
  final bool isActive;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const WorkshopModel({
    required this.id,
    required this.ownerId,
    required this.name,
    this.description,
    required this.address,
    this.latitude,
    this.longitude,
    this.phoneNumber,
    this.photoUrl,
    this.operatingHours,
    this.isActive = true,
    this.createdAt,
    this.updatedAt,
  });

  /// Coordinates are valid only when both are non-null and within range.
  bool get hasCoordinates =>
      latitude != null &&
      longitude != null &&
      latitude! >= -90 &&
      latitude! <= 90 &&
      longitude! >= -180 &&
      longitude! <= 180;

  /// Haversine distance in meters to [other] (format lat/lng).
  double? distanceTo(double? lat, double? lng) {
    if (!hasCoordinates || lat == null || lng == null) return null;
    const r = 6371000.0;
    final dLat = _toRad(latitude! - lat);
    final dLon = _toRad(longitude! - lng);
    final a =
        sin(dLat / 2) * sin(dLat / 2) +
        cos(_toRad(lat)) *
            cos(_toRad(latitude!)) *
            sin(dLon / 2) *
            sin(dLon / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return r * c;
  }

  factory WorkshopModel.fromJson(Map<String, dynamic> json) {
    return WorkshopModel(
      id: json['id'] as String,
      ownerId: json['owner_id'] as String,
      name: json['name'] as String? ?? '',
      description: json['description'] as String?,
      address: json['address'] as String? ?? '',
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      phoneNumber: json['phone_number'] as String?,
      photoUrl: json['photo_url'] as String?,
      operatingHours: json['operating_hours'] as String?,
      isActive: json['is_active'] as bool? ?? true,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'] as String)
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'owner_id': ownerId,
      'name': name,
      'description': description,
      'address': address,
      'latitude': latitude,
      'longitude': longitude,
      'phone_number': phoneNumber,
      'photo_url': photoUrl,
      'operating_hours': operatingHours,
      'is_active': isActive,
      'created_at': createdAt?.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
    };
  }

  static double _toRad(double deg) => deg * 3.141592653589793 / 180.0;
}
