import 'package:flutter/material.dart';
import 'package:motocare/data/models/motorcycle_model.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/data/models/reminder_model.dart';
import 'package:motocare/data/repositories/maintenance_repository.dart';
import 'package:motocare/data/repositories/motorcycle_repository.dart';
import 'package:motocare/data/repositories/reminder_repository.dart';
import 'package:motocare/logic/reminder_calculator.dart';
import 'package:motocare/services/notification_service.dart';
import "package:motocare/utils/formatters.dart";

class AddEditReminderScreen extends StatefulWidget {
  final UserModel user;
  final ReminderModel? reminder;
  const AddEditReminderScreen({super.key, required this.user, this.reminder});

  @override
  State<AddEditReminderScreen> createState() => _AddEditReminderScreenState();
}

class _AddEditReminderScreenState extends State<AddEditReminderScreen> {
  final _formKey = GlobalKey<FormState>();
  final ReminderRepository _repo = ReminderRepository.instance;
  final MotorcycleRepository _motoRepo = MotorcycleRepository();
  final MaintenanceRepository _maintenanceRepo = MaintenanceRepository();

  late TextEditingController _titleController;
  late TextEditingController _descriptionController;
  late TextEditingController _dateController;
  late TextEditingController _odometerController;
  late String _reminderType; // 'date' atau 'odometer'
  String? _selectedMotorcycleId;
  List<MotorcycleModel> _motorcycles = const [];
  bool _isLoading = false;

  bool get _isEditing => widget.reminder != null;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(
      text: widget.reminder?.title ?? '',
    );
    _descriptionController = TextEditingController(
      text: widget.reminder?.description ?? '',
    );
    _odometerController = TextEditingController(
      text: widget.reminder?.targetOdometer != null
          ? Formatters.formatNumber(widget.reminder!.targetOdometer!)
          : '',
    );

