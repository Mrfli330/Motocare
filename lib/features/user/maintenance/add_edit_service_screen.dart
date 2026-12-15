import "package:flutter/material.dart";
import "package:motocare/data/models/motorcycle_model.dart";
import "package:motocare/data/models/user_model.dart";
import "package:motocare/data/models/maintenance_record_model.dart";
import "package:motocare/data/repositories/maintenance_repository.dart";
import "package:motocare/data/repositories/motorcycle_repository.dart";
import "package:motocare/core/constants/service_types.dart";
import "package:motocare/utils/formatters.dart";

class AddEditServiceScreen extends StatefulWidget {
  final UserModel user;
  final MaintenanceRecord? record;

  const AddEditServiceScreen({super.key, required this.user, this.record});

  @override
  State<AddEditServiceScreen> createState() => _AddEditServiceScreenState();
}

class _AddEditServiceScreenState extends State<AddEditServiceScreen> {
  final _formKey = GlobalKey<FormState>();
  final MaintenanceRepository _repo = MaintenanceRepository();
  final MotorcycleRepository _motoRepo = MotorcycleRepository();

  late String _serviceType;
  String? _selectedMotorcycleId;
  List<MotorcycleModel> _motorcycles = const [];
  late TextEditingController _dateController;
  late TextEditingController _odometerController;
  late TextEditingController _costController;
  late TextEditingController _notesController;

  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    final rawType = widget.record?.serviceType ?? ServiceTypes.all.first;
    _serviceType = ServiceTypes.canonical(rawType);
    if (!ServiceTypes.all.contains(_serviceType)) {
      _serviceType = ServiceTypes.all.first;
    }

    // Format date as DD-MM-YYYY for display, but keep ISO (YYYY-MM-DD) internally
    if (widget.record != null) {
      final isoDate = widget.record!.serviceDate;
      _dateController = TextEditingController(
        text: _convertIsoToDisplay(isoDate),
      );
    } else {
      _dateController = TextEditingController(
        text: _convertIsoToDisplay(
          DateTime.now().toIso8601String().split("T")[0],
        ),
      );
    }

    // Format odometer with thousands separator
    final odometerText = widget.record?.odometer.toString() ?? "";
    _odometerController = TextEditingController(
      text: Formatters.formatNumber(int.tryParse(odometerText) ?? 0),
    );

    // Format cost with thousands separator
    final costText = widget.record?.cost.toString() ?? "";
    _costController = TextEditingController(
      text: Formatters.formatNumber(int.tryParse(costText) ?? 0),
    );

