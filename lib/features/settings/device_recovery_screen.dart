import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:motocare/data/database/database_helper.dart";
import "package:motocare/data/models/user_model.dart";
import "package:motocare/services/auth_service.dart";
import "package:motocare/services/device_auth_service.dart";
import "package:motocare/services/device_identity_service.dart";

/// Halaman Pemulihan Perangkat (device recovery).
///
/// Alur utama:
/// 1. Baca/generate identitas perangkat (device_id, fingerprint) via
///    [DeviceIdentityService] dan daftar alias kunci di Android Keystore.
/// 2. Tombol "Daftarkan Perangkat Ini" → generate Keystore RSA-2048 +
///    BiometricPrompt → simpan ciphertext + alias di user_devices.
/// 3. Tombol "Buat Recovery Code" → AuthService.generateDeviceRecoveryCode
///    (kode ASLI sekali tampil di dialog; DB hanya menyimpan hash bcrypt).
/// 4. Tombol "Pulihkan Akses" → authenticateDecrypt → kalau biometrik/Keystore
///    valid, jatuhkan sesi / reset form pemulihan (skenario: perangkat hilang
///    ditangani dengan mencabut perangkat lama, bukan halaman ini).
/// 5. Tombol "Cabut Perangkat" → revokeDevice + update is_revoked = 1 di SQLite.
class DeviceRecoveryScreen extends StatefulWidget {
  final UserModel user;
  const DeviceRecoveryScreen({super.key, required this.user});

  @override
  State<DeviceRecoveryScreen> createState() => _DeviceRecoveryScreenState();
}

class _DeviceRecoveryScreenState extends State<DeviceRecoveryScreen> {
  final AuthService _authService = AuthService();
  final DeviceAuthService _deviceAuth = DeviceAuthService();
  DeviceIdentityService? _identity;

  static const Color _navy = Color(0xFF1E3A8A);
  static const Color _blue = Color(0xFF3B82F6);
  static const Color _bg = Color(0xFFF8FAFC);
  static const Color _green = Color(0xFF16A34A);
  static const Color _red = Color(0xFFEF4444);
  static const Color _grey = Color(0xFF64748B);

  bool _loading = true;
  bool _busy = false;
  String? _error;

  String? _deviceId;
  String? _alias;
  bool _keyAvailable = false;
  bool _deviceRegistered = false;
  bool _secretMissing = false;
  bool _hasRecoveryCode = false;
  bool _biometricSupported = false;
  String? _keystoreBacked;

