import 'dart:typed_data';

import 'package:motocare/services/storage_path_helper.dart';
import 'package:motocare/services/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Service lampiran chat ke private Storage bucket `chat-attachments`.
///
/// Konvensi path (sesuai ISSUE-04): `{senderId}/{conversationId}/{fileName}`.
/// Segmen pertama = senderId pengunggah, cocok dengan policy Storage
/// folder-owner. Bucket privat; akses lintas pihak hanya via signed URL
/// setelah relasi percakapan terverifikasi (lihat [signedUrl]).
class ChatAttachmentStorageService {
  static const bucket = 'chat-attachments';

  final SupabaseClient? _clientOverride;

  ChatAttachmentStorageService({SupabaseClient? clientOverride})
      : _clientOverride = clientOverride;

  SupabaseClient? get _client =>
      _clientOverride ?? SupabaseService.instance?.client;

  bool get isOnline => _client != null;

  static String chatAttachmentPath(
    String senderId,
    String conversationId,
    String fileName,
  ) => StoragePathHelper.chatAttachmentPath(senderId, conversationId, fileName);

  static bool canCreateSignedUrl({
    required String path,
    required String requesterId,
    required bool relationVerified,
  }) => StoragePathHelper.canCreateSignedUrl(
        path: path,
        requesterId: requesterId,
        relationVerified: relationVerified,
      );

  /// Upload lampiran; mengembalikan path dalam-bucket.
  Future<String> upload({
    required String senderId,
    required String conversationId,
    required String fileName,
    required List<int> fileBytes,
  }) async {
    final client = _client;
    if (client == null) {
      throw Exception('Supabase belum terkonfigurasi (offline).');
    }
    final path = chatAttachmentPath(senderId, conversationId, fileName);
    await client.storage
        .from(bucket)
        .uploadBinary(path, Uint8List.fromList(fileBytes));
    return path;
  }

  /// Buat signed URL berumur pendek HANYA setelah relasi percakapan
  /// terverifikasi (relationVerified == true).
  Future<String> signedUrl({
    required String path,
    required String requesterId,
    required bool relationVerified,
    int expirySeconds = StoragePathHelper.defaultSignedUrlExpirySeconds,
  }) async {
    if (!canCreateSignedUrl(
      path: path,
      requesterId: requesterId,
      relationVerified: relationVerified,
    )) {
      throw Exception(
        'Signed URL ditolak: relasi percakapan belum terverifikasi.',
      );
    }
    final client = _client;
    if (client == null) {
      throw Exception('Supabase belum terkonfigurasi (offline).');
    }
    return client.storage.from(bucket).createSignedUrl(path, expirySeconds);
  }
}
