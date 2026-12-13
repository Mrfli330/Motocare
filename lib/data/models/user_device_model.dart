/// Data model untuk satu entri perangkat dalam tabel `user_devices`.
class UserDeviceModel {
  final int? id;
  final int userId;
  final String deviceName;
  final String deviceFingerprint;
  final String keystoreAlias;
  final String encryptedRecoverySecret;
  final String? recoveryCodeHash;
  final String createdAt;
  final bool isRevoked;

  UserDeviceModel({
    this.id,
    required this.userId,
    required this.deviceName,
    required this.deviceFingerprint,
    required this.keystoreAlias,
    required this.encryptedRecoverySecret,
    this.recoveryCodeHash,
    required this.createdAt,
    this.isRevoked = false,
  });

  factory UserDeviceModel.fromMap(Map<String, dynamic> map) {
    return UserDeviceModel(
      id: map["id"] as int?,
      userId: map["user_id"] as int,
      deviceName: map["device_name"] as String,
      deviceFingerprint: map["device_fingerprint"] as String,
      keystoreAlias: map["keystore_alias"] as String,
      encryptedRecoverySecret: map["encrypted_recovery_secret"] as String,
      recoveryCodeHash: map["recovery_code_hash"] as String?,
      createdAt: map["created_at"] as String,
      isRevoked: (map["is_revoked"] as int? ?? 0) == 1,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      "id": id,
      "user_id": userId,
      "device_name": deviceName,
      "device_fingerprint": deviceFingerprint,
      "keystore_alias": keystoreAlias,
      "encrypted_recovery_secret": encryptedRecoverySecret,
      "recovery_code_hash": recoveryCodeHash,
      "created_at": createdAt,
      "is_revoked": isRevoked ? 1 : 0,
    };
  }
}
