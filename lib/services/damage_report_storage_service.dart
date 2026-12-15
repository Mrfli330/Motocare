import 'dart:typed_data';
import 'package:motocare/services/storage_path_helper.dart';
import 'package:motocare/services/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Service upload foto laporan kerusakan ke private Storage bucket
/// `damage-reports`.
///
/// Konvensi path (sesuai ISSUE-04): `{userId}/{serviceRequestId}/{fileName}`.
/// Segmen pertama = userId pengunggah, cocok dengan policy Storage
/// folder-owner. Bucket privat (bukan publik).
class DamageReportStorageService {
  static const _bucket = 'damage-reports';

  final SupabaseClient? _clientOverride;
  DamageReportStorageService({SupabaseClient? clientOverride})
      : _clientOverride = clientOverride;

  SupabaseClient? get _client =>
      _clientOverride ?? SupabaseService.instance?.client;

  bool get isOnline => _client != null;

  static String serviceRequestPath(
    String userId,
    String serviceRequestId,
    String fileName,
  ) => StoragePathHelper.damageReportPath(userId, serviceRequestId, fileName);

  static bool isOwnedByUser(String path, String userId) =>
      StoragePathHelper.isFirstSegmentOwnedBy(path, userId);

  Future<String> upload({
    required String userId,
    required String serviceRequestId,
    required String fileName,
    required List<int> fileBytes,
  }) async {
    final client = _client;
    if (client == null) {
      throw Exception('Supabase belum terkonfigurasi (offline).');
    }
    final path = serviceRequestPath(userId, serviceRequestId, fileName);
    await client.storage
        .from(_bucket)
        .uploadBinary(path, Uint8List.fromList(fileBytes));
    return path;
  }

  Future<String> signedUrl({
    required String path,
    required String requesterId,
    required bool relationVerified,
    int expirySeconds = StoragePathHelper.defaultSignedUrlExpirySeconds,
  }) async {
    if (!StoragePathHelper.canCreateSignedUrl(
      path: path,
      requesterId: requesterId,
      relationVerified: relationVerified,
    )) {
      throw Exception(
        'Signed URL ditolak: relasi transaksi belum terverifikasi.',
      );
    }
    final client = _client;
    if (client == null) {
      throw Exception('Supabase belum terkonfigurasi (offline).');
    }
    return client.storage.from(_bucket).createSignedUrl(path, expirySeconds);
  }
}