    _notesController = TextEditingController(text: widget.record?.notes ?? "");
    _selectedMotorcycleId = widget.record?.motorcycleId;
    _loadMotorcycles();
  }

  Future<void> _loadMotorcycles() async {
    if (!_motoRepo.isOnline) return;
    try {
      final list = await _motoRepo.listMine();
      if (!mounted) return;
      setState(() => _motorcycles = list);
    } catch (_) {
      // Tetap bekerja tanpa dropdown kendaraan bila offline.
    }
  }

  String _convertIsoToDisplay(String isoDate) {
    try {
      final parts = isoDate.split('T')[0].split('-');
      if (parts.length != 3) return isoDate;
      return "${parts[2]}-${parts[1]}-${parts[0]}"; // DD-MM-YYYY
    } catch (e) {
      return isoDate;
    }
  }

  String _convertDisplayToIso(String displayDate) {
    try {
      final parts = displayDate.split('-');
      if (parts.length != 3) return displayDate;
      return "${parts[2]}-${parts[1]}-${parts[0]}"; // YYYY-MM-DD
    } catch (e) {
      return displayDate;
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    try {
      final now = DateTime.now().toIso8601String();
      final isoDate = _convertDisplayToIso(_dateController.text.trim());

      if (widget.record == null) {
        final record = MaintenanceRecord(
          userId: widget.user.id!,
          motorcycleId: _selectedMotorcycleId,
          serviceType: _serviceType,
          serviceDate: isoDate,
          odometer: Formatters.parseNumber(_odometerController.text.trim()),
          cost: Formatters.parseNumber(_costController.text.trim()),
          notes: _notesController.text.trim().isEmpty
              ? null
              : _notesController.text.trim(),
          createdAt: now,
        );
        await _repo.insert(record);
      } else {
        final updated = widget.record!.copyWith(
          motorcycleId: _selectedMotorcycleId,
          serviceType: _serviceType,
          serviceDate: isoDate,
          odometer: Formatters.parseNumber(_odometerController.text.trim()),
          cost: Formatters.parseNumber(_costController.text.trim()),
          notes: _notesController.text.trim().isEmpty
              ? null
              : _notesController.text.trim(),
          updatedAt: now,
        );
        await _repo.update(updated);
      }

      if (mounted) {
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Catatan servis berhasil disimpan!")),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text("Terjadi kesalahan: $e")));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.record != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          isEditing ? "Edit Catatan Servis" : "Tambah Catatan Servis",
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _serviceType,
                  decoration: const InputDecoration(labelText: "Jenis Servis"),
                  items: ServiceTypes.all.map((type) {
                    return DropdownMenuItem(value: type, child: Text(type));
                  }).toList(),
                  onChanged: (val) => setState(() => _serviceType = val!),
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
                  controller: _dateController,
                  decoration: const InputDecoration(
                    labelText: "Tanggal Servis (DD-MM-YYYY)",
                    prefixIcon: Icon(Icons.calendar_today),
                  ),
                  readOnly: true,
                  onTap: () async {
                    // Parse display date to DateTime for initial date
                    DateTime initialDate;
                    try {
                      final parts = _dateController.text.split('-');
                      if (parts.length == 3) {
                        initialDate = DateTime(
                          int.parse(parts[2]),
                          int.parse(parts[1]),
                          int.parse(parts[0]),
                        );
                      } else {
                        initialDate = DateTime.now();
                      }
                    } catch (e) {
                      initialDate = DateTime.now();
                    }

                    final picked = await showDatePicker(
                      context: context,
                      initialDate: initialDate,
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null) {
                      _dateController.text = _convertIsoToDisplay(
                        picked.toIso8601String().split("T")[0],
                      );
                    }
                  },
                  validator: (val) => val == null || val.isEmpty
                      ? "Masukkan tanggal servis"
                      : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _odometerController,
                  decoration: const InputDecoration(
                    labelText: "Odometer (km)",
                    prefixIcon: Icon(Icons.speed),
                  ),
                  keyboardType: TextInputType.number,
                  inputFormatters: [ThousandsSeparatorInputFormatter()],
                  validator: (val) {
                    final num = Formatters.parseNumber(val ?? "");
                    if (num < 0) {
                      return "Masukkan angka odometer yang non-negatif";
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _costController,
                  decoration: const InputDecoration(
                    labelText: "Biaya (Rp)",
                    prefixIcon: Icon(Icons.attach_money),
                  ),
                  keyboardType: TextInputType.number,
                  inputFormatters: [ThousandsSeparatorInputFormatter()],
                  validator: (val) {
                    final num = Formatters.parseNumber(val ?? "");
                    if (num < 0) {
                      return "Masukkan biaya yang valid";
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _notesController,
                  decoration: const InputDecoration(
                    labelText: "Catatan Tambahan (Opsional)",
                    prefixIcon: Icon(Icons.note),
                  ),
                  maxLines: 3,
                ),
                const SizedBox(height: 32),
                ElevatedButton(
                  onPressed: _isLoading ? null : _save,
                  child: _isLoading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : Text(isEditing ? "Perbarui Catatan" : "Simpan Catatan"),
                ),
              ],
            ),
          ), // Form
        ), // SingleChildScrollView
      ), // SafeArea
    ); // Scaffold
  }
}
