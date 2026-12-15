
// ignore_for_file: public_member_api_docs

import 'package:motocare/data/models/workshop_model.dart';
import 'package:motocare/services/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Filter pencarian bengkel yang diteruskan ke layanan.
class WorkshopSearchFilter {
  final String? keyword;
  final bool onlyActive;
  final double? maxDistanceMeters;
  final double? refLat;
  final double? refLng;
  final int limit;
  final int offset;

  const WorkshopSearchFilter({
    this.keyword,
    this.onlyActive = true,
    this.maxDistanceMeters,
    this.refLat,
    this.refLng,
    this.limit = 100,
    this.offset = 0,
  });

  bool get hasKeyword => keyword != null && keyword!.trim().isNotEmpty;

  bool get hasDistanceLimit =>
      maxDistanceMeters != null && refLat != null && refLng != null;
}

/// Hasil pencarian bengkel.
class WorkshopPage {
  final List<WorkshopModel> workshops;
  final bool hasMore;

  const WorkshopPage(this.workshops, this.hasMore);
}

/// Layanan data bengkel dari Supabase.
class WorkshopMapService {
  final SupabaseClient? _clientOverride;

  WorkshopMapService(SupabaseClient? clientOverride)
      : _clientOverride = clientOverride;

  SupabaseClient? get _client =>
      _clientOverride ?? SupabaseService.instance?.client;

  /// Mengambil bengkel aktif terdekat.
  Future<WorkshopPage> getNearestWorkshops({
    required double refLat,
    required double refLng,
    double maxRadiusMeters = 50000,
    int limit = 50,
  }) async {
    final client = _client;
    if (client == null) {
      return const WorkshopPage(<WorkshopModel>[], false);
    }

    final response = await client
        .from('workshops')
        .select()
        .eq('is_active', true)
        .not('latitude', 'is', null)
        .not('longitude', 'is', null)
        .limit(limit)
        .order('created_at', ascending: false);

    final rows =
        response.map((row) => WorkshopModel.fromJson(row)).toList();

    final filtered = rows
        .where(
          (workshop) =>
              workshop.hasCoordinates &&
              (workshop.distanceTo(refLat, refLng) ?? 0) <=
                  maxRadiusMeters,
        )
        .toList();

    filtered.sort(
      (a, b) => (a.distanceTo(refLat, refLng) ?? 0).compareTo(
        b.distanceTo(refLat, refLng) ?? 0,
      ),
    );

    return WorkshopPage(filtered, filtered.length == limit);
  }

  /// Mencari bengkel berdasarkan nama, alamat, dan jarak.
  Future<WorkshopPage> searchWorkshops(
    WorkshopSearchFilter filter,
  ) async {
    final client = _client;
    if (client == null) {
      return const WorkshopPage(<WorkshopModel>[], false);
    }

    PostgrestFilterBuilder<PostgrestList> query =
        client.from('workshops').select();

    if (filter.onlyActive) {
      query = query.eq('is_active', true);
    }

    if (filter.hasKeyword) {
      final keyword = filter.keyword!.trim().replaceAll('"', '');
      query = query.or(
        'name.ilike."%$keyword%",address.ilike."%$keyword%"',
      );
    }

    if (filter.hasDistanceLimit) {
      query = query
          .not('latitude', 'is', null)
          .not('longitude', 'is', null);
    }

    final response = await query
        .order('created_at', ascending: false)
        .range(filter.offset, filter.offset + filter.limit - 1);

    var rows =
        response.map(WorkshopModel.fromJson).toList();

    if (filter.hasDistanceLimit) {
      rows = rows
          .where(
            (workshop) =>
                workshop.hasCoordinates &&
                (workshop.distanceTo(
                          filter.refLat!,
                          filter.refLng!,
                        ) ??
                        0) <=
                    filter.maxDistanceMeters!,
          )
          .toList();

      rows.sort(
        (a, b) => (a.distanceTo(
                  filter.refLat!,
                  filter.refLng!,
                ) ??
                0)
            .compareTo(
          b.distanceTo(filter.refLat!, filter.refLng!) ?? 0,
        ),
      );

      rows = rows.take(filter.limit).toList();
    }

    return WorkshopPage(rows, rows.length == filter.limit);
  }

  /// Mengambil satu bengkel berdasarkan ID.
  Future<WorkshopModel?> getWorkshop(String workshopId) async {
    final client = _client;
    if (client == null) return null;

    final row = await client
        .from('workshops')
        .select()
        .eq('id', workshopId)
        .maybeSingle();

    if (row == null) return null;
    return WorkshopModel.fromJson(row);
  }

  /// Mengambil seluruh daftar bengkel milik Owner.
  Future<List<WorkshopModel>> getOwnWorkshops(
    String ownerId, {
    bool onlyActive = true,
  }) async {
    final client = _client;
    if (client == null) return const <WorkshopModel>[];

    var query = client.from('workshops').select().eq('owner_id', ownerId);
    if (onlyActive) {
      query = query.eq('is_active', true);
    }

    final rows = await query.order('created_at', ascending: true);
    return rows.map(WorkshopModel.fromJson).toList();
  }

  /// Mengambil bengkel utama milik Owner (bengkel aktif pertama jika ada banyak).
  Future<WorkshopModel?> getOwnWorkshop(String ownerId) async {
    final list = await getOwnWorkshops(ownerId, onlyActive: true);
    if (list.isEmpty) return null;
    return list.first;
  }

  /// Mengaktifkan atau menonaktifkan lokasi bengkel milik Owner.
  Future<void> setWorkshopActive({
    required String workshopId,
    required bool isActive,
  }) async {
    final client = _client;
    if (client == null) {
      throw const WorkshopMapServiceException('Supabase belum terkonfigurasi.');
    }
    final currentUser = client.auth.currentUser;
    if (currentUser == null) {
      throw const WorkshopMapServiceException(
        'Sesi Supabase tidak ditemukan. Silakan login kembali.',
      );
    }
    await client
        .from('workshops')
        .update({
          'is_active': isActive,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', workshopId)
        .eq('owner_id', currentUser.id);
  }

  /// Menghapus lokasi bengkel milik Owner.
  Future<void> deleteWorkshop(String workshopId) async {
    final client = _client;
    if (client == null) {
      throw const WorkshopMapServiceException('Supabase belum terkonfigurasi.');
    }
    final currentUser = client.auth.currentUser;
    if (currentUser == null) {
      throw const WorkshopMapServiceException(
        'Sesi Supabase tidak ditemukan. Silakan login kembali.',
      );
    }
    await client
        .from('workshops')
        .delete()
        .eq('id', workshopId)
        .eq('owner_id', currentUser.id);
  }

  /// Memperbarui profil bengkel milik Owner.
  Future<void> upsertWorkshop({
    required String workshopId,
    required Map<String, dynamic> fields,
  }) async {
    final client = _client;

    if (client == null) {
      throw const WorkshopMapServiceException(
        'Supabase belum terkonfigurasi.',
      );
    }

    final currentUser = client.auth.currentUser;

    if (currentUser == null) {
      throw const WorkshopMapServiceException(
        'Sesi Supabase tidak ditemukan. Silakan login kembali.',
      );
    }

    await client
        .from('workshops')
        .update({
          ...fields,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', workshopId)
        .eq('owner_id', currentUser.id);
  }
}

/// Exception khusus layanan bengkel.
class WorkshopMapServiceException implements Exception {
  final String message;

  const WorkshopMapServiceException(this.message);

  @override
  String toString() => message;
}
