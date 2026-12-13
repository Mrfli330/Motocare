import "package:motocare/data/models/user_model.dart";
import "package:shared_preferences/shared_preferences.dart";

/// Sumber kebenaran tunggal untuk session login dan mode aktif (User/Owner).
class ModeService {
  static final ModeService instance = ModeService._init();
  ModeService._init();

  static const String sessionUserIdKey = "session_user_id";
  static const String sessionUserEmailKey = "session_user_email";
  static const String sessionUserRolesKey = "session_user_roles";
  static const String sessionActiveModeKey = "session_active_mode";
  static const String sessionOnlineUserIdKey = "session_online_user_id";
  // Key lama, ikut dibersihkan agar tidak tersisa.
  static const String legacySessionUserRoleKey = "session_user_role";

  Future<String?> getActiveMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(sessionActiveModeKey);
  }

  Future<void> setActiveMode(String mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(sessionActiveModeKey, mode);
  }

  Future<void> saveLoginSession(UserModel user) async {
    if (user.id == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(sessionUserIdKey, user.id!);
    await prefs.setString(sessionUserEmailKey, user.email);
    await prefs.setString(sessionUserRolesKey, user.roles.join(','));
  }

  Future<void> saveOnlineSession({
    required String userId,
    required String email,
    required List<String> roles,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(sessionOnlineUserIdKey, userId);
    await prefs.setString(sessionUserEmailKey, email);
    await prefs.setString(sessionUserRolesKey, roles.join(','));
  }

  Future<bool> hasActiveSession() async {
    final prefs = await SharedPreferences.getInstance();
    // Session lokal (SQLite) atau session online (Supabase) dianggap aktif.
    return prefs.getInt(sessionUserIdKey) != null ||
        prefs.getString(sessionOnlineUserIdKey) != null;
  }

  /// Session online Supabase yang tersimpan (id auth user), bila ada.
  Future<String?> getOnlineUserId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(sessionOnlineUserIdKey);
  }

  Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(sessionUserIdKey);
    await prefs.remove(sessionUserEmailKey);
    await prefs.remove(sessionUserRolesKey);
    await prefs.remove(sessionActiveModeKey);
    await prefs.remove(sessionOnlineUserIdKey);
    await prefs.remove(legacySessionUserRoleKey);
  }
}
