import "package:flutter/material.dart";
import "package:motocare/data/models/booking_model.dart";
import "package:motocare/data/models/motorcycle_model.dart";
import "package:motocare/data/models/service_request_model.dart";
import "package:motocare/data/models/workshop_model.dart";
import "package:motocare/data/repositories/booking_repository.dart";
import "package:motocare/data/repositories/motorcycle_repository.dart";
import "package:motocare/data/repositories/service_request_repository.dart";
import "package:motocare/features/workshops/workshop_map_service.dart";

/// Layar User membuat atau mengedit booking servis (pilih bengkel, kendaraan,
/// jadwal tanggal & jam, serta opsional melampirkan laporan kerusakan).
class BookingFormScreen extends StatefulWidget {
  final String userId;
  final String? workshopId;
  final String? serviceRequestId;
  final BookingModel? existingBooking;

  const BookingFormScreen({
    super.key,
    required this.userId,
    this.workshopId,
    this.serviceRequestId,
    this.existingBooking,
  });

  @override
  State<BookingFormScreen> createState() => _BookingFormScreenState();
}

class _BookingFormScreenState extends State<BookingFormScreen> {
  final BookingRepository _bookingRepo = BookingRepository();
  final MotorcycleRepository _motorcycleRepo = MotorcycleRepository();
  final ServiceRequestRepository _srRepo = ServiceRequestRepository();

  final _formKey = GlobalKey<FormState>();
  final _notesController = TextEditingController();

  DateTime? _selectedDate;
  TimeOfDay _selectedTime = const TimeOfDay(hour: 9, minute: 0);
  WorkshopModel? _selectedWorkshop;
  MotorcycleModel? _selectedMotorcycle;
  ServiceRequestModel? _selectedRequest;

  List<WorkshopModel> _workshops = [];
  List<MotorcycleModel> _motorcycles = [];
  List<ServiceRequestModel> _requests = [];
  bool _isLoading = true;
  bool _isSubmitting = false;