  String? _newCode;
  bool _showNewCode = false;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  /// Tampilkan notifikasi singkat (3 detik), menggantikan notifikasi
  /// sebelumnya (tidak menumpuk) dan mengambang agar tidak menutupi
  /// tombol/informasi.
  void _notify(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    final bottomInset = MediaQuery.of(context).viewPadding.bottom;
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 3),
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.only(left: 16, right: 16, bottom: bottomInset + 16),
        content: Text(message),
      ),
    );
  }

  /// Sembunyikan notifikasi aktif sebelum navigasi agar tidak terbawa ke
  /// halaman baru (ScaffoldMessenger aplikasi dibagi lintas halaman).
  void _dismissSnackBars() {
    ScaffoldMessenger.of(context).clearSnackBars();
  }

  Future<void> _bootstrap() async {
    try {
      _identity = await DeviceIdentityService.create();
      final deviceId = _identity!.deviceId;
      final alias = "motocare_device_${widget.user.id!}_${_identity!.deviceId}";

      // Menampilkan status loading bila pemeriksaan Keystore belum selesai
      // (mencegah "Tidak tersedia" yang salah sebelum hasil async masuk).
      if (mounted) {
        setState(() {
          _keyAvailable = false;
          _deviceRegistered = false;
        });
      }

      final keyStatus = await _deviceAuth.checkDeviceKey(alias: alias);

      bool biometricSupported = false;
      try {
        biometricSupported = await _deviceAuth.checkBiometricSupport();
      } catch (_) {}

      final db = await DatabaseHelper.instance.database;
      final rows = await db.query(
        "user_devices",
        where: "user_id = ? AND keystore_alias = ?",
        whereArgs: [widget.user.id!, alias],
      );
      final registered = rows.isNotEmpty;
      final hasCode = registered && rows.first["recovery_code_hash"] != null;
      final secretMissing =
          registered &&
          (rows.first["encrypted_recovery_secret"] as String?) == null;

      if (!mounted) return;
      setState(() {
        _deviceId = deviceId;
        _alias = alias;
        // KeyStatus: containsAlias saja belum tentu bisa dipakai. keyUsable
        // menandakan private key benar-benar dapat diambil dari Keystore.
        _keyAvailable = keyStatus.keyUsable && registered;
        _deviceRegistered = registered && !secretMissing;
        _hasRecoveryCode = hasCode;
        _biometricSupported = biometricSupported;
        _keystoreBacked = keyStatus.hardwareBacked
            ? (keyStatus.keyUsable ? "available" : "partial")
            : null;
        _loading = false;
        _secretMissing = secretMissing;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = _friendlyError(e);
        });
      }
    }
  }

  Future<void> _registerDevice() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final result = await _deviceAuth.registerDevice(
        userId: widget.user.id!,
        deviceName: "Perangkat MotoCare",
        deviceId: _deviceId!,
      );
      final encrypted = result["encrypted_recovery_secret"] as String?;
      if (encrypted == null) {
        throw Exception("Gagal membuat kunci perangkat.");
      }

      // Rekonsiliasi: hanya insert bila record belum ada. Jika record sudah
      // ada (mis. DB tertunda), perbarui ciphertext agar konsisten dengan
      // kunci Keystore — tanpa membuat record duplikat atau menghapus data.
      final db = await DatabaseHelper.instance.database;
      final existing = await db.query(
        "user_devices",
        where: "user_id = ? AND keystore_alias = ?",
        whereArgs: [widget.user.id!, _alias!],
      );
      if (existing.isEmpty) {
        await db.insert("user_devices", {
          "user_id": widget.user.id!,
          "device_name": "Perangkat MotoCare",
          "device_fingerprint": _identity!.fingerprint(),
          "keystore_alias": _alias!,
          "encrypted_recovery_secret": encrypted,
          "created_at": DateTime.now().toIso8601String(),
          "is_revoked": 0,
        });
      } else {
        await db.update(
          "user_devices",
          {"encrypted_recovery_secret": encrypted, "is_revoked": 0},
          where: "user_id = ? AND keystore_alias = ?",
          whereArgs: [widget.user.id!, _alias!],
        );
      }

      _keystoreBacked = result["keystore_backed"] as String?;

      if (mounted) {
        setState(() {
          _deviceRegistered = true;
          _keyAvailable = true;
        });
        _dismissSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            duration: Duration(seconds: 3),
            behavior: SnackBarBehavior.floating,
            content: Text(
              "Perangkat berhasil didaftarkan. Buat Recovery Code sekarang.",
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = _friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _generateRecoveryCode() async {
    if (_busy || _alias == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final code = await _authService.generateDeviceRecoveryCode(
        userId: widget.user.id!,
        alias: _alias!,
      );
      if (mounted) {
        setState(() {
          _newCode = code;
          _showNewCode = true;
          _hasRecoveryCode = true;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = _friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rotateRecoveryCode() async {
    if (_busy || _alias == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final code = await _authService.rotateDeviceRecoveryCode(
        userId: widget.user.id!,
        alias: _alias!,
      );
      if (mounted) {
        setState(() {
          _newCode = code;
          _showNewCode = true;
          _hasRecoveryCode = true;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = _friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revokeDevice() async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Cabut Perangkat?"),
        content: const Text(
          "Kunci perangkat di Android Keystore akan dihapus dan perangkat "
          "ditandai dicabut. Recovery code perangkat ini tidak bisa lagi "
          "dipakai.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("Batal"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: _red),
            child: const Text("Cabut"),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await _deviceAuth.revokeDevice(alias: _alias!);
      final db = await DatabaseHelper.instance.database;
      await db.update(
        "user_devices",
        {"is_revoked": 1},
        where: "user_id = ? AND keystore_alias = ?",
        whereArgs: [widget.user.id!, _alias!],
      );
      if (mounted) {
        setState(() {
          _deviceRegistered = false;
          _keyAvailable = false;
          _hasRecoveryCode = false;
        });
        _notify("Perangkat dicabut.");
      }
    } catch (e) {
      if (mounted) setState(() => _error = _friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _authenticate() async {
    if (_busy || !_deviceRegistered) return;

    // Sebelum dekripsi, pastikan data record ada. Self-test key tidak
    // dipanggil di sini agar hanya satu BiometricPrompt muncul.
    final row = await DatabaseHelper.instance.database;
    final rows = await row.query(
      "user_devices",
      columns: ["encrypted_recovery_secret"],
      where: "user_id = ? AND keystore_alias = ?",
      whereArgs: [widget.user.id!, _alias!],
    );
    if (rows.isEmpty) return;
    final encrypted = rows.first["encrypted_recovery_secret"] as String;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final result = await _deviceAuth.authenticateDecrypt(
        userId: widget.user.id!,
        deviceId: _deviceId!,
        alias: _alias!,
        encryptedRecoverySecret: encrypted,
      );
      if (mounted) {
        _notify("Perangkat terverifikasi (nonce: ${result["nonce"] ?? "ok"}).");
      }
    } catch (e) {
      if (mounted) setState(() => _error = _friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _copyCode() {
    final code = _newCode;
    if (code == null) return;
    Clipboard.setData(ClipboardData(text: code));
    _notify("Recovery code disalin ke clipboard");
  }

  String _keystoreBackedLabel() {
    switch (_keystoreBacked) {
      case "strongbox":
        return "Tersedia (StrongBox — hardware aman)";
      case "tee":
        return "Tersedia (TEE — hardware aman)";
      case "software":
        return "Tersedia (software-backed — emulator)";
      default:
        return "Tersedia";
    }
  }

  String _friendlyError(Object e) {
    if (e is DeviceAuthException) {
      switch (e.code) {
        case "device_already_registered":
          return "Perangkat ini sudah terdaftar di Keystore. Gunakan tombol "
              "'Pulihkan Akses' atau buat Recovery Code.";
        case "user_cancelled":
          return "Autentikasi dibatalkan pengguna.";
        case "auth_failed":
          return "Autentikasi gagal. Gunakan recovery code Anda.";
        case "key_invalidated":
          return "Kunci perangkat terinvalidasi permanen (penguncian layar/biometrik diubah). "
              "Gunakan recovery code untuk memulihkan.";
        case "key_auth_not_authorized":
          return "Kunci perangkat belum diotorisasi untuk PIN/kredensial layar. "
              "Daftarkan ulang perangkat atau gunakan recovery code.";
        case "user_not_authenticated":
          return "Autentikasi pengguna diperlukan.";
        case "device_key_not_found":
          return "Kunci perangkat tidak ditemukan. Daftarkan ulang perangkat.";
        case "keystore_error":
          return "Android Keystore gagal diproses. Coba lagi, atau gunakan "
              "Recovery Code untuk memulihkan.";
        default:
          return e.message;
      }
    }
    return e.toString().replaceFirst("Exception: ", "");
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _navy,
        foregroundColor: Colors.white,
        title: const Text("Pemulihan Perangkat"),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            _dismissSnackBars();
            Navigator.pop(context);
          },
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
                    _buildCard(
                      title: "Perangkat Ini",
                      icon: Icons.phone_android,
                      iconColor: _blue,
                      children: [
                        _infoRow("ID Perangkat", _deviceId ?? "-"),
                        const Divider(height: 1),
                        _infoRow(
                          "Kunci Keystore",
                          _keyAvailable
                              ? _keystoreBackedLabel()
                              : "Tidak tersedia",
                          color: _keyAvailable ? _green : _red,
                        ),
                        const Divider(height: 1),
                        _infoRow(
                          "Autentikasi Perangkat",
                          _biometricSupported
                              ? "Tersedia (PIN/sidik jari)"
                              : "Belum tersedia",
                          color: _biometricSupported ? _green : _red,
                        ),
                        const Divider(height: 1),
                        _infoRow(
                          "Recovery Code",
                          _hasRecoveryCode ? "Tersedia" : "Belum ada",
                          color: _hasRecoveryCode ? _green : _grey,
                        ),
                        const SizedBox(height: 16),
                        if (!_deviceRegistered)
                          _primaryButton(
                            label: _busy
                                ? "Memproses..."
                                : "Daftarkan Perangkat Ini",
                            icon: Icons.add_circle_outline,
                            onTap: _busy ? null : _registerDevice,
                          ),
                        if (_deviceRegistered) ...[
                          Row(
                            children: [
                              Expanded(
                                child: _primaryButton(
                                  label: "Pulihkan Akses",
                                  icon: Icons.fingerprint,
                                  // Fitur dekripsi private key WAJIB
                                  // autentikasi biometrik. Kalau sensor
                                  // belum terdaftar, jalankan tombolnya
                                  // tapi biarkan _authenticate() menunjukkan
                                  // pesan yang jelas (bukan crash).
                                  onTap: _busy ? null : _authenticate,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _outlineButton(
                                  label: "Cabut Perangkat",
                                  icon: Icons.cancel,
                                  color: _red,
                                  onTap: _busy ? null : _revokeDevice,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          _primaryButton(
                            label: _hasRecoveryCode
                                ? "Buat Recovery Code Baru"
                                : "Buat Recovery Code",
                            icon: Icons.vpn_key,
                            onTap: _busy
                                ? null
                                : (_hasRecoveryCode
                                      ? _rotateRecoveryCode
                                      : _generateRecoveryCode),
                          ),
                        ],
                        if (_secretMissing) ...[
                          const SizedBox(height: 12),
                          _errorBox(
                            "Record perangkat ditemukan di database lokal, tetapi kunci enkripsi tidak tersedia. Silakan daftarkan ulang perangkat ini.",
                          ),
                        ],
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          _errorBox(_error!),
                        ],
                      ],
                    ),
                    if (_showNewCode && _newCode != null) ...[
                      const SizedBox(height: 20),
                      _buildNewCodeCard(),
                    ],
                    const SizedBox(height: 20),
                    _buildCard(
                      title: "Informasi Keamanan",
                      icon: Icons.security,
                      iconColor: _grey,
                      children: [
                        _infoRow(
                          "Kunci di Keystore",
                          "Private key RSA-2048 tinggal di Android Keystore "
                              "dan tidak pernah diekspor. Dekripsi hanya bisa "
                              "dilakukan lewat BiometricPrompt + CryptoObject.",
                        ),
                        _infoRow(
                          "Recovery Code per Perangkat",
                          "Setiap perangkat memiliki recovery code berbeda. "
                              "Hanya hash bcrypt yang disimpan; kode asli "
                              "ditampilkan sekali.",
                        ),
                        _infoRow(
                          "Perangkat Hilang",
                          "Cabut perangkat lama dari perangkat baru (atau "
                              "lewat Settings), lalu daftarkan perangkat baru "
                              "dan buat recovery code baru.",
                        ),
                      ],
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildNewCodeCard() {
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
                    "Recovery Code Perangkat Baru",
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
                  child: _outlineButton(
                    label: "Salin",
                    icon: Icons.copy,
                    color: _blue,
                    onTap: _copyCode,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _primaryButton(
                    label: "Sudah Disimpan",
                    icon: Icons.check,
                    color: _green,
                    onTap: () => setState(() => _showNewCode = false),
                  ),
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

  Widget _infoRow(String label, String value, {Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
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
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: color ?? Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _primaryButton({
    required String label,
    required IconData icon,
    Color color = _blue,
    VoidCallback? onTap,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: ElevatedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 18),
        label: Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
      ),
    );
  }

  Widget _outlineButton({
    required String label,
    required IconData icon,
    Color color = _blue,
    VoidCallback? onTap,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 18),
        label: Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          side: BorderSide(color: color.withValues(alpha: 0.5)),
        ),
      ),
    );
  }

  Widget _errorBox(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _red),
      ),
      child: Text(message, style: const TextStyle(color: _red, fontSize: 13)),
    );
  }
}
