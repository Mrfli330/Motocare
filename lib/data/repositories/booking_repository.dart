import 'package:motocare/data/models/booking_model.dart';
import 'package:motocare/services/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Repository booking — Supabase `public.bookings`.
///
/// RLS memastikan User hanya lihat bookingnya sendiri, Owner hanya lihat
/// booking di bengkelnya.
class BookingRepository {
  final SupabaseClient? _clientOverride;

  BookingRepository({SupabaseClient? clientOverride})
      : _clientOverride = clientOverride;

  SupabaseClient? get _client =>
      _clientOverride ?? SupabaseService.instance?.client;

  bool get isOnline => _client != null;

  static const _selectWithRelations =
      '*, workshops(name), motorcycles(brand, model, license_plate), profiles(full_name)';

  /// Booking milik User (RLS memfilter baris).
  Future<List<BookingModel>> listForUser(String userId) async {
    final client = _client;
    if (client == null) return const <BookingModel>[];
    try {
      final rows = await client
          .from('bookings')
          .select(_selectWithRelations)
          .eq('user_id', userId)
          .order('created_at', ascending: false);
      return rows.map(BookingModel.fromJson).toList();
    } catch (_) {
      final rows = await client
          .from('bookings')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false);
      return rows.map(BookingModel.fromJson).toList();
    }
  }

  /// Booking masuk ke bengkel (sisi Owner).
  Future<List<BookingModel>> listForWorkshop(String workshopId) async {
    final client = _client;
    if (client == null) return const <BookingModel>[];
    try {
      final rows = await client
          .from('bookings')
          .select(_selectWithRelations)
          .eq('workshop_id', workshopId)
          .order('created_at', ascending: false);
      return rows.map(BookingModel.fromJson).toList();
    } catch (_) {
      final rows = await client
          .from('bookings')
          .select()
          .eq('workshop_id', workshopId)
          .order('created_at', ascending: false);
      return rows.map(BookingModel.fromJson).toList();
    }
  }

  /// Booking masuk ke seluruh cabang bengkel milik Owner.
  Future<List<BookingModel>> listForWorkshops(List<String> workshopIds) async {
    final client = _client;
    if (client == null || workshopIds.isEmpty) return const <BookingModel>[];
    try {
      final rows = await client
          .from('bookings')
          .select(_selectWithRelations)
          .inFilter('workshop_id', workshopIds)
          .order('created_at', ascending: false);
      return rows.map(BookingModel.fromJson).toList();
    } catch (_) {
      final rows = await client
          .from('bookings')
          .select()
          .inFilter('workshop_id', workshopIds)
          .order('created_at', ascending: false);
      return rows.map(BookingModel.fromJson).toList();
    }
  }

  /// Buat booking baru (status `pending`).
  Future<BookingModel> create(BookingModel booking) async {
    final client = _client;
    if (client == null) {
      throw Exception('Supabase belum terkonfigurasi (offline).');
    }
    final row = await client
        .from('bookings')
        .insert(booking.toInsertMap())
        .select()
        .single();
    return BookingModel.fromJson(row);
  }

  /// Update status booking (Owner/User: terima/tolak/reschedule/batal/proses/selesai).
  Future<void> updateStatus({
    required String bookingId,
    required BookingStatus status,
    DateTime? proposedDate,
    DateTime? scheduledDate,
  }) async {
    final client = _client;
    if (client == null) {
      throw Exception('Supabase belum terkonfigurasi (offline).');
    }
    await client
        .from('bookings')
        .update(
          BookingModel.toUpdateStatusMap(
            status: status,
            proposedDate: proposedDate,
            scheduledDate: scheduledDate,
          ),
        )
        .eq('id', bookingId);
  }

  /// Update detail booking oleh User (bengkel, motor, jadwal, catatan, dll.).
  Future<void> updateBooking({
    required String bookingId,
    String? workshopId,
    String? motorcycleId,
    String? serviceRequestId,
    bool clearServiceRequest = false,
    DateTime? scheduledDate,
    String? notes,
    BookingStatus? status,
  }) async {
    final client = _client;
    if (client == null) {
      throw Exception('Supabase belum terkonfigurasi (offline).');
    }
    await client
        .from('bookings')
        .update(
          BookingModel.toUpdateDetailsMap(
            workshopId: workshopId,
            motorcycleId: motorcycleId,
            serviceRequestId: serviceRequestId,
            clearServiceRequest: clearServiceRequest,
            scheduledDate: scheduledDate,
            notes: notes,
            status: status,
          ),
        )
        .eq('id', bookingId);
  }

  /// Deteksi konflik jadwal: ada booking aktif (pending/accepted/in_progress)
  /// pada hari yang sama yang bukan booking itu sendiri.
  static bool hasActiveConflict({
    required List<BookingModel> existing,
    required BookingModel candidate,
  }) {
    final d = candidate.scheduledDate;
    if (d == null) return false;
    return existing.any((b) {
      if (b.id == candidate.id) return false;
      final bd = b.scheduledDate;
      if (bd == null) return false;
      return b.status.isActive &&
          bd.year == d.year &&
          bd.month == d.month &&
          bd.day == d.day;
    });
  }
}