    if (_isEditing) {
      _reminderType = widget.reminder!.targetDate != null ? 'date' : 'odometer';
      _dateController = TextEditingController(
        text: widget.reminder!.targetDate != null
            ? _convertIsoToDisplay(widget.reminder!.targetDate!)
            : '',
      );
    } else {
      _reminderType = 'date';
      _dateController = TextEditingController(
        text: _convertIsoToDisplay(
          DateTime.now().toIso8601String().split('T')[0],
        ),
      );
    }
    _selectedMotorcycleId = widget.reminder?.motorcycleId;
    _loadMotorcycles();
  }

  Future<void> _loadMotorcycles() async {
    if (!_motoRepo.isOnline) return;
    try {
      final list = await _motoRepo.listMine();
      if (!mounted) return;
      setState(() => _motorcycles = list);
    } catch (_) {}
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _dateController.dispose();
    _odometerController.dispose();
    super.dispose();
  }

  String _convertIsoToDisplay(String isoDate) {
    try {
      final parts = isoDate.split('T')[0].split('-');
      if (parts.length != 3) return isoDate;
      return "${parts[2]}-${parts[1]}-${parts[0]}";
    } catch (e) {
      return isoDate;
    }
  }

  String _convertDisplayToIso(String displayDate) {
    try {
      final parts = displayDate.split('-');
      if (parts.length != 3) return displayDate;
      return "${parts[2]}-${parts[1]}-${parts[0]}";
    } catch (e) {
      return displayDate;
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    try {
      final now = DateTime.now().toIso8601String();
      final isDateType = _reminderType == 'date';
      final targetDate = isDateType
          ? _convertDisplayToIso(_dateController.text.trim())
          : null;
      final targetOdometer = isDateType
          ? null
          : Formatters.parseNumber(_odometerController.text.trim());
      final description = _descriptionController.text.trim();

      // Susun model sementara untuk menghitung status dari tanggal atau odometer target.
      final lastOdoRecord = await _maintenanceRepo.getLastWithOdometer(
        widget.user.id!,
      );
      final draft = ReminderModel(
        id: widget.reminder?.id,
        userId: widget.user.id!,
        motorcycleId: _selectedMotorcycleId,
        title: _titleController.text.trim(),
        description: description.isEmpty ? null : description,
        targetDate: targetDate,
        targetOdometer: targetOdometer,
        status: widget.reminder?.status ?? 'Akan Datang',
        createdAt: widget.reminder?.createdAt ?? now,
      );
      final status = ReminderCalculator.calculateStatus(
        draft,
        currentOdometer: lastOdoRecord?.odometer,
      );

      final reminder = ReminderModel(
        id: widget.reminder?.id,
        userId: widget.user.id!,
        motorcycleId: _selectedMotorcycleId,
        title: _titleController.text.trim(),
        description: description.isEmpty ? null : description,
        targetDate: targetDate,
        targetOdometer: targetOdometer,
        status: status,
        createdAt: widget.reminder?.createdAt ?? now,
      );

      int reminderId;
      if (_isEditing) {
        await _repo.updateReminder(reminder);
        reminderId = reminder.id!;
        // Batalkan notifikasi lama jika ada
        try {
          await NotificationService().cancelNotification(reminderId);
        } catch (_) {}
      } else {
        reminderId = await _repo.insertReminder(reminder);
      }

      // Jadwalkan notifikasi jika target tanggal ada dan berada di masa mendatang / hari ini (sebelum jam 9 pagi)
      if (reminder.targetDate != null && isDateType) {
        try {
          final target = DateTime.parse(reminder.targetDate!);
          // Notifikasi dikirim H-1 jam 09.00 pagi, atau hari H jam 09.00 pagi jika H-1 sudah lewat
          DateTime notificationDate = DateTime(
            target.year,
            target.month,
            target.day,
            9,
            0,
          ).subtract(const Duration(days: 1));

          if (notificationDate.isBefore(DateTime.now())) {
            // Jika H-1 jam 09:00 sudah lewat, coba jadwalkan pada Hari H jam 09:00
            notificationDate = DateTime(
              target.year,
              target.month,
              target.day,
              9,
              0,
            );
          }

          // Hanya jadwalkan jika scheduledDate masih di masa mendatang
          if (notificationDate.isAfter(DateTime.now())) {
            await NotificationService().scheduleNotification(
              reminderId,
              "Pengingat Servis: ${reminder.title}",
              "Pengingat servis pada ${Formatters.formatDate(reminder.targetDate!)}.",
              notificationDate,
            );
          }
        } catch (_) {
          // Gagal membuat notifikasi tidak boleh menggagalkan simpan database
        }
      }

      if (!mounted) return;
      Navigator.pop(context, true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isEditing
                ? "Pengingat berhasil diperbarui!"
                : "Pengingat berhasil disimpan!",
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text("Terjadi kesalahan: $e")));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _pickDate() async {
    DateTime initialDate = DateTime.now();
    final parts = _dateController.text.split('-');
    if (parts.length == 3) {
      final parsed = DateTime.tryParse(
        "${parts[2]}-${parts[1]}-${parts[0]}T00:00:00",
      );
      if (parsed != null) initialDate = parsed;
    }

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      _dateController.text = _convertIsoToDisplay(
        picked.toIso8601String().split('T')[0],
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? "Edit Pengingat" : "Tambah Pengingat"),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _titleController,
                  decoration: const InputDecoration(
                    labelText: "Judul Pengingat",
                    prefixIcon: Icon(Icons.title),
                  ),
                  validator: (val) => val == null || val.trim().isEmpty
                      ? "Masukkan judul pengingat"
                      : null,
                ),
                if (_motorcycles.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String?>(
                    initialValue: _motorcycles.any((m) => m.id == _selectedMotorcycleId)
                        ? _selectedMotorcycleId
                        : null,
                    decoration: const InputDecoration(
                      labelText: "Kendaraan (Opsional)",
                      prefixIcon: Icon(Icons.two_wheeler),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text("Tidak ditentukan"),
                      ),
                      ..._motorcycles.map(
                        (m) => DropdownMenuItem<String?>(
                          value: m.id,
                          child: Text("${m.displayName} (${m.licensePlate})"),
                        ),
                      ),
                    ],
                    onChanged: (val) => setState(() => _selectedMotorcycleId = val),
                  ),
                ],
                const SizedBox(height: 16),
                TextFormField(
                  controller: _descriptionController,
                  decoration: const InputDecoration(
                    labelText: "Deskripsi (Opsional)",
                    prefixIcon: Icon(Icons.note),
                  ),
                  maxLines: 3,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: _reminderType,
                  decoration: const InputDecoration(
                    labelText: "Jenis Pengingat",
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'date',
                      child: Text("Berdasarkan Tanggal"),
                    ),
                    DropdownMenuItem(
                      value: 'odometer',
                      child: Text("Berdasarkan Odometer"),
                    ),
                  ],
                  onChanged: (val) {
                    if (val == null) return;
                    setState(() => _reminderType = val);
                  },
                ),
                const SizedBox(height: 16),
                if (_reminderType == 'date')
                  TextFormField(
                    controller: _dateController,
                    decoration: const InputDecoration(
                      labelText: "Target Tanggal",
                      prefixIcon: Icon(Icons.calendar_today),
                      helperText: "Format: DD-MM-YYYY",
                    ),
                    readOnly: true,
                    onTap: _pickDate,
                    validator: (val) => val == null || val.isEmpty
                        ? "Pilih tanggal target"
                        : null,
                  ),
                if (_reminderType == 'odometer')
                  TextFormField(
                    controller: _odometerController,
                    decoration: const InputDecoration(
                      labelText: "Target Odometer (km)",
                      prefixIcon: Icon(Icons.speed),
                    ),
                    keyboardType: TextInputType.number,
                    inputFormatters: [ThousandsSeparatorInputFormatter()],
                    validator: (val) {
                      final number = Formatters.parseNumber(val ?? '');
                      if (val == null || val.trim().isEmpty) {
                        return "Masukkan target odometer";
                      }
                      if (number <= 0) {
                        return "Target odometer harus lebih dari 0";
                      }
                      return null;
                    },
                  ),
                const SizedBox(height: 32),
                ElevatedButton(
                  onPressed: _isLoading ? null : _save,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          _isEditing
                              ? "Perbarui Pengingat"
                              : "Simpan Pengingat",
                        ),
                ),
              ],
            ),
          ), // Form
        ), // SingleChildScrollView
      ), // SafeArea
    ); // Scaffold
  }
}
