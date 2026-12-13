import "dart:convert";
import "dart:math";

import "package:crypto/crypto.dart";
import "package:shared_preferences/shared_preferences.dart";

/// Membuat & memegang identitas perangkat yang stabil di dalam satu instalasi
/// (tidak menempel ke hardware — aplikasi offline tanpa permission integrasi).
///
/// Alur:
/// 1. Baca/generate `motocare_device_id` dari SharedPreferences (hex 32).
/// 2. `fingerprint` = SHA-256 hex dari device_id + versi app (untuk
///    pencocokan logical, bukan identitas kriptografis).
class DeviceIdentityService {
  static const _idKey = "motocare_device_id";

  final SharedPreferences _prefs;

  DeviceIdentityService(this._prefs);

  static Future<DeviceIdentityService> create() async {
    final prefs = await SharedPreferences.getInstance();
    return DeviceIdentityService(prefs);
  }

  /// ID perangkat yang stabil selama aplikasi & SharedPreferences tidak
  /// dihapus. Setelah uninstall/reinstall, ID baru akan dibuat.
  String get deviceId {
    var id = _prefs.getString(_idKey);
    if (id == null || id.length < 32) {
      id = _generateId();
      _prefs.setString(_idKey, id);
    }
    return id;
  }

  /// Fingerprint ringkas (SHA-256 hex dari deviceId + appName + appVersion).
  String fingerprint({
    String appName = "MotoCare",
    String appVersion = "1.0.0",
  }) {
    final material = "$appName|$appVersion|$deviceId";
    return sha256.convert(utf8.encode(material)).toString();
  }

  static String _generateId() {
    final rnd = Random.secure();
    final bytes = List<int>.generate(16, (_) => rnd.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, "0")).join();
  }
}
