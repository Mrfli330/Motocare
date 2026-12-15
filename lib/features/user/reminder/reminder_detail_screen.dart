import 'package:flutter/material.dart';
import 'package:motocare/data/models/reminder_model.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/data/repositories/maintenance_repository.dart';
import 'package:motocare/data/repositories/reminder_repository.dart';
import 'package:motocare/logic/reminder_calculator.dart';
import 'package:motocare/services/notification_service.dart';
import 'package:motocare/utils/formatters.dart';
import 'package:motocare/features/user/reminder/add_edit_reminder_screen.dart';

class ReminderDetailScreen extends StatefulWidget {
  final UserModel user;
  final ReminderModel reminder;

  const ReminderDetailScreen({
    super.key,
    required this.user,
    required this.reminder,
  });

  @override
  State<ReminderDetailScreen> createState() => _ReminderDetailScreenState();
}

class _ReminderDetailScreenState extends State<ReminderDetailScreen> {
  final ReminderRepository _repo = ReminderRepository.instance;
  final MaintenanceRepository _maintenanceRepo = MaintenanceRepository();
  late ReminderModel _reminder;
  int? _currentOdometer;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _reminder = widget.reminder;
    _loadCurrentOdometer();
  }

  Future<void> _loadCurrentOdometer() async {
    final userId = widget.user.id;
    if (userId == null) return;
    try {
      final lastOdo = await _maintenanceRepo.getLastWithOdometer(userId);
      if (!mounted) return;
      setState(() => _currentOdometer = lastOdo?.odometer);
    } catch (_) {}
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'Hari Ini':
        return Colors.orange;
      case 'Terlewat':
        return Colors.red;
      case 'Selesai':
        return Colors.green;
      default:
        return const Color(0xFF22C55E);
    }
  }

  IconData _getStatusIcon(String status) {
    switch (status) {
      case 'Hari Ini':
        return Icons.access_time;
      case 'Terlewat':
        return Icons.warning_amber;
      case 'Selesai':
        return Icons.check_circle;
      default:
        return Icons.event_available;
    }
  }

  Future<void> _refreshReminder() async {
    try {
      final list = await _repo.getAllReminders(widget.user.id!);
      final match = list.firstWhere(
        (r) => r.id == _reminder.id,
        orElse: () => _reminder,
      );
      if (mounted) {
        setState(() => _reminder = match);
      }
    } catch (_) {}
  }

  Future<void> _markAsDone() async {
    setState(() => _isLoading = true);
    try {
      await _repo.updateStatus(_reminder.id!, widget.user.id!, 'Selesai');
      await NotificationService().cancelNotification(_reminder.id!);
      await _refreshReminder();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Pengingat ditandai selesai!")),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text("Gagal memperbarui status: $e")));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Hapus Pengingat"),
        content: const Text("Apakah Anda yakin ingin menghapus pengingat ini?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Batal"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text("Hapus"),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isLoading = true);
    try {
      await _repo.deleteReminder(_reminder.id!, widget.user.id!);
      await NotificationService().cancelNotification(_reminder.id!);
      if (mounted) {
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Pengingat berhasil dihapus!")),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Gagal menghapus pengingat: $e")),
        );
      }
    }
  }

  Future<void> _edit() async {
    final updated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            AddEditReminderScreen(user: widget.user, reminder: _reminder),
      ),
    );
    if (updated == true) {
      await _refreshReminder();
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = ReminderCalculator.calculateStatus(
      _reminder,
      currentOdometer: _currentOdometer,
    );
    final statusColor = _getStatusColor(status);

    return Scaffold(
      appBar: AppBar(
        title: const Text("Detail Pengingat"),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit),
            onPressed: _edit,
            tooltip: 'Edit',
          ),
          IconButton(
            icon: const Icon(Icons.delete, color: Colors.red),
            onPressed: _delete,
            tooltip: 'Hapus',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    elevation: 3,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(20.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 28,
                                backgroundColor: statusColor.withValues(
                                  alpha: 0.15,
                                ),
                                child: Icon(
                                  _getStatusIcon(status),
                                  color: statusColor,
                                  size: 30,
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _reminder.title,
                                      style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF1E3A8A),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: statusColor.withValues(
                                          alpha: 0.15,
                                        ),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        status,
                                        style: TextStyle(
                                          color: statusColor,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 32),
                          const Text(
                            "Waktu / Target",
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _reminder.targetDate != null
                                ? Formatters.formatDate(_reminder.targetDate!)
                                : 'Odometer: ${Formatters.formatNumber(_reminder.targetOdometer!)} km',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            "Catatan / Deskripsi",
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _reminder.description != null &&
                                    _reminder.description!.isNotEmpty
                                ? _reminder.description!
                                : 'Tidak ada catatan tambahan.',
                            style: const TextStyle(fontSize: 15),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            "Dibuat Pada",
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _reminder.createdAt.isNotEmpty
                                ? Formatters.formatDate(_reminder.createdAt)
                                : '-',
                            style: const TextStyle(
                              fontSize: 14,
                              color: Colors.black87,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (status != 'Selesai')
                    ElevatedButton.icon(
                      onPressed: _markAsDone,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.check_circle),
                      label: const Text(
                        "Tandai Selesai",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _edit,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.edit),
                    label: const Text(
                      "Edit Pengingat",
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
