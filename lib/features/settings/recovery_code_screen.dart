import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:motocare/data/models/user_model.dart";
import "package:motocare/features/settings/device_recovery_screen.dart";
import "package:motocare/services/auth_service.dart";

/// Halaman manajemen Recovery Code untuk akun yang sedang login.
///
/// Alur:
/// 1. Tampilkan status recovery code akun saat ini (tersimpan / belum).
/// 2. Tombol "Buat Recovery Code Baru" → dialog verifikasi password.
/// 3. Generate kode baru (Random.secure), simpan hanya HASH bcrypt;
///    kode lama otomatis invalid.
/// 4. Tampilkan kode baru SATU KALI, dengan tombol salin + "Sudah Disimpan".
/// 5. Peringatan untuk menyimpan kode di tempat aman.
///
/// Tidak ada plaintext recovery code yang dibaca dari DB; hanya hash disimpan
/// (lihat AuthService).
class RecoveryCodeScreen extends StatefulWidget {
  final UserModel user;
  const RecoveryCodeScreen({super.key, required this.user});

  @override
  State<RecoveryCodeScreen> createState() => _RecoveryCodeScreenState();
}

class _RecoveryCodeScreenState extends State<RecoveryCodeScreen> {
  final AuthService _authService = AuthService();

  static const Color _navy = Color(0xFF1E3A8A);
  static const Color _blue = Color(0xFF3B82F6);
  static const Color _bg = Color(0xFFF8FAFC);
  static const Color _green = Color(0xFF16A34A);
  static const Color _red = Color(0xFFEF4444);
  static const Color _grey = Color(0xFF64748B);

