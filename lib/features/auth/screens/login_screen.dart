import "package:flutter/foundation.dart";
import "package:motocare/services/unified_auth_service.dart";
import "package:motocare/services/mode_service.dart";
import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:motocare/data/models/user_model.dart";
import "package:motocare/services/auth_service.dart";
import "package:motocare/features/auth/screens/register_screen.dart";
import "package:motocare/features/auth/screens/splash_screen.dart";
import "package:motocare/features/auth/screens/forgot_password_screen.dart";

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  final AuthService _authService = AuthService();
  final UnifiedAuthService _unifiedAuth = UnifiedAuthService.instance;
  final ModeService _modeService = ModeService.instance;

  bool _isLoading = false;
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    _seedAndCheckSession();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// Memeriksa sesi login yang masih aktif.
  ///
  /// Jika akun memiliki dua role (user dan owner), pengguna
  /// wajib diarahkan ke halaman pemilihan mode.
  Future<void> _seedAndCheckSession() async {
    try {
      if (kDebugMode) {
        await _authService.seedDefaultOwnerAndUser();
      }

      if (!mounted) return;

      final hasSession = await _modeService.hasActiveSession();

      if (!mounted) return;

      if (!hasSession) return;

      final result = await _unifiedAuth.restoreSession();

      if (!mounted) return;

      if (!result.success || result.user == null) {
        return;
      }

      final restoredUser = result.user!;

      // Arahkan selalu ke halaman pemilihan mode agar konsisten dengan konsep dua mode
      // serta aturan pemeriksaan hak akses Mode Owner.
      _navigateToCombinedSplash(restoredUser);
      return;
    } catch (e, s) {
      debugPrint('LOGIN: session restoration error: $e\n$s');
    }
  }

  /// Mengarahkan pengguna ke halaman gabungan Splash Screen
  /// dan pemilihan mode.
  void _navigateToCombinedSplash(UserModel user) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => SplashScreen(pendingUser: user)),
    );
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final result = await _unifiedAuth.login(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );

      if (!mounted) return;

      if (result.success && result.user != null) {
        final user = result.user!;

        ScaffoldMessenger.of(context).clearSnackBars();

        // Simpan sesi login.
        await _modeService.saveLoginSession(user);

        if (!mounted) return;

        final newCode = user.recoveryCode;

        if (newCode != null && newCode.isNotEmpty && !newCode.startsWith(r'$2')) {
          await _showNewRecoveryCodeDialog(newCode);

          if (!mounted) return;
        }

        // Setelah login berhasil, tampilkan pilihan mode sesuai hak akses akun.
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => SplashScreen(pendingUser: user)),
          (route) => false,
        );
      } else {
        ScaffoldMessenger.of(context).clearSnackBars();

        final msg = result.message ?? "Login gagal.";

        if (msg.contains("belum memiliki akun")) {
          final bottomInset = MediaQuery.of(context).viewPadding.bottom;

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              margin: EdgeInsets.only(
                left: 16,
                right: 16,
                bottom: bottomInset + 16,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              content: Text(msg),
              backgroundColor: Colors.orange.shade800,
              duration: const Duration(seconds: 4),
              action: SnackBarAction(
                label: "Daftar Sekarang",
                textColor: Colors.white,
                onPressed: () {
                  ScaffoldMessenger.of(context).clearSnackBars();

                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const RegisterScreen()),
                  );
                },
              ),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(msg),
              backgroundColor: Colors.redAccent,
              duration: const Duration(seconds: 3),
            ),
          );
        }
      }
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).clearSnackBars();

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text("Error: $e")));
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _goToForgotPassword() {
    ScaffoldMessenger.of(context).clearSnackBars();

    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ForgotPasswordScreen()),
    );
  }

  /// Dialog recovery code untuk akun yang baru memperoleh kode pemulihan.
  Future<void> _showNewRecoveryCodeDialog(String recoveryCode) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text("Recovery Code Baru"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "Akun Anda belum memiliki kode pemulihan. "
              "Kode baru telah dibuat. "
              "PENTING: Simpan kode ini untuk reset password "
              "jika Anda lupa:",
            ),
            const SizedBox(height: 16),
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
                    recoveryCode,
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
                      Clipboard.setData(ClipboardData(text: recoveryCode));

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
            const SizedBox(height: 16),
            const Text(
              "Kode hanya ditampilkan sekali. "
              "Catat atau screenshot di tempat aman.",
              style: TextStyle(
                fontSize: 12,
                fontStyle: FontStyle.italic,
                color: Colors.redAccent,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text("Saya Sudah Simpan"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    Icons.motorcycle,
                    size: 80,
                    color: Color(0xFF1E3A8A),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    "MotoCare",
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E3A8A),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    "Perawatan & Manajemen Bengkel",
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: Colors.grey),
                  ),
                  const SizedBox(height: 32),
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

                      if (trimmed.isEmpty) {
                        return "Masukkan email";
                      }

                      final emailRegex = RegExp(
                        r'^[\w\-\.]+@([\w\-]+\.)+[\w\-]{2,}$',
                      );

                      if (!emailRegex.hasMatch(trimmed)) {
                        return "Format email tidak valid";
                      }

                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _passwordController,
                    style: const TextStyle(color: Color(0xFF1E293B)),
                    decoration: InputDecoration(
                      labelText: "Password",
                      prefixIcon: const Icon(Icons.lock),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility
                              : Icons.visibility_off,
                        ),
                        onPressed: () {
                          setState(() {
                            _obscurePassword = !_obscurePassword;
                          });
                        },
                      ),
                    ),
                    obscureText: _obscurePassword,
                    validator: (val) => val == null || val.length < 6
                        ? "Password minimal 6 karakter"
                        : null,
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: _isLoading ? null : _login,
                    child: _isLoading
                        ? const CircularProgressIndicator(color: Colors.white)
                        : const Text("Login", style: TextStyle(fontSize: 16)),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _goToForgotPassword,
                    child: const Text("Lupa Password?"),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text("Belum punya akun? "),
                      TextButton(
                        onPressed: () {
                          ScaffoldMessenger.of(context).clearSnackBars();

                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const RegisterScreen(),
                            ),
                          );
                        },
                        child: const Text("Daftar"),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  // Kredensial demo tidak ditampilkan kepada pengguna.
                  // Akun demo tetap tersedia melalui AuthService
                  // untuk keperluan development.
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
