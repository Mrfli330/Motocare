import "package:flutter/foundation.dart" show kIsWeb;
import "package:flutter/material.dart";
import "package:flutter/services.dart" show SystemNavigator;
import "package:motocare/data/models/user_model.dart";
import "package:motocare/features/auth/screens/login_screen.dart";
import "package:motocare/features/owner/dashboard/owner_dashboard_screen.dart";
import "package:motocare/features/user/dashboard/user_dashboard_screen.dart";
import "package:motocare/services/mode_service.dart";
import "package:motocare/services/unified_auth_service.dart";

/// Dialog bersama untuk Dashboard User/Owner.
///
/// Dua alur terpisah agar Logout tidak tercampur dengan navigasi Back:
/// - [showLogoutConfirm]: dipicu ikon Logout di AppBar. Khusus logout akun
///   dengan konfirmasi; Batal = tetap di dashboard.
/// - [showBackOptions]: dipicu tombol Back Android / swipe back saat sudah di
///   dashboard utama. Pilihan: pindah mode / keluar aplikasi / batal.
///   Keluar aplikasi TIDAK menghapus sesi, dan pindah mode TIDAK
///   mengakhiri sesi akun.
class ModeDialog {
  ModeDialog._();

  static const String userMode = "user";
  static const String ownerMode = "owner";

  /// Menampilkan dialog konfirmasi logout.
  /// Mengembalikan true jika pengguna memilih logout, false jika batal.
  static Future<bool> showLogoutConfirm(
    BuildContext context,
    String currentMode,
  ) async {
    final currentTitle = currentMode == ownerMode ? "Owner" : "User";
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text("Logout Akun"),
        content: Text(
          "Keluar dari akun mode $currentTitle? Data lokal tetap tersimpan.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("Batal"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("Logout"),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  /// Menjalankan logout: hapus sesi Supabase + lokal lalu kembali ke LoginScreen.
  static Future<void> performLogout(BuildContext context) async {
    await UnifiedAuthService.instance.logout();
    await ModeService.instance.clearSession();
    if (context.mounted) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    }
  }

  /// Menampilkan dialog pilihan saat menekan Back di dashboard utama.
  /// Mengembalikan "switch", "exit", "cancel", atau null.
  static Future<String?> showBackOptions(
    BuildContext context,
    UserModel user,
    String currentMode,
  ) async {
    final otherMode = currentMode == ownerMode ? userMode : ownerMode;
    final canSwitch = otherMode == ownerMode ? user.isOwner : user.isUser;
    final otherTitle = otherMode == ownerMode
        ? "Pindah ke Owner"
        : "Pindah ke User";

    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text("Pilihan"),
        content: const Text(
          "Anda berada di dashboard utama. Apa yang ingin dilakukan?",
        ),
        actions: [
          if (canSwitch)
            TextButton(
              onPressed: () => Navigator.pop(ctx, "switch"),
              child: Text(otherTitle),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, "exit"),
            child: const Text("Keluar dari Aplikasi"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, "cancel"),
            child: const Text("Batal"),
          ),
        ],
      ),
    );
  }

  /// Menjalankan aksi dari dialog Back.
  ///
  /// - "switch": ganti mode Owner/User TANPA menghapus sesi akun (memakai
  ///   [ModeService.setActiveMode], mekanisme yang sudah ada).
  /// - "exit": keluar dari aplikasi TANPA clearSession,
  ///   sehingga sesi dan data lokal tetap tersimpan saat aplikasi dibuka
  ///   lagi.
  /// - "cancel"/null: tidak ada aksi.
  static Future<void> handleBackAction(
    BuildContext context,
    String? action,
    UserModel user, {
    required String currentMode,
  }) async {
    if (action == null || action == "cancel") return;

    if (action == "switch") {
      final activeMode = currentMode;
      final otherMode = activeMode == ownerMode ? userMode : ownerMode;
      final canSwitch = otherMode == ownerMode ? user.isOwner : user.isUser;
      if (!canSwitch) return;
      await ModeService.instance.setActiveMode(otherMode);
      final Widget dest = otherMode == ownerMode
          ? OwnerDashboardScreen(owner: user)
          : UserDashboardScreen(user: user);
      if (context.mounted) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => dest),
          (route) => false,
        );
      }
    } else if (action == "exit") {
      // Keluar aplikasi saja, sesi dipertahankan (tidak logout).
      if (!kIsWeb) {
        await SystemNavigator.pop();
      }
    }
  }
}
