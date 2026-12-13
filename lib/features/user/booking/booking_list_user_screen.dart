import "package:flutter/material.dart";
import "package:motocare/data/models/booking_model.dart";
import "package:motocare/data/repositories/booking_repository.dart";
import "package:motocare/utils/formatters.dart";

/// Layar User melihat daftar booking miliknya beserta status terbaru.
class BookingListUserScreen extends StatefulWidget {
  final String userId;
  const BookingListUserScreen({super.key, required this.userId});

  @override
  State<BookingListUserScreen> createState() => _BookingListUserScreenState();
}

class _BookingListUserScreenState extends State<BookingListUserScreen> {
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
      final rows = await _repo.listForUser(widget.userId);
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

  Color _statusColor(BookingStatus status) {
    switch (status) {
      case BookingStatus.pending:
        return Colors.orange;
      case BookingStatus.accepted:
        return Colors.blue;
      case BookingStatus.rejected:
        return Colors.red;
      case BookingStatus.rescheduleRequested:
        return Colors.purple;
      case BookingStatus.cancelled:
        return Colors.grey;
      case BookingStatus.completed:
        return Colors.green;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Booking Saya')),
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
                        'Belum ada booking.',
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
                          final color = _statusColor(b.status);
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
                                        backgroundColor:
                                            color.withValues(alpha: 0.15),
                                        labelStyle: TextStyle(
                                          fontSize: 11,
                                          color: color,
                                          fontWeight: FontWeight.bold,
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
                                      'Usulan baru: ${Formatters.formatDate(b.proposedDate!.toIso8601String())}',
                                      style: const TextStyle(
                                        color: Colors.orange,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  if (b.notes != null && b.notes!.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text('Catatan: ${b.notes}'),
                                    ),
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
