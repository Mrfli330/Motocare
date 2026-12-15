import "package:flutter/material.dart";
import "package:motocare/data/models/booking_model.dart";
import "package:motocare/data/repositories/booking_repository.dart";
import "package:motocare/features/workshops/workshop_map_service.dart";
import "package:motocare/utils/formatters.dart";

/// Layar Owner melihat & memproses booking masuk ke bengkelnya.
class BookingListOwnerScreen extends StatefulWidget {
  final String ownerId;
  const BookingListOwnerScreen({super.key, required this.ownerId});

  @override
  State<BookingListOwnerScreen> createState() => _BookingListOwnerScreenState();
}

class _BookingListOwnerScreenState extends State<BookingListOwnerScreen> {
  final BookingRepository _repo = BookingRepository();
  List<BookingModel> _bookings = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final workshops = await WorkshopMapService(null)
          .getOwnWorkshops(widget.ownerId, onlyActive: false);
      if (workshops.isEmpty) {
        if (!mounted) return;
        setState(() {
          _bookings = [];
          _isLoading = false;
        });
        return;
      }
      final rows = await _repo
          .listForWorkshops(workshops.map((w) => w.id).toList());
      if (!mounted) return;
      setState(() {
        _bookings = rows;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  String _shortId(String id) => id.length >= 8 ? id.substring(0, 8) : id;

  String _formatDateTime(DateTime? dt) => Formatters.formatDateTime(dt);

  Future<void> _respond(BookingModel b, BookingStatus status) async {
    if (!b.status.canTransitionTo(status)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Status ${b.status.label} tidak bisa diubah ke ${status.label}.',
          ),
        ),
      );
      return;
    }

    DateTime? proposed;
    if (status == BookingStatus.rescheduleRequested) {
      final now = DateTime.now();
      final pickedDate = await showDatePicker(
        context: context,
        initialDate: b.scheduledDate ?? now.add(const Duration(days: 1)),
        firstDate: DateTime(now.year, now.month, now.day),
        lastDate: now.add(const Duration(days: 90)),
        locale: const Locale('id', 'ID'),
      );
      if (pickedDate == null || !mounted) return;
      final pickedTime = await showTimePicker(
        context: context,
        initialTime: b.scheduledDate != null
            ? TimeOfDay.fromDateTime(b.scheduledDate!.toLocal())
            : const TimeOfDay(hour: 9, minute: 0),
      );
      if (!mounted) return;
      final time = pickedTime ?? const TimeOfDay(hour: 9, minute: 0);
      proposed = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        time.hour,
        time.minute,
      );
    }

    try {
      await _repo.updateStatus(
        bookingId: b.id,
        status: status,
        proposedDate: proposed,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Booking ${status.label}')),
        );
      }
      _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal memperbarui booking: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Booking Masuk')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Gagal memuat booking: $_error'),
                      const SizedBox(height: 8),
                      FilledButton(
                        onPressed: _load,
                        child: const Text('Coba Lagi'),
                      ),
                    ],
                  ),
                )
              : _bookings.isEmpty
                  ? const Center(
                      child: Text(
                        'Belum ada booking masuk.',
                        style: TextStyle(color: Colors.grey),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _bookings.length,
                        itemBuilder: (context, index) {
                          final b = _bookings[index];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          b.customerName != null
                                              ? '${b.customerName} • ${_shortId(b.id)}'
                                              : 'Booking ${_shortId(b.id)}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      Chip(
                                        label: Text(
                                          b.status.label,
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (b.workshopName != null &&
                                      b.workshopName!.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 2),
                                      child: Text(
                                        'Bengkel: ${b.workshopName}',
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFF1E3A8A),
                                        ),
                                      ),
                                    ),
                                  if (b.motorcycleName != null)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 4),
                                      child: Text(
                                        'Kendaraan: ${b.motorcycleName}',
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                    ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Jadwal: ${_formatDateTime(b.scheduledDate)}',
                                  ),
                                  if (b.proposedDate != null)
                                    Text(
                                      'Reschedule: ${_formatDateTime(b.proposedDate)}',
                                      style: const TextStyle(
                                        color: Colors.orange,
                                      ),
                                    ),
                                  if (b.notes != null && b.notes!.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text('Catatan: ${b.notes}'),
                                    ),
                                  if (b.status == BookingStatus.pending) ...[
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: OutlinedButton(
                                            onPressed: () => _respond(
                                              b,
                                              BookingStatus.rejected,
                                            ),
                                            child: const Text('Tolak'),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: OutlinedButton(
                                            onPressed: () => _respond(
                                              b,
                                              BookingStatus
                                                  .rescheduleRequested,
                                            ),
                                            child: const Text('Reschedule'),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: FilledButton(
                                            onPressed: () => _respond(
                                              b,
                                              BookingStatus.accepted,
                                            ),
                                            child: const Text('Terima'),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ] else if (b.status ==
                                      BookingStatus.accepted) ...[
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: OutlinedButton(
                                            onPressed: () => _respond(
                                              b,
                                              BookingStatus.cancelled,
                                            ),
                                            child: const Text('Batalkan'),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: FilledButton(
                                            onPressed: () => _respond(
                                              b,
                                              BookingStatus.inProgress,
                                            ),
                                            child: const Text('Mulai Kerjakan'),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ] else if (b.status ==
                                      BookingStatus.inProgress) ...[
                                    const SizedBox(height: 12),
                                    SizedBox(
                                      width: double.infinity,
                                      child: FilledButton.icon(
                                        onPressed: () => _respond(
                                          b,
                                          BookingStatus.completed,
                                        ),
                                        icon: const Icon(Icons.check_circle),
                                        label: const Text('Selesaikan Servis'),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
