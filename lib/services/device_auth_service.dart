import "package:flutter/services.dart";

/// Kesalahan yang dikembalikan lapisan native Android (Keystore / BiometricPrompt).
class DeviceAuthException implements Exception {
  final String code;
  final String message;
  const DeviceAuthException(this.code, this.message);

  factory DeviceAuthException.from(PlatformException e) => DeviceAuthException(
    e.code,
    e.message ?? "Kesalahan autentikasi perangkat tidak diketahui.",
  );

  @override
  String toString() => "DeviceAuthException($code: $message)";
}

/// Wrapper Dart di atas MethodChannel `com.muhamadrafli.motocare/device_recovery`
/// (implementasi native ada di android/.../DeviceRecoveryManager.kt).
///
/// Semua operasi kriptografis (generate Keystore, decrypt via CryptoObject)
/// dijalankan di native Android. Dart hanya mengoransi alur dan menyimpan
/// ciphertext — private key tetap di dalam Android Keystore.
class DeviceAuthService {
  static const _channelName = "com.muhamadrafli.motocare/device_recovery";

  final MethodChannel channel;

  DeviceAuthService({MethodChannel? channel})
    : channel = channel ?? MethodChannel(_channelName);

  /// Daftarkan perangkat: buat pasangan kunci RSA-2048 di Android Keystore,
  /// enkripsi payload pemulihan dengan kunci publik, kembalikan ciphertext
  /// (disimpan Flutter di SQLite user_devices.encrypted_recovery_secret).
  Future<Map<String, dynamic>> registerDevice({
    required int userId,
    required String deviceName,
    required String deviceId,
  }) async {
    try {
      final result = await channel.invokeMapMethod<String, dynamic>(
        "registerDevice",
        <String, dynamic>{
          "user_id": userId,
          "device_name": deviceName,
          "device_id": deviceId,
        },
      );
      return result ?? <String, dynamic>{};
    } on PlatformException catch (e) {
      throw DeviceAuthException.from(e);
    }
  }

  /// Jalankan BiometricPrompt + CryptoObject, dekripsi ciphertext yang tersimpan,
  /// validasi binding user_id / device_id / purpose / versi, kembalikan {ok, nonce}.
  Future<Map<String, dynamic>> authenticateDecrypt({
    required int userId,
    required String deviceId,
    required String alias,
    required String encryptedRecoverySecret,
  }) async {
    try {
      final result = await channel.invokeMapMethod<String, dynamic>(
        "authenticateDecrypt",
        <String, dynamic>{
          "user_id": userId,
          "device_id": deviceId,
          "alias": alias,
          "encrypted_recovery_secret": encryptedRecoverySecret,
        },
      );
      return (result ?? <dynamic, dynamic>{}).cast<String, dynamic>();
    } on PlatformException catch (e) {
      throw DeviceAuthException.from(e);
    }
  }

  /// Cabut kunci perangkat dari Keystore (best-effort). Pencabutan logis
  /// (is_revoked di SQLite) diurus oleh lapisan aplikasi.
  Future<Map<String, dynamic>> revokeDevice({required String alias}) async {
    try {
      final result = await channel.invokeMapMethod<String, dynamic>(
        "revokeDevice",
        <String, dynamic>{"alias": alias},
      );
      return result ?? <String, dynamic>{};
    } on PlatformException catch (e) {
      throw DeviceAuthException.from(e);
    }
  }

  /// Cek keberadaan & status kunci di Android Keystore.
  ///
  /// [KeyStatus] membedakan key benar-benar dapat dipakai (`keyUsable`)
  /// dari sekadar `containsAlias` (syarat 1 & 6: jangan anggap containsAlias
  /// saja cukup).
  Future<KeyStatus> checkDeviceKey({required String alias}) async {
    try {
      final result = await channel.invokeMapMethod<String, dynamic>(
        "checkDeviceKey",
        <String, dynamic>{"alias": alias},
      );
      final m = (result ?? <String, dynamic>{}).cast<String, dynamic>();
      return KeyStatus(
        exists: m["exists"] == true,
        hardwareBacked: m["hardwareBacked"] == true,
        keyUsable: m["keyUsable"] == true,
      );
    } on PlatformException catch (e) {
      throw DeviceAuthException.from(e);
    }
  }

  /// Self-test kunci: enkripsi public key + dekripsi private key via
  /// BiometricPrompt.CryptoObject (PIN/pola utama, sidik jari opsional).
  ///
  /// HANYA dipanggil saat pengguna memulai aksi yang butuh private key,
  /// tidak otomatis saat halaman dibuka.
  Future<KeyTestResult> testKeyUsage({required String alias}) async {
    try {
      final result = await channel.invokeMapMethod<String, dynamic>(
        "testKeyUsage",
        <String, dynamic>{"alias": alias},
      );
      final m = (result ?? <String, dynamic>{}).cast<String, dynamic>();
      final status = m["status"] as String? ?? "invalid";
      return KeyTestResult(
        status: status,
        hardwareBacked: m["hardwareBacked"] == true,
      );
    } on PlatformException catch (e) {
      throw DeviceAuthException.from(e);
    }
  }

  /// Cek apakah biometrik/kredensial tersedia dan terdaftar di perangkat.
  Future<bool> checkBiometricSupport() async {
    try {
      final supported = await channel.invokeMethod<bool>(
        "checkBiometricSupport",
        <String, dynamic>{},
      );
      return supported == true;
    } on PlatformException catch (e) {
      throw DeviceAuthException.from(e);
    }
  }
}

/// Hasil pemeriksaan kunci di Android Keystore.
///
/// `containsAlias` saja tidak cukup untuk menyatakan perangkat dapat dipulihkan:
/// `keyUsable` menandakan private key benar-benar masih dapat diambil.
class KeyStatus {
  final bool exists;
  final bool hardwareBacked;
  final bool keyUsable;

  const KeyStatus({
    required this.exists,
    required this.hardwareBacked,
    required this.keyUsable,
  });
}

/// Hasil self-test kunci (enkripsi public key + dekripsi private key
/// via BiometricPrompt.CryptoObject).
///
/// Status: "valid" | "invalid" | "missing" | "cancelled" | "failed".
/// Hanya "valid" yang membuktikan private key masih dapat digunakan.
class KeyTestResult {
  final String status;
  final bool hardwareBacked;

  const KeyTestResult({required this.status, required this.hardwareBacked});

  bool get isValid => status == "valid";
}
