
import 'package:flutter/material.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/features/auth/screens/login_screen.dart';
import 'package:motocare/features/owner/dashboard/owner_dashboard_screen.dart';
import 'package:motocare/features/user/dashboard/user_dashboard_screen.dart';
import 'package:motocare/services/mode_service.dart';
import 'package:motocare/services/unified_auth_service.dart';

class SplashScreen extends StatefulWidget {
  final UserModel? pendingUser;

  const SplashScreen({super.key, this.pendingUser});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  final UnifiedAuthService _auth = UnifiedAuthService.instance;
  final ModeService _modeService = ModeService.instance;

  bool _ready = false;
  bool _selectingMode = false;
  UserModel? _user;

  @override
  void initState() {
    super.initState();

    if (widget.pendingUser != null) {
      // Login berhasil: langsung tampilkan pilihan mode.
      _user = widget.pendingUser;
      _ready = true;
    } else {
      // Aplikasi dibuka kembali: pulihkan sesi,
      // tetapi jangan gunakan mode yang pernah disimpan.
      _restoreSession();
    }
  }

  Future<void> _restoreSession() async {
    debugPrint('SPLASH: restoreSession start');

    try {
      final result = await _auth.restoreSession();

      debugPrint(
        'SPLASH: restoreSession result '
        'success=${result.success} '
        'user=${result.user != null} '
        'online=${result.online}',
      );

      if (!mounted) return;

      if (result.success && result.user != null) {
        _user = result.user;
      } else {
        _user = null;
      }
    } catch (e, s) {
      debugPrint('SPLASH: restoreSession EXCEPTION: $e\n$s');
      _user = null;
    } finally {
      if (mounted) {
        setState(() => _ready = true);
      }
    }
  }

  void _navigateToLogin() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => const LoginScreen(),
      ),
    );
  }

  Future<void> _selectMode(String role, UserModel user) async {
    if (_selectingMode) return;

    if (role == 'owner' && !user.isOwner) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Akun Anda tidak memiliki hak akses Owner.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    setState(() => _selectingMode = true);

    try {
      await _modeService.setActiveMode(role);
      await _modeService.saveLoginSession(user);

      if (!mounted) return;

      final Widget destination = role == 'owner'
          ? OwnerDashboardScreen(owner: user)
          : UserDashboardScreen(user: user);

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => destination),
        (route) => false,
      );
    } catch (e, s) {
      debugPrint('SPLASH: selectMode EXCEPTION: $e\n$s');

      if (mounted) {
        setState(() => _selectingMode = false);

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal memilih mode: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  Future<void> _logout() async {
    try {
      await _modeService.clearSession();
      await _auth.logout();

      if (!mounted) return;

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (_) => const LoginScreen(),
        ),
        (route) => false,
      );
    } catch (e) {
      debugPrint('SPLASH: logout EXCEPTION: $e');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal keluar: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  Widget _modeSelectionSection() {
    final user = _user!;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Halo, ${user.fullName}',
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w500,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          user.email,
          style: const TextStyle(
            fontSize: 12,
            color: Colors.white70,
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'Pilih Mode Aplikasi',
          style: TextStyle(
            fontSize: 14,
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),

        // Pilihan User selalu ditampilkan.
        _modeCard(
          title: 'Mode User',
          subtitle:
              'Kelola motor, riwayat servis, pengingat, dan pengeluaran.',
          icon: Icons.motorcycle,
          accent: const Color(0xFF3B82F6),
          loading: _selectingMode,
          onTap: () => _selectMode('user', user),
        ),

        // Pilihan Owner hanya ditampilkan apabila akun memiliki role owner.
        if (user.isOwner) ...[
          const SizedBox(height: 10),
          _modeCard(
            title: 'Mode Owner',
            subtitle:
                'Kelola inventaris, stok, transaksi, dan laporan bengkel.',
            icon: Icons.build,
            accent: const Color(0xFF93C5FD),
            loading: _selectingMode,
            onTap: () => _selectMode('owner', user),
          ),
        ] else ...[
          const SizedBox(height: 10),
          const Text(
            'Akses Mode Owner hanya tersedia untuk akun pemilik bengkel.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              color: Colors.white60,
            ),
          ),
        ],

        const SizedBox(height: 16),

        TextButton(
          onPressed: _selectingMode ? null : _logout,
          child: const Text(
            'Keluar',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 12,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1E3A8A),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: 24,
              vertical: 24,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.15),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.motorcycle,
                    size: 56,
                    color: Color(0xFF1E3A8A),
                  ),
                ),
                const SizedBox(height: 24),
                const Text(
                  'MotoCare',
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Solusi Mudah untuk Perawatan dan Perbaikan Motor Anda.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.white70,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 48),

                if (!_ready)
                  const SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      valueColor:
                          AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  )
                else if (_user == null)
                  FilledButton.tonal(
                    onPressed: _navigateToLogin,
                    child: const Text('Masuk'),
                  )
                else
                  _modeSelectionSection(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _modeCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color accent,
    required bool loading,
    required VoidCallback onTap,
  }) {
    return Card(
      color: Colors.white.withValues(alpha: 0.12),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: loading ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: accent.withValues(alpha: 0.2),
                child: Icon(
                  icon,
                  color: accent,
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                color: accent,
                size: 24,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