  bool get _isEditing => widget.existingBooking != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingBooking;
    if (existing != null) {
      _notesController.text = existing.notes ?? '';
      if (existing.scheduledDate != null) {
        final local = existing.scheduledDate!.toLocal();
        _selectedDate = local;
        _selectedTime = TimeOfDay(hour: local.hour, minute: local.minute);
      }
    }
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    setState(() => _isLoading = true);
    try {
      final motors = await _motorcycleRepo.listMine();
      final requests = await _srRepo.listMine();
      List<WorkshopModel> workshops = [];
      try {
        final wsPage = await WorkshopMapService(null)
            .searchWorkshops(const WorkshopSearchFilter(onlyActive: true));
        workshops = wsPage.workshops;
      } catch (_) {
        // Abaikan jika daftar bengkel gagal dimuat; user masih bisa memakai workshopId yang diteruskan.
      }

      if (!mounted) return;
      final existing = widget.existingBooking;
      final targetRequestId =
          existing?.serviceRequestId ?? widget.serviceRequestId;
      ServiceRequestModel? matchedRequest;
      if (targetRequestId != null && requests.isNotEmpty) {
        for (final r in requests) {
          if (r.id == targetRequestId) {
            matchedRequest = r;
            break;
          }
        }
      }

      WorkshopModel? matchedWorkshop;
      final preferredWorkshopId =
          existing?.workshopId ?? widget.workshopId ?? matchedRequest?.workshopId;
      if (preferredWorkshopId != null && workshops.isNotEmpty) {
        for (final w in workshops) {
          if (w.id == preferredWorkshopId) {
            matchedWorkshop = w;
            break;
          }
        }
      }
      matchedWorkshop ??= workshops.isNotEmpty ? workshops.first : null;

      MotorcycleModel? matchedMotorcycle;
      if (existing != null && motors.isNotEmpty) {
        for (final m in motors) {
          if (m.id == existing.motorcycleId) {
            matchedMotorcycle = m;
            break;
          }
        }
      }
      matchedMotorcycle ??= motors.isNotEmpty ? motors.first : null;

      setState(() {
        _workshops = workshops;
        _motorcycles = motors;
        _requests = requests;
        _selectedRequest = matchedRequest;
        _selectedWorkshop = matchedWorkshop;
        _selectedMotorcycle = matchedMotorcycle;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memuat data: $e')),
      );
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? now.add(const Duration(days: 1)),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 90)),
      locale: const Locale('id', 'ID'),
    );
    if (picked == null || !mounted) return;
    final pickedTime = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
    );
    if (!mounted) return;
    final time = pickedTime ?? _selectedTime;
    setState(() {
      _selectedTime = time;
      _selectedDate = DateTime(
        picked.year,
        picked.month,
        picked.day,
        time.hour,
        time.minute,
      );
    });
  }

  Future<void> _pickTimeOnly() async {
    final pickedTime = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
    );
    if (pickedTime == null || !mounted) return;
    setState(() {
      _selectedTime = pickedTime;
      if (_selectedDate != null) {
        _selectedDate = DateTime(
          _selectedDate!.year,
          _selectedDate!.month,
          _selectedDate!.day,
          pickedTime.hour,
          pickedTime.minute,
        );
      }
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih tanggal dan jam servis')),
      );
      return;
    }
    if (_selectedMotorcycle == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih kendaraan terlebih dahulu')),
      );
      return;
    }

    final workshopId = _selectedWorkshop?.id ??
        widget.existingBooking?.workshopId ??
        widget.workshopId ??
        _selectedRequest?.workshopId;
    if (workshopId == null || workshopId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih bengkel tujuan terlebih dahulu')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final existing = await _bookingRepo.listForUser(widget.userId);
      final conflict = BookingRepository.hasActiveConflict(
        existing: existing,
        candidate: BookingModel(
          id: widget.existingBooking?.id ?? '',
          userId: widget.userId,
          workshopId: workshopId,
          motorcycleId: _selectedMotorcycle!.id,
          serviceRequestId: _selectedRequest?.id,
          scheduledDate: _selectedDate,
          status: BookingStatus.pending,
        ),
      );
      if (conflict) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Sudah ada booking aktif pada tanggal yang sama'),
            ),
          );
          setState(() => _isSubmitting = false);
        }
        return;
      }

      final trimmedNotes = _notesController.text.trim();
      if (_isEditing) {
        final currentBooking = widget.existingBooking!;
        await _bookingRepo.updateBooking(
          bookingId: currentBooking.id,
          workshopId: workshopId,
          motorcycleId: _selectedMotorcycle!.id,
          serviceRequestId: _selectedRequest?.id,
          clearServiceRequest: _selectedRequest == null,
          scheduledDate: _selectedDate,
          notes: trimmedNotes,
          status: currentBooking.status == BookingStatus.rescheduleRequested
              ? BookingStatus.pending
              : null,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Perubahan booking berhasil disimpan'),
            ),
          );
          Navigator.pop(context, true);
        }
      } else {
        final booking = BookingModel(
          id: '',
          userId: widget.userId,
          workshopId: workshopId,
          motorcycleId: _selectedMotorcycle!.id,
          serviceRequestId: _selectedRequest?.id,
          scheduledDate: _selectedDate,
          notes: trimmedNotes.isEmpty ? null : trimmedNotes,
          status: BookingStatus.pending,
        );

        await _bookingRepo.create(booking);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Booking dikirim, menunggu konfirmasi bengkel'),
            ),
          );
          Navigator.pop(context, true);
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal membuat booking: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  String _formatDateTimePreview() {
    if (_selectedDate == null) return 'Pilih tanggal & jam';
    final d = _selectedDate!;
    final hh = d.hour.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');
    return '${d.day}/${d.month}/${d.year} • $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isEditing ? 'Edit Booking Servis' : 'Buat Booking Servis',
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_workshops.isNotEmpty) ...[
                        DropdownButtonFormField<WorkshopModel>(
                          initialValue: _selectedWorkshop,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Bengkel Tujuan',
                            prefixIcon: Icon(Icons.store),
                          ),
                          items: _workshops.map((w) {
                            return DropdownMenuItem(
                              value: w,
                              child: Text(
                                w.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }).toList(),
                          onChanged: (v) =>
                              setState(() => _selectedWorkshop = v),
                          validator: (v) =>
                              v == null ? 'Pilih bengkel tujuan' : null,
                        ),
                        const SizedBox(height: 16),
                      ],
                      DropdownButtonFormField<MotorcycleModel>(
                        initialValue: _selectedMotorcycle,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Kendaraan',
                          prefixIcon: Icon(Icons.two_wheeler),
                        ),
                        items: _motorcycles.map((m) {
                          return DropdownMenuItem(
                            value: m,
                            child: Text(
                              '${m.displayName} (${m.licensePlate})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: (v) =>
                            setState(() => _selectedMotorcycle = v),
                        validator: (v) => v == null ? 'Pilih kendaraan' : null,
                      ),
                      if (_motorcycles.isEmpty)
                        const Padding(
                          padding: EdgeInsets.only(top: 6),
                          child: Text(
                            'Tambahkan motor di menu Kendaraan Saya terlebih dahulu.',
                            style: TextStyle(fontSize: 12, color: Colors.orange),
                          ),
                        ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<ServiceRequestModel?>(
                        initialValue: _selectedRequest,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Laporan Kerusakan (opsional)',
                          prefixIcon: Icon(Icons.build_circle),
                        ),
                        items: [
                          const DropdownMenuItem<ServiceRequestModel?>(
                            value: null,
                            child: Text('Tanpa laporan kerusakan'),
                          ),
                          ..._requests.map((r) {
                            return DropdownMenuItem<ServiceRequestModel?>(
                              value: r,
                              child: Text(
                                '${r.requestNumber}: ${r.title}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }),
                        ],
                        onChanged: (v) => setState(() => _selectedRequest = v),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: InkWell(
                              onTap: _pickDate,
                              child: InputDecorator(
                                decoration: const InputDecoration(
                                  labelText: 'Jadwal Servis',
                                  prefixIcon: Icon(Icons.calendar_today),
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        _formatDateTimePreview(),
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: _selectedDate == null
                                              ? Colors.grey
                                              : Colors.black,
                                        ),
                                      ),
                                    ),
                                    const Icon(Icons.arrow_drop_down),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: InkWell(
                              onTap: _pickTimeOnly,
                              child: InputDecorator(
                                decoration: const InputDecoration(
                                  labelText: 'Jam',
                                  prefixIcon: Icon(Icons.access_time),
                                ),
                                child: Text(
                                  '${_selectedTime.hour.toString().padLeft(2, '0')}:${_selectedTime.minute.toString().padLeft(2, '0')}',
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _notesController,
                        decoration: const InputDecoration(
                          labelText: 'Keluhan / Layanan / Catatan',
                          hintText: 'Contoh: Ganti oli + cek rem depan',
                          prefixIcon: Icon(Icons.note),
                        ),
                        maxLines: 3,
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _isSubmitting ? null : _submit,
                          icon: _isSubmitting
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.event_available),
                          label: Text(
                            _isSubmitting
                                ? 'Menyimpan...'
                                : (_isEditing
                                    ? 'Simpan Perubahan'
                                    : 'Kirim Booking'),
                            style: const TextStyle(fontSize: 16),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }
}
