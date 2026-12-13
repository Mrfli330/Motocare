import "package:flutter/material.dart";
import "package:motocare/data/models/user_model.dart";
import "package:motocare/features/settings/change_password_screen.dart";
import "package:motocare/features/settings/recovery_code_screen.dart";
import "package:motocare/features/settings/device_recovery_screen.dart";
import "package:motocare/services/auth_service.dart";
import "package:motocare/services/mode_dialog.dart";

/// Halaman Pengaturan untuk akun yang sedang login (User dan Owner).
///
/// Kelompok menu:
///   A. Akun Pengguna — informasi profil akun yang login.
///   B. Keamanan Akun — Recovery Code (terkoneksi ke RecoveryCodeScreen),
///      Pemulihan Perangkat (DeviceRecoveryScreen), Ganti Password
///      (ChangePasswordScreen).
///   C. Preferensi Aplikasi — Notifikasi & Tampilan (belum diaktifkan).
///   D. Tentang Aplikasi — nama, versi, informasi.
///
/// Menu yang belum diimplementasikan ditandai "Belum tersedia" dan TIDAK
/// dapat diklik (tidak ada tombol palsu dengan fungsi palsu).
class SettingsScreen extends StatefulWidget {
  final UserModel user;
  const SettingsScreen({super.key, required this.user});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const Color _navy = Color(0xFF1E3A8A);
  static const Color _blue = Color(0xFF3B82F6);
  static const Color _bg = Color(0xFFF8FAFC);
  static const Color _grey = Color(0xFF64748B);
  static const Color _red = Color(0xFFEF4444);

  bool _loading = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _navy,
        foregroundColor: Colors.white,
        title: const Text("Pengaturan"),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Bagian A: Akun Pengguna
              _buildSection("Akun Pengguna", Icons.person_outline, [
                _infoRow("Nama Lengkap", widget.user.fullName),
                const Divider(height: 1),
                _infoRow("Email", widget.user.email),
                const Divider(height: 1),
                _infoRow("Role", widget.user.isOwner ? "Owner" : "Pengguna"),
              ]),

              const SizedBox(height: 24),

              // Bagian B: Keamanan Akun
              _buildSection("Keamanan Akun", Icons.security, [
                _settingsTile(
                  icon: Icons.vpn_key,
                  title: "Recovery Code",
                  subtitle: "Kode untuk memulihkan akses password",
                  trailing: Icons.arrow_forward_ios,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => RecoveryCodeScreen(user: widget.user),
                    ),
                  ),
                ),
                const Divider(height: 1),
                _settingsTile(
                  icon: Icons.restore,
                  title: "Pemulihan Perangkat",
                  subtitle: "Daftarkan perangkat & recovery code perangkat",
                  trailing: Icons.arrow_forward_ios,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => DeviceRecoveryScreen(user: widget.user),
                    ),
                  ),
                ),
                const Divider(height: 1),
                _settingsTile(
                  icon: Icons.lock,
                  title: "Ganti Password",
                  subtitle: "Ubah password akun Anda",
                  trailing: Icons.arrow_forward_ios,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ChangePasswordScreen(user: widget.user),
                    ),
                  ),
                ),
              ]),

              const SizedBox(height: 24),

              // Bagian C: Preferensi Aplikasi
              _buildSection("Preferensi Aplikasi", Icons.tune, [
                _settingsTile(
                  icon: Icons.notifications_none,
                  title: "Notifikasi",
                  subtitle: "Belum tersedia",
                  enabled: false,
                  trailing: Icons.info_outline,
                  onTap: null,
                ),
                const Divider(height: 1),
                _settingsTile(
                  icon: Icons.brightness_6,
                  title: "Tampilan / Tema",
                  subtitle: "Belum tersedia",
                  enabled: false,
                  trailing: Icons.info_outline,
                  onTap: null,
                ),
              ]),

              const SizedBox(height: 24),

              // Bagian D: Tentang Aplikasi
              _buildSection("Tentang Aplikasi", Icons.info_outline, [
                _infoRow("Nama Aplikasi", "MotoCare"),
                const Divider(height: 1),
                _infoRow("Versi", "1.0.0+1"),
                const Divider(height: 1),
                _infoRow(
                  "Tentang",
                  "Aplikasi manajemen bengkel & perawatan sepeda motor "
                      "lokal dan offline. Tanpa server, tanpa cloud.",
                ),
              ]),

              const SizedBox(height: 32),

              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton(
                  onPressed: _loading ? null : _logout,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _red,
                    side: BorderSide(color: _red.withValues(alpha: 0.5)),
                  ),
                  child: const Text(
                    "Keluar Akun",
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSection(String title, IconData icon, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 10,
              backgroundColor: _blue.withValues(alpha: 0.12),
              child: Icon(icon, size: 16, color: _blue),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _navy,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ...children,
      ],
    );
  }

  Widget _settingsTile({
    required IconData icon,
    required String title,
    required String subtitle,
    bool enabled = true,
    required IconData trailing,
    required VoidCallback? onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      leading: CircleAvatar(
        radius: 16,
        backgroundColor: enabled
            ? _blue.withValues(alpha: 0.12)
            : Colors.grey.withValues(alpha: 0.10),
        child: Icon(
          icon,
          size: 18,
          color: enabled ? _blue : Colors.grey.withValues(alpha: 0.5),
        ),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: enabled ? Colors.black87 : Colors.grey.withValues(alpha: 0.5),
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(
          fontSize: 12,
          color: enabled ? _grey : Colors.grey.withValues(alpha: 0.5),
        ),
      ),
      trailing: Icon(
        trailing,
        size: 16,
        color: enabled
            ? Colors.grey.withValues(alpha: 0.4)
            : Colors.grey.withValues(alpha: 0.3),
      ),
      onTap: enabled ? onTap : null,
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: _grey),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _logout() async {
    final confirmed = await ModeDialog.showLogoutConfirm(
      context,
      widget.user.isOwner ? ModeDialog.ownerMode : ModeDialog.userMode,
    );
    if (!mounted || !confirmed) return;

    setState(() => _loading = true);
    await AuthService().logout();
    if (mounted) {
      setState(() => _loading = false);
      ModeDialog.performLogout(context);
    }
  }
}
