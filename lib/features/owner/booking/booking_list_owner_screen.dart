import "package:flutter/material.dart";
import "package:motocare/data/models/booking_model.dart";
import "package:motocare/data/repositories/booking_repository.dart";
import "package:motocare/features/workshops/workshop_map_service.dart";
import "package:motocare/utils/formatters.dart";

/// Layar Owner melihat & merespons booking masuk ke bengkelnya.
class BookingListOwnerScreen extends StatefulWidget {
  final String ownerId;
  const BookingListOwnerScreen({super.key, required this.ownerId});

  @override
  State<BookingListOwnerScreen> createState() =>
      _BookingListOwnerScreenState();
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
      final ws = await WorkshopMapService(null).getOwnWorkshop(widget.ownerId);
      if (ws == null) {
        setState(() {
          _bookings = [];
          _isLoading = false;
        });
        return;
      }
      final rows = await _repo.listForWorkshop(ws.id);
      setState(() {
        _bookings = rows;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _respond(BookingModel b, BookingStatus status) async {
    DateTime? proposed;
    if (status == BookingStatus.rescheduleRequested) {
      final now = DateTime.now();
      proposed = await showDatePicker(
        context: context,
        initialDate: b.scheduledDate ?? now.add(const Duration(days: 1)),
        firstDate: now,
        lastDate: now.add(const Duration(days: 90)),
        locale: const Locale('id', 'ID'),
      );
      if (proposed == null) return;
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
                                          'Booking ${b.id.substring(0, 8)}',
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
                                  const SizedBox(height: 4),
                                  Text(
                                    'Jadwal: ${b.scheduledDate != null ? Formatters.formatDate(b.scheduledDate!.toIso8601String()) : '-'}',
                                  ),
                                  if (b.proposedDate != null)
                                    Text(
                                      'Reschedule: ${Formatters.formatDate(b.proposedDate!.toIso8601String())}',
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