  bool _hasCode = false;
  bool _loading = true;
  bool _rotating = false;
  bool _passwordDialogOpen = false;
  String? _newCode; // kode baru, hanya ditampilkan sekali
  bool _showNewCode = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _refreshStatus();
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _refreshStatus() async {
    try {
      final has = await _authService.hasRecoveryCode(widget.user.id!);
      if (mounted) setState(() => _hasCode = has);
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _startRotate() async {
    // Verifikasi password dulu sebelum generate kode baru.
    if (_passwordDialogOpen) return;
    _passwordDialogOpen = true;
    final password = await _showPasswordVerifyDialog();
    _passwordDialogOpen = false;
    if (!mounted) return; // jangan rebuild saat dialog masih menutup
    if (password == null) return; // batal

    setState(() {
      _rotating = true;
      _error = null;
      _showNewCode = false;
      _newCode = null;
    });

    try {
      final code = await _authService.rotateRecoveryCode(
        userId: widget.user.id!,
        password: password,
      );
      if (!mounted) return;
      setState(() {
        _newCode = code;
        _showNewCode = true;
        _hasCode = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst("Exception: ", ""));
    } finally {
      if (mounted) setState(() => _rotating = false);
    }
  }

  Future<String?> _showPasswordVerifyDialog() async {
    final controller = TextEditingController();
    final obscureNotifier = ValueNotifier<bool>(true);
    try {
      final result = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: const Text(
            "Verifikasi Password",
            style: TextStyle(color: _navy, fontWeight: FontWeight.bold),
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  "Masukkan password akun Anda untuk melanjutkan.",
                  textAlign: TextAlign.start,
                ),
                const SizedBox(height: 12),
                ValueListenableBuilder<bool>(
                  valueListenable: obscureNotifier,
                  builder: (ctx, obscure, _) {
                    return TextFormField(
                      controller: controller,
                      obscureText: obscure,
                      autofocus: true,
                      style: const TextStyle(color: _navy),
                      decoration: InputDecoration(
                        labelText: "Password",
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          icon: Icon(
                            obscure ? Icons.visibility : Icons.visibility_off,
                          ),
                          onPressed: () => obscureNotifier.value = !obscure,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, null),
              child: const Text("Batal"),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, controller.text),
              child: const Text("Lanjut"),
            ),
          ],
        ),
      );
      return result;
    } finally {
      obscureNotifier.dispose();
      controller.dispose();
    }
  }

  void _copyCode() {
    final code = _newCode;
    if (code == null) return;
    Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Recovery code disalin ke clipboard")),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _navy,
        foregroundColor: Colors.white,
        title: const Text("Recovery Code"),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Kartu status
                    _buildCard(
                      title: "Status Recovery Code",
                      icon: Icons.vpn_key,
                      iconColor: _blue,
                      children: [
                        _statusRow,
                        const SizedBox(height: 8),
                        Text(
                          _hasCode
                              ? "Recovery code untuk akun ini sudah tersedia. "
                                    "Anda bisa membuatnya baru kapan saja dari sini."
                              : "Belum ada recovery code untuk akun ini. "
                                    "Buat sekarang agar bisa memulihkan akses "
                                    "password bila lupa.",
                          style: const TextStyle(fontSize: 13, color: _grey),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: ElevatedButton.icon(
                            onPressed: _rotating || _showNewCode
                                ? null
                                : _startRotate,
                            icon: _rotating
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.history),
                            label: Text(
                              _rotating
                                  ? "Membuat kode baru..."
                                  : (_showNewCode
                                        ? "Selesai"
                                        : "Buat Recovery Code Baru"),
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
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF2F2),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: _red),
                            ),
                            child: Text(
                              _error!,
                              style: const TextStyle(color: _red, fontSize: 13),
                            ),
                          ),
                        ],
                      ],
                    ),

                    const SizedBox(height: 20),

                    // Tampilan kode baru (hanya setelah sukses rotasi)
                    if (_showNewCode && _newCode != null) _buildNewCodeCard,

                    const SizedBox(height: 20),

                    // Perangkat & recovery code per device
                    _buildPerDeviceCard,

                    const SizedBox(height: 20),

                    _buildCard(
                      title: "Informasi Keamanan",
                      icon: Icons.security,
                      iconColor: _grey,
                      children: [
                        _infoRow(
                          "Hash bcrypt di perangkat",
                          "Recovery code disimpan sebagai hash bcrypt di database "
                              "lokal Anda. Database tidak pernah menyimpan kode "
                              "asli.",
                        ),
                        _infoRow(
                          "Kode lama otomatis hangus",
                          "Setiap kali membuat recovery code baru, kode lama "
                              "tidak bisa lagi dipakai untuk pemulihan password.",
                        ),
                        _infoRow(
                          "Per akun",
                          "Setiap akun memiliki recovery code masing-masing. "
                              "Anda tidak bisa melihat atau mengubah kode akun "
                              "lain.",
                        ),
                      ],
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget get _statusRow {
    return Row(
      children: [
        CircleAvatar(
          backgroundColor: _hasCode
              ? _green.withValues(alpha: 0.12)
              : _grey.withValues(alpha: 0.12),
          child: Icon(
            _hasCode ? Icons.check_circle : Icons.remove_circle,
            color: _hasCode ? _green : _grey,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            _hasCode ? "Sudah tersedia" : "Belum tersedia",
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: _hasCode ? _green : _grey,
            ),
          ),
        ),
      ],
    );
  }

  Widget get _buildNewCodeCard {
    final code = _newCode!;
    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: _green.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: _green.withValues(alpha: 0.12),
                  child: const Icon(Icons.check_circle, color: _green),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    "Recovery Code Baru",
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: _navy,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            const Text(
              "Simpan kode ini. Kode hanya ditampilkan sekali.",
              style: TextStyle(
                fontSize: 12,
                fontStyle: FontStyle.italic,
                color: _red,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _green.withValues(alpha: 0.4)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SelectableText(
                    code,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 3,
                      color: _navy,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy, size: 20),
                    onPressed: _copyCode,
                    tooltip: "Salin",
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _copyCode,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _blue,
                      side: BorderSide(color: _blue.withValues(alpha: 0.5)),
                    ),
                    child: const Text("Salin"),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => setState(() => _showNewCode = false),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _green,
                      foregroundColor: Colors.white,
                    ),
                    child: const Text("Sudah Disimpan"),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget get _buildPerDeviceCard {
    return _buildCard(
      title: "Recovery Per Perangkat",
      icon: Icons.phone_android,
      iconColor: _blue,
      children: [
        const Text(
          "Selain recovery code akun, Anda juga bisa memulihkan akses "
          "via pemulihan perangkat yang terdaftar (Keystore + Biometrik).",
          style: TextStyle(fontSize: 13, color: _grey),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: OutlinedButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => DeviceRecoveryScreen(user: widget.user),
              ),
            ),
            icon: const Icon(Icons.settings_suggest),
            label: const Text("Kelola Perangkat"),
          ),
        ),
      ],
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
          const Icon(Icons.info_outline, size: 16, color: _grey),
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
}
