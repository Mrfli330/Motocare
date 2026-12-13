import "package:flutter/material.dart";
import "package:motocare/data/models/booking_model.dart";
import "package:motocare/data/models/motorcycle_model.dart";
import "package:motocare/data/models/service_request_model.dart";
import "package:motocare/data/repositories/booking_repository.dart";
import "package:motocare/data/repositories/motorcycle_repository.dart";
import "package:motocare/data/repositories/service_request_repository.dart";

/// Layar User membuat booking baru untuk laporan kerusakan yang sudah dikirim.
class BookingFormScreen extends StatefulWidget {
  final String userId;
  final String? workshopId;
  final String? serviceRequestId;
  const BookingFormScreen({
    super.key,
    required this.userId,
    this.workshopId,
    this.serviceRequestId,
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
  MotorcycleModel? _selectedMotorcycle;
  ServiceRequestModel? _selectedRequest;
  List<MotorcycleModel> _motorcycles = [];
  List<ServiceRequestModel> _requests = [];
  bool _isLoading = true;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    setState(() => _isLoading = true);
    try {
      final motors = await _motorcycleRepo.listMine();
      final requests = await _srRepo.listMine();
      setState(() {
        _motorcycles = motors;
        _requests = requests;
        if (widget.serviceRequestId != null) {
          _selectedRequest = _requests.firstWhere(
            (r) => r.id == widget.serviceRequestId,
            orElse: () => _requests.first,
          );
        }
        if (_motorcycles.isNotEmpty && _selectedMotorcycle == null) {
          _selectedMotorcycle = _motorcycles.first;
        }
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal memuat data: $e')),
        );
      }
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 90)),
      locale: const Locale('id', 'ID'),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih jadwal servis')),
      );
      return;
    }
    if (_selectedMotorcycle == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih kendaraan')),
      );
      return;
    }
    if (_selectedRequest == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih laporan kerusakan')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final workshopId = widget.workshopId ?? _selectedRequest?.workshopId;
      if (workshopId == null) {
        throw Exception('Bengkel tidak ditemukan');
      }

      final existing = await _bookingRepo.listForUser(widget.userId);
      final conflict = BookingRepository.hasActiveConflict(
        existing: existing,
        candidate: BookingModel(
          id: '',
          userId: widget.userId,
          workshopId: workshopId,
          motorcycleId: _selectedMotorcycle!.id,
          serviceRequestId: _selectedRequest!.id,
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
        }
        setState(() => _isSubmitting = false);
        return;
      }

      final booking = BookingModel(
        id: '',
        userId: widget.userId,
        workshopId: workshopId,
        motorcycleId: _selectedMotorcycle!.id,
        serviceRequestId: _selectedRequest!.id,
        scheduledDate: _selectedDate,
        notes: _notesController.text.trim().isEmpty
            ? null
            : _notesController.text.trim(),
        status: BookingStatus.pending,
      );

      await _bookingRepo.create(booking);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Booking dikirim, menunggu konfirmasi bengkel')),
        );
        Navigator.pop(context, true);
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Buat Booking')),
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
                      DropdownButtonFormField<ServiceRequestModel>(
                        initialValue: _selectedRequest,
                        decoration: const InputDecoration(
                          labelText: 'Laporan Kerusakan',
                          prefixIcon: Icon(Icons.build_circle),
                        ),
                        items: _requests.map((r) {
                          return DropdownMenuItem(
                            value: r,
                            child: Text('${r.requestNumber}: ${r.title}'),
                          );
                        }).toList(),
                        onChanged: (v) => setState(() => _selectedRequest = v),
                        validator: (v) => v == null ? 'Pilih laporan' : null,
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<MotorcycleModel>(
                        initialValue: _selectedMotorcycle,
                        decoration: const InputDecoration(
                          labelText: 'Kendaraan',
                          prefixIcon: Icon(Icons.two_wheeler),
                        ),
                        items: _motorcycles.map((m) {
                          return DropdownMenuItem(
                            value: m,
                            child: Text(m.displayName),
                          );
                        }).toList(),
                        onChanged: (v) => setState(() => _selectedMotorcycle = v),
                        validator: (v) => v == null ? 'Pilih kendaraan' : null,
                      ),
                      const SizedBox(height: 16),
                      InkWell(
                        onTap: _pickDate,
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Jadwal Servis',
                            prefixIcon: Icon(Icons.calendar_today),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                _selectedDate == null
                                    ? 'Pilih tanggal'
                                    : '${_selectedDate!.day}/${_selectedDate!.month}/${_selectedDate!.year}',
                                style: TextStyle(
                                  color: _selectedDate == null
                                      ? Colors.grey
                                      : Colors.black,
                                ),
                              ),
                              const Icon(Icons.arrow_drop_down),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _notesController,
                        decoration: const InputDecoration(
                          labelText: 'Catatan (opsional)',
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
                            _isSubmitting ? 'Mengirim...' : 'Kirim Booking',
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