import 'package:flutter/material.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/features/auth/screens/login_screen.dart';
import 'package:motocare/services/backup_service.dart';
import 'package:motocare/services/restore_service.dart';

/// Halaman permanen Cadangkan & Pulihkan Data untuk User dan Owner.
/// Semua proses berjalan lokal/offline, tidak menggunakan cloud atau backend.
class BackupRestoreScreen extends StatefulWidget {
  final UserModel user;
  const BackupRestoreScreen({super.key, required this.user});

  @override
  State<BackupRestoreScreen> createState() => _BackupRestoreScreenState();
}

class _BackupRestoreScreenState extends State<BackupRestoreScreen> {
  final BackupService _backupService = BackupService.instance;
  final RestoreService _restoreService = RestoreService.instance;

  bool _isBackingUp = false;
  bool _isRestoring = false;
  String _backupMessage = '';
  String _restoreMessage = '';
  Color _messageColor = Colors.green;

  static const Color _navy = Color(0xFF1E3A8A);
  static const Color _blue = Color(0xFF3B82F6);
  static const Color _bg = Color(0xFFF8FAFC);
  static const Color _green = Color(0xFF16A34A);
  static const Color _red = Color(0xFFEF4444);
  static const Color _grey = Color(0xFF64748B);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _navy,
        foregroundColor: Colors.white,
        title: const Text('Cadangkan & Pulihkan Data'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Cadangkan & Pulihkan Data',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: _navy,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Simpan dan kembalikan data aplikasi secara lokal. '
              'Tanpa server, tanpa cloud.',
              style: TextStyle(fontSize: 14, color: _grey),
            ),
            const SizedBox(height: 24),

            // Bagian A: Backup Data
            _buildCard(
              title: 'Backup Data',
              icon: Icons.backup,
              iconColor: _blue,
              children: [
                const Text(
                  'Buat cadangan ZIP yang berisi database dan laporan PDF '
                  'semua akun pengguna.',
                  style: TextStyle(fontSize: 13, color: _grey),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed: _isBackingUp ? null : _handleBackup,
                    icon: _isBackingUp
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.backup),
                    label: Text(
                      _isBackingUp
                          ? 'Membuat cadangan...'
                          : 'Buat Cadangan ZIP',
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _blue,
                      foregroundColor: Colors.white,
                      textStyle: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
                if (_backupMessage.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _messageColor == _green
                          ? const Color(0xFFECFDF5)
                          : const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _messageColor == _green ? _green : _red,
                      ),
                    ),
                    child: Text(
                      _backupMessage,
                      style: TextStyle(color: _messageColor, fontSize: 13),
                    ),
                  ),
                ],
              ],
            ),

            const SizedBox(height: 20),

            // Bagian B: Restore Data
            _buildCard(
              title: 'Restore Data',
              icon: Icons.restore,
              iconColor: _green,
              children: [
                const Text(
                  'Pilih file ZIP backup yang ingin dipulihkan. '
                  'Semua data lokal akan diganti dan sesi login dihapus.',
                  style: TextStyle(fontSize: 13, color: _grey),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed: _isRestoring ? null : _handleRestore,
                    icon: _isRestoring
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.restore),
                    label: Text(
                      _isRestoring
                          ? 'Memulihkan...'
                          : 'Pilih File ZIP & Pulihkan',
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _green,
                      foregroundColor: Colors.white,
                      textStyle: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
                if (_restoreMessage.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _messageColor == _green
                          ? const Color(0xFFECFDF5)
                          : const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _messageColor == _green ? _green : _red,
                      ),
                    ),
                    child: Text(
                      _restoreMessage,
                      style: TextStyle(color: _messageColor, fontSize: 13),
                    ),
                  ),
                ],
              ],
            ),

            const SizedBox(height: 20),

            // Bagian C: Informasi tambahan
            _buildCard(
              title: 'Informasi Penting',
              icon: Icons.info_outline,
              iconColor: _grey,
              children: [
                _infoRow(
                  'Aman secara lokal',
                  'Backup dan restore dilakukan hanya di perangkat Anda. '
                      'Tidak ada data yang dikirim ke server.',
                ),
                _infoRow(
                  'Database versi 8',
                  'Backup hanya menerima database dengan versi 8 atau lebih lama. '
                      'Versi yang lebih baru akan ditolak.',
                ),
                _infoRow(
                  'Safety backup',
                  'Sebelum restore mengganti data, cadangan aman dibuat di folder '
                      'temporary sehingga data lama dapat dikembalikan jika gagal.',
                ),
                _infoRow(
                  'Sesi login dihapus',
                  'Setelah restore berhasil, Anda akan kembali ke layar login.',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCard({
    required String title,
    required IconData icon,
    required Color iconColor,
    required List<Widget> children,
  }) {
    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: iconColor.withValues(alpha: 0.12),
                  child: Icon(icon, color: iconColor),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: _navy,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _infoRow(String title, String detail) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.check_circle_outline, size: 16, color: _green),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _navy,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: const TextStyle(fontSize: 12, color: _grey),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleBackup() async {
    setState(() {
      _isBackingUp = true;
      _backupMessage = '';
    });

    try {
      debugPrint('[BackupRestore] Backup dimulai...');
      final result = await _backupService.createBackup(
        onProgress: (msg) => debugPrint('[Backup] $msg'),
      );
      debugPrint('[BackupRestore] Backup sukses: ${result.zipPath}');

      setState(() {
        _isBackingUp = false;
        _backupMessage = 'Backup sukses disimpan di: ${result.zipPath}';
        _messageColor = _green;
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Backup sukses: ${result.zipPath}')),
      );
    } catch (e) {
      debugPrint('[BackupRestore] Backup gagal: $e');
      setState(() {
        _isBackingUp = false;
        _backupMessage = 'Backup gagal: $e';
        _messageColor = _red;
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Backup gagal: $e')));
    }
  }

  Future<void> _handleRestore() async {
    final zip = await _restoreService.pickBackupFile();
    if (zip == null) return;
    if (!mounted) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        title: const Text(
          'Konfirmasi Restore',
          style: TextStyle(color: _navy, fontWeight: FontWeight.bold),
        ),
        content: const Text(
          'Semua data lokal akan diganti dari backup. '
          'Sesi login akan dihapus dan Anda harus login kembali. Lanjutkan?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() {
      _isRestoring = true;
      _restoreMessage = '';
    });

    try {
      debugPrint('[BackupRestore] Restore dimulai...');
      final result = await _restoreService.restoreFromZip(zip);
      debugPrint('[BackupRestore] Restore result: ${result.success}');
      debugPrint('[BackupRestore] Restore message: ${result.message}');

      setState(() {
        _isRestoring = false;
        _restoreMessage = result.message;
        _messageColor = result.success ? _green : _red;
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          duration: const Duration(seconds: 6),
        ),
      );

      if (result.success && mounted) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
        );
      }
    } catch (e) {
      debugPrint('[BackupRestore] Restore error: $e');
      setState(() {
        _isRestoring = false;
        _restoreMessage = 'Restore gagal: $e';
        _messageColor = _red;
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Restore gagal: $e')));
    }
  }
}
