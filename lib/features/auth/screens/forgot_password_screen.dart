import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:motocare/data/database/database_helper.dart";
import "package:motocare/features/auth/screens/register_screen.dart";
import "package:motocare/services/auth_service.dart";
import "package:motocare/services/device_identity_service.dart";

/// Halaman pemulihan password (Lupa Password).
///
/// Mendukung dua mode pemulihan:
/// 1. Recovery Code Akun (Legacy / Global): Email + Recovery Code akun.
/// 2. Recovery Code Perangkat: Email + Recovery Code khusus perangkat ini.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _recoveryCodeController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final AuthService _authService = AuthService();

  bool _isDeviceMode = false; // false = Akun, true = Perangkat
  bool _isLoading = false;
  bool _obscureNewPassword = true;
  bool _obscureConfirmPassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _recoveryCodeController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _resetPassword() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    try {
      String newRecoveryCode;

      if (_isDeviceMode) {
        // Mode Perangkat: validasi email + perangkat terdaftar, lalu ambil
        // alias + deviceId + encrypted_recovery_secret dari SQLite (persisten
        // setelah aplikasi ditutup/dibuka), bukan dari state sementara.
        final email = _emailController.text.trim();
        final userId = await _authService.findUserIdByEmail(email);
        if (userId == null) {
          throw Exception("Email tidak terdaftar di perangkat ini.");
        }

        final db = await DatabaseHelper.instance.database;
        final deviceRows = await db.query(
          "user_devices",
          columns: ["keystore_alias", "encrypted_recovery_secret"],
          where: "user_id = ? AND is_revoked = 0",
          whereArgs: [userId],
        );
        if (deviceRows.isEmpty) {
          throw Exception("Perangkat tidak terdaftar atau sudah dicabut.");
        }

        final alias = deviceRows.first["keystore_alias"] as String;
        final encryptedRecoverySecret =
            deviceRows.first["encrypted_recovery_secret"] as String;
        final identity = await DeviceIdentityService.create();
        final deviceId = identity.deviceId;

        newRecoveryCode = await _authService.resetPasswordWithDeviceRecovery(
          email: email,
          alias: alias,
          deviceId: deviceId,
          deviceRecoveryCode: _recoveryCodeController.text.trim(),
          encryptedRecoverySecret: encryptedRecoverySecret,
          newPassword: _newPasswordController.text.trim(),
        );
      } else {
        // Mode Akun (Legacy)
        newRecoveryCode = await _authService.resetPassword(
          email: _emailController.text.trim(),
          recoveryCode: _recoveryCodeController.text.trim(),
          newPassword: _newPasswordController.text.trim(),
        );
      }

      if (mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            title: const Text("Password Berhasil Diubah"),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Password Anda telah diperbarui. Silakan login menggunakan "
                    "password baru.",
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _isDeviceMode ? "Recovery Code PERANGKAT baru Anda:" : "Kode pemulihan lama sudah tidak berlaku. Recovery code BARU Anda:",
                    style: const TextStyle(
                      fontSize: 12,
                      color: Colors.redAccent,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.blue.shade200),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SelectableText(
                          newRecoveryCode,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 2,
                            color: Color(0xFF1E3A8A),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.copy, size: 20),
                          onPressed: () {
                            Clipboard.setData(
                              ClipboardData(text: newRecoveryCode),
                            );
                            if (ctx.mounted) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                const SnackBar(
                                  content: Text("Kode disalin ke clipboard"),
                                  duration: Duration(seconds: 1),
                                ),
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    "SIMPAN kode ini di tempat aman. Kode hanya ditampilkan sekali.",
                    style: TextStyle(
                      fontSize: 12,
                      fontStyle: FontStyle.italic,
                      color: Colors.redAccent,
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  Navigator.of(context).pop();
                },
                child: const Text("OK, Login Sekarang"),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceFirst("Exception: ", "")),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _goToRegister() {
    ScaffoldMessenger.of(context).clearSnackBars();
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const RegisterScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Lupa Password?")),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    Icons.lock_reset,
                    size: 64,
                    color: Color(0xFF1E3A8A),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    "Pemulihan Password",
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E3A8A),
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _isDeviceMode
                        ? "Masukkan email akun dan Recovery Code khusus perangkat ini."
                        : "Masukkan email akun dan Recovery Code akun Anda.",
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 14, color: Colors.grey),
                  ),
                  const SizedBox(height: 16),
                  // Toggle Mode
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment<bool>(
                        value: false,
                        label: Text("Recovery Akun"),
                        icon: Icon(Icons.account_circle),
                      ),
                      ButtonSegment<bool>(
                        value: true,
                        label: Text("Recovery Perangkat"),
                        icon: Icon(Icons.phone_android),
                      ),
                    ],
                    selected: {_isDeviceMode},
                    onSelectionChanged: (set) {
                      setState(() => _isDeviceMode = set.first);
                    },
                  ),
                  const SizedBox(height: 24),
                  TextFormField(
                    controller: _emailController,
                    style: const TextStyle(color: Color(0xFF1E293B)),
                    decoration: const InputDecoration(
                      labelText: "Email",
                      prefixIcon: Icon(Icons.email),
                    ),
                    keyboardType: TextInputType.emailAddress,
                    validator: (val) {
                      final trimmed = val?.trim() ?? '';
                      if (trimmed.isEmpty) return "Masukkan email";
                      final emailRegex = RegExp(
                        r'^[\w\-\.\+]+@([\w\-]+\.)+[\w\-]{2,}$',
                      );
                      if (!emailRegex.hasMatch(trimmed)) {
                        return "Format email tidak valid";
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _recoveryCodeController,
                    style: const TextStyle(color: Color(0xFF1E293B)),
                    textCapitalization: TextCapitalization.characters,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'[A-Za-z0-9\-]'),
                      ),
                    ],
                    decoration: InputDecoration(
                      labelText: _isDeviceMode
                          ? "Recovery Code Perangkat"
                          : "Kode Pemulihan (Recovery Code)",
                      hintText: "Contoh: A3K9M7P2",
                      prefixIcon: const Icon(Icons.vpn_key),
                    ),
                    validator: (val) {
                      final cleaned = (val ?? '')
                          .replaceAll(RegExp(r'[\s\-]'), '')
                          .trim();
                      if (cleaned.isEmpty) {
                        return "Masukkan kode pemulihan";
                      }
                      if (cleaned.length < 6) {
                        return "Kode pemulihan minimal 6 karakter";
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _newPasswordController,
                    style: const TextStyle(color: Color(0xFF1E293B)),
                    decoration: InputDecoration(
                      labelText: "Password Baru",
                      prefixIcon: const Icon(Icons.lock),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscureNewPassword
                              ? Icons.visibility
                              : Icons.visibility_off,
                        ),
                        onPressed: () => setState(
                          () => _obscureNewPassword = !_obscureNewPassword,
                        ),
                      ),
                    ),
                    obscureText: _obscureNewPassword,
                    validator: (val) => val == null || val.length < 6
                        ? "Password minimal 6 karakter"
                        : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _confirmPasswordController,
                    style: const TextStyle(color: Color(0xFF1E293B)),
                    decoration: InputDecoration(
                      labelText: "Konfirmasi Password Baru",
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscureConfirmPassword
                              ? Icons.visibility
                              : Icons.visibility_off,
                        ),
                        onPressed: () => setState(
                          () => _obscureConfirmPassword =
                              !_obscureConfirmPassword,
                        ),
                      ),
                    ),
                    obscureText: _obscureConfirmPassword,
                    validator: (val) => val != _newPasswordController.text
                        ? "Password tidak sama"
                        : null,
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: _isLoading ? null : _resetPassword,
                    child: _isLoading
                        ? const CircularProgressIndicator(color: Colors.white)
                        : const Text(
                            "Ubah Password",
                            style: TextStyle(fontSize: 16),
                          ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text("Belum punya akun? "),
                      TextButton(
                        onPressed: _goToRegister,
                        child: const Text("Daftar Sekarang"),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
