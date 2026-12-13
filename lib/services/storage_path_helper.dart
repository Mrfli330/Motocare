/// Helper pembangun path Storage (Supabase) berdasarkan konvensi proposal ISSUE-04.
///
/// Aturan: segmen pertama path = id pengguna (userId/ownerId/senderId)
/// supaya cocok dengan policy Storage folder-owner.
/// Path ini adalah path di *dalam* bucket, bukan termasuk nama bucket itu sendiri.
class StoragePathHelper {
  StoragePathHelper._();

  static String avatarPath(String userId, String fileName) =>
      '$userId/$fileName';

  static String workshopImagePath(String ownerId, String fileName) =>
      '$ownerId/$fileName';

  static String damageReportPath(
    String userId,
    String serviceRequestId,
    String fileName,
  ) => '$userId/$serviceRequestId/$fileName';

  static String repairEvidencePath(
    String ownerId,
    String serviceRequestId,
    String fileName,
  ) => '$ownerId/$serviceRequestId/$fileName';

  static String chatAttachmentPath(
    String senderId,
    String conversationId,
    String fileName,
  ) => '$senderId/$conversationId/$fileName';

  /// Apakah segmen pertama path adalah id [userId] pemanggil.
  /// Digunakan untuk memeriksa authorization sebelum membuat signed URL.
  static bool isFirstSegmentOwnedBy(String path, String userId) {
    if (path.isEmpty || !path.contains('/')) return false;
    return path.split('/').first == userId;
  }

  /// Guard: apakah signed URL untuk [path] boleh diberikan kepada
  /// [requesterId] setelah verifikasi relasi transaksi.
  ///
  /// - [relationVerified]: hasil verifikasi RLS/relasi (true hanya bila
  ///   [requesterId] benar-benar peserta transaksi terkait).
  /// - [requesterId]: id pihak yang meminta signed URL.
  /// - [path]: path dalam-bucket yang akan di-sign.
  ///
  /// Return `true` HANYA jika [relationVerified] == true, [requesterId]
  /// tidak kosong, dan [path] tidak kosong. Signed URL berumur pendek
  /// (lihat [defaultSignedUrlExpirySeconds]).
  static bool canCreateSignedUrl({
    required String path,
    required String requesterId,
    required bool relationVerified,
  }) {
    if (path.isEmpty) return false;
    if (requesterId.isEmpty) return false;
    if (!relationVerified) return false;
    return true;
  }

  /// Umur default signed URL dalam detik (300 detik = 5 menit).
  static const int defaultSignedUrlExpirySeconds = 300;
}
