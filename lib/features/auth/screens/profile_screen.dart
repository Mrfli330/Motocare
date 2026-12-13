import 'package:flutter/material.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/services/supabase_auth_service.dart';
import 'package:motocare/services/mode_dialog.dart';

/// Halaman Profil: menampilkan data akun (online Supabase `profiles` bila
/// tersedia, lokal SQLite sebagai fallback) dan aksi logout.
class ProfileScreen extends StatefulWidget {
  final UserModel user;
  const ProfileScreen({super.key, required this.user});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final SupabaseAuthService _supabase = SupabaseAuthService.instance;

  String? _fullName;
  String? _email;
  bool _online = false;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    if (_supabase.isConfigured) {
      final session = _supabase.currentSession;
      if (session != null) {
        // Sesi online Supabase valid → pertahankan status online.
        // Jika getProfile gagal (mis. permission 42501 belum di-apply di remote),
        // tetap tampilkan data lokal tapi jangan menandai Offline (Lokal).
        try {
          final profile = await _supabase.getProfile(session.user.id);
          if (profile != null) {
            setState(() {
              _fullName =
                  profile['full_name'] as String? ?? widget.user.fullName;
              _email = profile['email'] as String? ?? widget.user.email;
              _online = true;
            });
            return;
          }
        } catch (_) {
          // Profil gagal diambil; tetap online, gunakan data lokal sebagai fallback.
        }
        setState(() {
          _fullName = widget.user.fullName;
          _email = widget.user.email;
          _online = true;
        });
        return;
      }
    }
    setState(() {
      _fullName = widget.user.fullName;
      _email = widget.user.email;
      _online = false;
    });
  }

  Future<void> _logout() async {
    final confirmed = await ModeDialog.showLogoutConfirm(
      context,
      widget.user.isOwner ? ModeDialog.ownerMode : ModeDialog.userMode,
    );
    if (!mounted) return;
    if (confirmed) {
      await _supabase.signOut();
      if (!mounted) return;
      await ModeDialog.performLogout(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Profil")),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const CircleAvatar(radius: 48, child: Icon(Icons.person, size: 56)),
            const SizedBox(height: 16),
            Text(
              _fullName ?? widget.user.fullName,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            Text(
              _email ?? widget.user.email,
              style: const TextStyle(color: Colors.grey),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Center(
              child: Chip(
                label: Text(_online ? 'Online (Supabase)' : 'Offline (Lokal)'),
              ),
            ),
            const SizedBox(height: 32),
            ListTile(
              leading: const Icon(Icons.badge),
              title: const Text('Role'),
              subtitle: Text(widget.user.roles.join(', ').toUpperCase()),
            ),
            ListTile(
              leading: const Icon(Icons.settings),
              title: const Text('Pengaturan'),
              onTap: () {
                // Navigasi detail diatur oleh pemanggil; placeholder pending M2.
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Pengaturan (segera hadir)')),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.logout, color: Colors.redAccent),
              title: const Text(
                'Keluar',
                style: TextStyle(color: Colors.redAccent),
              ),
              onTap: _logout,
            ),
          ],
        ),
      ),
    );
  }
}
