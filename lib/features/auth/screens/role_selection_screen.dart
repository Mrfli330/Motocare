import "package:flutter/material.dart";
import "package:motocare/data/models/user_model.dart";
import "package:motocare/services/mode_service.dart";
import "package:motocare/services/unified_auth_service.dart";
import "package:motocare/features/user/dashboard/user_dashboard_screen.dart";
import "package:motocare/features/owner/dashboard/owner_dashboard_screen.dart";
import "package:motocare/features/auth/screens/login_screen.dart";

/// Halaman pemilihan peran. Akun dua peran memilih; akun satu peran langsung diarahkan.
class RoleSelectionScreen extends StatefulWidget {
  final UserModel user;
  const RoleSelectionScreen({super.key, required this.user});

  @override
  State<RoleSelectionScreen> createState() => _RoleSelectionScreenState();
}

class _RoleSelectionScreenState extends State<RoleSelectionScreen> {
  final ModeService _modeService = ModeService.instance;

  @override
  void initState() {
    super.initState();
  }

  void _goToRole(String role, {bool replace = false}) async {
    await _modeService.setActiveMode(role);
    await _modeService.saveLoginSession(widget.user);
    if (!mounted) return;
    final Widget dest = role == "owner"
        ? OwnerDashboardScreen(owner: widget.user)
        : UserDashboardScreen(user: widget.user);
    final route = MaterialPageRoute(builder: (_) => dest);
    if (replace) {
      Navigator.pushReplacement(context, route);
    } else {
      Navigator.pushAndRemoveUntil(context, route, (route) => false);
    }
  }

  void _logout() async {
    await UnifiedAuthService.instance.logout();
    await _modeService.clearSession();
    if (!mounted) return;
    // Gunakan route eksplisit (bukan named route "/") karena app tidak
    // mendaftarkan route "/". LoginScreen adalah halaman awal (home).
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Pilih Mode Aplikasi"),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: _logout,
            tooltip: "Keluar",
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CircleAvatar(
                radius: 40,
                backgroundColor: const Color(0xFF1E3A8A)
                    .withValues(alpha: 0.12),
                child: const Icon(
                  Icons.person,
                  size: 40,
                  color: Color(0xFF1E3A8A),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                "Halo, ${widget.user.fullName}",
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1E3A8A),
                ),
              ),
              Text(
                widget.user.email,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 28),
              const Text(
                "Pilih mode aplikasi:",
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 16),
              _roleCard(
                role: "user",
                icon: Icons.motorcycle,
                color: const Color(0xFF3B82F6),
                title: "Mode User",
                subtitle:
                    "Kelola motor, riwayat servis, pengingat, dan pengeluaran.",
              ),
              if (widget.user.isOwner) ...[
                const SizedBox(height: 12),
                _roleCard(
                  role: "owner",
                  icon: Icons.build,
                  color: const Color(0xFF1E3A8A),
                  title: "Mode Owner",
                  subtitle:
                      "Kelola inventaris, stok, transaksi, dan laporan bengkel.",
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _roleCard({
    required String role,
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
  }) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _goToRole(role),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: color.withValues(alpha: 0.12),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: color,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: color),
            ],
          ),
        ),
      ),
    );
  }
}
