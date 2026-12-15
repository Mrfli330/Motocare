import "package:flutter/material.dart";
import "package:motocare/data/models/booking_model.dart";
import "package:motocare/data/repositories/booking_repository.dart";
import "package:motocare/features/user/booking/booking_form_screen.dart";
import "package:motocare/utils/formatters.dart";

/// Layar User melihat daftar booking miliknya beserta status terbaru dan aksi
/// (batalkan atau setujui usulan reschedule dari bengkel).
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

  Color _statusColor(BookingStatus status) {
    switch (status) {
      case BookingStatus.pending:
        return Colors.orange;
      case BookingStatus.accepted:
        return Colors.blue;
      case BookingStatus.inProgress:
        return Colors.indigo;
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

  String _shortId(String id) => id.length >= 8 ? id.substring(0, 8) : id;

  String _formatDateTime(DateTime? dt) => Formatters.formatDateTime(dt);

  Future<void> _acceptReschedule(BookingModel b) async {
    try {
      await _repo.updateStatus(
        bookingId: b.id,
        status: BookingStatus.accepted,
        scheduledDate: b.proposedDate,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Jadwal baru disetujui')),
      );
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyetujui jadwal: $e')),
      );
    }
  }

  Future<void> _cancelBooking(BookingModel b) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Batalkan Booking?'),
        content: const Text('Booking yang dibatalkan tidak dapat dikembalikan.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Tidak'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ya, Batalkan'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _repo.updateStatus(
        bookingId: b.id,
        status: BookingStatus.cancelled,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Booking dibatalkan')),
      );
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal membatalkan booking: $e')),
      );
    }
  }

  Future<void> _editBooking(BookingModel b) async {
    final updated = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => BookingFormScreen(
          userId: widget.userId,
          existingBooking: b,
        ),
      ),
    );
    if (updated == true) {
      _load();
    }
  }

  List<BookingModel> _filterBookings(int tabIndex) {
    switch (tabIndex) {
      case 1:
        return _bookings
            .where(
              (b) =>
                  b.status == BookingStatus.pending ||
                  b.status == BookingStatus.accepted ||
                  b.status == BookingStatus.rescheduleRequested ||
                  b.status == BookingStatus.inProgress,
            )
            .toList();
      case 2:
        return _bookings
            .where(
              (b) =>
                  b.status == BookingStatus.completed ||
                  b.status == BookingStatus.cancelled ||
                  b.status == BookingStatus.rejected,
            )
            .toList();
      default:
        return _bookings;
    }
  }

  Widget _buildBookingList(List<BookingModel> items, {required String emptyText}) {
    if (items.isEmpty) {
      return Center(
        child: Text(
          emptyText,
          style: const TextStyle(color: Colors.grey),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final b = items[index];
          final color = _statusColor(b.status);
          final canEdit = b.status == BookingStatus.pending ||
              b.status == BookingStatus.rescheduleRequested;
          final canCancel = b.status == BookingStatus.pending ||
              b.status == BookingStatus.accepted ||
              b.status == BookingStatus.rescheduleRequested;
          final hasActions = b.status == BookingStatus.rescheduleRequested ||
              canEdit ||
              canCancel;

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
                          b.workshopName ?? 'Booking ${_shortId(b.id)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      Chip(
                        label: Text(
                          b.status.label,
                          style: const TextStyle(fontSize: 11),
                        ),
                        backgroundColor: color.withValues(alpha: 0.15),
                        labelStyle: TextStyle(
                          fontSize: 11,
                          color: color,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  if (b.motorcycleName != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        'Kendaraan: ${b.motorcycleName}',
                        style: const TextStyle(
                          fontSize: 13,
                          color: Colors.black87,
                        ),
                      ),
                    ),
                  const SizedBox(height: 2),
                  Text('Jadwal: ${_formatDateTime(b.scheduledDate)}'),
                  if (b.proposedDate != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Usulan baru: ${_formatDateTime(b.proposedDate)}',
                        style: const TextStyle(
                          color: Colors.orange,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  if (b.notes != null && b.notes!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('Catatan: ${b.notes}'),
                    ),
                  if (b.updatedAt != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Diperbarui: ${_formatDateTime(b.updatedAt)}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.grey,
                        ),
                      ),
                    ),
                  if (hasActions) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (b.status == BookingStatus.rescheduleRequested)
                          FilledButton(
                            onPressed: () => _acceptReschedule(b),
                            child: const Text('Setujui Jadwal Baru'),
                          ),
                        if (canEdit)
                          OutlinedButton.icon(
                            onPressed: () => _editBooking(b),
                            icon: const Icon(Icons.edit, size: 16),
                            label: const Text('Edit'),
                          ),
                        if (canCancel)
                          OutlinedButton(
                            onPressed: () => _cancelBooking(b),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.red,
                            ),
                            child: const Text('Batalkan'),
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
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Booking & Riwayat Servis'),
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            tabs: [
              Tab(text: 'Semua'),
              Tab(text: 'Aktif'),
              Tab(text: 'Riwayat'),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () async {
            final created = await Navigator.of(context).push<bool>(
              MaterialPageRoute(
                builder: (_) => BookingFormScreen(userId: widget.userId),
              ),
            );
            if (created == true) {
              _load();
            }
          },
          icon: const Icon(Icons.add),
          label: const Text('Buat Booking'),
        ),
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
                : TabBarView(
                    children: [
                      _buildBookingList(
                        _filterBookings(0),
                        emptyText: 'Belum ada booking.',
                      ),
                      _buildBookingList(
                        _filterBookings(1),
                        emptyText: 'Tidak ada booking aktif.',
                      ),
                      _buildBookingList(
                        _filterBookings(2),
                        emptyText: 'Belum ada riwayat booking selesai/dibatalkan.',
                      ),
                    ],
                  ),
      ),
    );
  }
}
