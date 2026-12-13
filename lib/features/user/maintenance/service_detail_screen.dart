import "package:flutter/material.dart";
import "package:motocare/data/models/user_model.dart";
import "package:motocare/data/models/maintenance_record_model.dart";
import "package:motocare/data/repositories/maintenance_repository.dart";
import "package:motocare/core/constants/service_types.dart";
import "package:motocare/utils/formatters.dart";
import "package:motocare/features/user/maintenance/add_edit_service_screen.dart";

/// Halaman detail servis (read-only).
///
/// 1. Menampilkan informasi lengkap catatan servis.
/// 2. Tombol "Edit" → membuka form edit (AddEditServiceScreen).
/// 3. Tombol "Hapus" → dialog konfirmasi, lalu hapus dari SQLite.
/// 4. Tidak ada aksi edit/hapus yang terjadi hanya karena halaman dibuka —
///    semua aksi lewat tombol eksplisit.
class ServiceDetailScreen extends StatefulWidget {
  final UserModel user;
  final MaintenanceRecord record;

  const ServiceDetailScreen({
    super.key,
    required this.user,
    required this.record,
  });

  @override
  State<ServiceDetailScreen> createState() => _ServiceDetailScreenState();
}

class _ServiceDetailScreenState extends State<ServiceDetailScreen> {
  static const Color _navy = Color(0xFF1E3A8A);
  static const Color _blue = Color(0xFF3B82F6);
  static const Color _bg = Color(0xFFF8FAFC);
  static const Color _red = Color(0xFFEF4444);
  static const Color _grey = Color(0xFF64748B);

  final MaintenanceRepository _repo = MaintenanceRepository();

  late MaintenanceRecord _record;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _record = widget.record;
  }

  Future<void> _edit() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final changed = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) =>
              AddEditServiceScreen(user: widget.user, record: _record),
        ),
      );
      if (!mounted) return;
      if (changed == true) {
        // Muat ulang catatan terbaru dari database agar detail sinkron.
        final fresh = await _repo.getById(_record.id!, widget.user.id!);
        if (!mounted) return;
        if (fresh != null) {
          setState(() => _record = fresh);
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmDelete() async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text("Hapus Catatan"),
        content: Text(
          "Hapus catatan ${ServiceTypes.canonical(_record.serviceType)} "
          "(${Formatters.formatDate(_record.serviceDate)})? "
          "Data ini tidak dapat dikembalikan.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text("Batal"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text(
              "Hapus",
              style: TextStyle(color: Color(0xFFEF4444)),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _busy = true);
    try {
      await _repo.delete(_record.id!, widget.user.id!);
      if (!mounted) return;
      Navigator.pop(context, true); // sinyal ke pemanggil: data berubah
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text("Gagal menghapus catatan: $e")));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _navy,
        foregroundColor: Colors.white,
        title: const Text("Detail Servis"),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Card(
                elevation: 1,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const CircleAvatar(
                            backgroundColor: Color(0xFFFEF3C7),
                            child: Icon(Icons.build, color: Color(0xFFF97316)),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              ServiceTypes.canonical(_record.serviceType),
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: _navy,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 24),
                      _infoRow(
                        "Tanggal Servis",
                        Formatters.formatDate(_record.serviceDate),
                      ),
                      _infoRow("Odometer", "${_record.odometer} km"),
                      _infoRow(
                        "Biaya",
                        Formatters.formatCurrency(_record.cost),
                        valueColor: _navy,
                      ),
                      _infoRow(
                        "Catatan",
                        _record.notes?.isNotEmpty == true
                            ? _record.notes!
                            : "Tidak ada",
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: _busy ? null : _edit,
                  icon: const Icon(Icons.edit, size: 18),
                  label: const Text(
                    "Edit Catatan",
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _blue,
                    foregroundColor: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _confirmDelete,
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text(
                    "Hapus Catatan",
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _red,
                    side: BorderSide(color: _red.withValues(alpha: 0.5)),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Center(
                child: Text(
                  "Catatan hanya dihapus setelah Anda mengonfirmasi.",
                  style: TextStyle(fontSize: 12, color: _grey),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value, {Color? valueColor}) {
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
                color: valueColor ?? Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
