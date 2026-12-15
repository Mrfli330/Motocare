import 'package:flutter/material.dart';
import 'package:motocare/services/notification_service.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/data/models/reminder_model.dart';
import 'package:motocare/data/repositories/maintenance_repository.dart';
import 'package:motocare/data/repositories/reminder_repository.dart';
import 'package:motocare/logic/reminder_calculator.dart';
import 'package:motocare/utils/formatters.dart';
import 'package:motocare/features/user/reminder/add_edit_reminder_screen.dart';

class ReminderListScreen extends StatefulWidget {
  final UserModel user;
  const ReminderListScreen({super.key, required this.user});

  @override
  State<ReminderListScreen> createState() => _ReminderListScreenState();
}

class _ReminderListScreenState extends State<ReminderListScreen> {
  final ReminderRepository _repo = ReminderRepository.instance;
  final MaintenanceRepository _maintenanceRepo = MaintenanceRepository();
  List<ReminderModel> _reminders = [];
  int? _currentOdometer;
  String _selectedFilter = 'all';
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadReminders();
  }

  Future<void> _loadReminders() async {
    setState(() => _isLoading = true);
    try {
      final userId = widget.user.id;
      if (userId == null) {
        if (!mounted) return;
        setState(() {
          _reminders = [];
          _isLoading = false;
        });
        return;
      }
      final lastOdo = await _maintenanceRepo.getLastWithOdometer(userId);
      final rawReminders = await _repo.getAllReminders(userId);
      final currentOdo = lastOdo?.odometer;
      final reminders = rawReminders.map((r) {
        final status = ReminderCalculator.calculateStatus(
          r,
          currentOdometer: currentOdo,
        );
        return status == r.status ? r : r.copyWith(status: status);
      }).toList();
      if (!mounted) return;
      setState(() {
        _currentOdometer = currentOdo;
        _reminders = reminders;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Gagal memuat pengingat: $e")));
    }
  }

  List<ReminderModel> _getFilteredReminders() {
    if (_selectedFilter == 'all') return _reminders;

    // Status keys in ReminderCalculator: 'Hari Ini', 'Terlewat', 'Akan Datang', 'Selesai'
    // UI filter keys: 'today', 'overdue', 'upcoming', 'completed', 'urgent'
    if (_selectedFilter == 'urgent') {
      return _reminders
          .where(
            (r) => ReminderCalculator.isUrgent(
              r,
              currentOdometer: _currentOdometer,
            ),
          )
          .toList();
    }

    String statusLabel;
    switch (_selectedFilter) {
      case 'today':
        statusLabel = 'Hari Ini';
        break;
      case 'overdue':
        statusLabel = 'Terlewat';
        break;
      case 'upcoming':
        statusLabel = 'Akan Datang';
        break;
      case 'completed':
        statusLabel = 'Selesai';
        break;
      default:
        return _reminders;
    }
    return ReminderCalculator.filterByStatus(_reminders, statusLabel);
  }

  String _getFilterLabel() {
    switch (_selectedFilter) {
      case 'urgent':
        return 'Penting';
      case 'today':
        return 'Hari Ini';
      case 'upcoming':
        return 'Akan Datang';
      case 'overdue':
        return 'Terlewat';
      case 'completed':
        return 'Selesai';
      default:
        return 'Semua';
    }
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
        return Colors.blue;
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
        return Icons.schedule;
    }
  }

  Future<void> _deleteReminder(ReminderModel reminder) async {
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
            child: const Text("Hapus"),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isLoading = true);
    try {
      await _repo.deleteReminder(reminder.id!, widget.user.id!);
      await NotificationService().cancelNotification(reminder.id!);
      await _loadReminders();
      if (mounted) {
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

  void _showStatusFilterDialog() {
    showModalBottomSheet(
      context: context,
      builder: (context) => ListView(
        padding: const EdgeInsets.all(16.0),
        shrinkWrap: true,
        children: [
          const Text(
            "Filter Pengingat",
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          _buildFilterOption('all', 'Semua'),
          _buildFilterOption('urgent', 'Penting'),
          _buildFilterOption('today', 'Hari Ini'),
          _buildFilterOption('upcoming', 'Akan Datang'),
          _buildFilterOption('overdue', 'Terlewat'),
          _buildFilterOption('completed', 'Selesai'),
        ],
      ),
    );
  }

  Widget _buildFilterOption(String value, String label) {
    final isSelected = _selectedFilter == value;
    return ListTile(
      leading: isSelected
          ? const Icon(Icons.check, color: Colors.blue)
          : const Icon(Icons.circle_outlined),
      title: Text(label),
      onTap: () {
        setState(() => _selectedFilter = value);
        Navigator.pop(context);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _getFilteredReminders();
    final urgentCount = ReminderCalculator.countUrgent(
      _reminders,
      currentOdometer: _currentOdometer,
    );

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Text("Pengingat"),
            if (urgentCount > 0)
              Container(
                margin: const EdgeInsets.only(left: 8),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.red,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.warning, size: 16, color: Colors.white),
                    const SizedBox(width: 4),
                    Text(
                      "$urgentCount",
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.filter_list),
            onPressed: _showStatusFilterDialog,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : filtered.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.schedule, size: 64, color: Colors.grey),
                  const SizedBox(height: 16),
                  Text(
                    "Tidak ada pengingat ${_getFilterLabel().toLowerCase()}",
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16.0),
              itemCount: filtered.length,
              itemBuilder: (context, index) {
                final reminder = filtered[index];
                final isUrgent = ReminderCalculator.isUrgent(
                  reminder,
                  currentOdometer: _currentOdometer,
                );
                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  elevation: isUrgent ? 4 : 2,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: _getStatusColor(reminder.status),
                      width: isUrgent ? 2 : 0,
                    ),
                  ),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: _getStatusColor(reminder.status),
                      child: Icon(
                        _getStatusIcon(reminder.status),
                        color: Colors.white,
                      ),
                    ),
                    title: Row(
                      children: [
                        Expanded(
                          child: Text(
                            reminder.title,
                            style: TextStyle(
                              fontWeight: isUrgent
                                  ? FontWeight.bold
                                  : FontWeight.w600,
                            ),
                          ),
                        ),
                        if (reminder.status == 'Hari Ini' ||
                            reminder.status == 'Terlewat')
                          Icon(
                            Icons.warning,
                            color: _getStatusColor(reminder.status),
                          ),
                      ],
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (reminder.description != null &&
                            reminder.description!.isNotEmpty)
                          Text(
                            reminder.description!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.grey[600],
                              fontSize: 12,
                            ),
                          ),
                        const SizedBox(height: 4),
                        Text(
                          reminder.targetDate != null
                              ? 'Target: ${Formatters.formatDate(reminder.targetDate!)}'
                              : 'Target Odometer: ${Formatters.formatNumber(reminder.targetOdometer!)} km',
                          style: TextStyle(
                            color: Colors.grey[600],
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (reminder.status != 'Selesai')
                          IconButton(
                            icon: const Icon(
                              Icons.check_circle_outline,
                              color: Colors.green,
                            ),
                            onPressed: () async {
                              try {
                                await _repo.updateStatus(
                                  reminder.id!,
                                  widget.user.id!,
                                  'Selesai',
                                );
                                await NotificationService().cancelNotification(
                                  reminder.id!,
                                );
                                await _loadReminders();
                              } catch (e) {
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      "Gagal memperbarui pengingat: $e",
                                    ),
                                  ),
                                );
                              }
                            },
                            tooltip: "Tandai Selesai",
                          ),
                        IconButton(
                          icon: const Icon(Icons.edit, size: 20),
                          onPressed: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => AddEditReminderScreen(
                                  user: widget.user,
                                  reminder: reminder,
                                ),
                              ),
                            );
                            _loadReminders();
                          },
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete,
                            size: 20,
                            color: Colors.red,
                          ),
                          onPressed: () => _deleteReminder(reminder),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => AddEditReminderScreen(user: widget.user),
            ),
          );
          _loadReminders();
        },
        icon: const Icon(Icons.add),
        label: const Text("Tambah"),
        backgroundColor: const Color(0xFFF97316),
      ),
    );
  }
}
