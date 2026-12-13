/// Daftar jenis perawatan canonical untuk seluruh aplikasi.
///
/// Nilai disimpan ke SQLite memakai nama Indonesia. Data lama yang masih
/// memakai nama Inggris dipetakan ke nama Indonesia saat ditampilkan dan
/// dicari, sehingga riwayat lama tidak rusak dan tidak perlu dimigrasi.
class ServiceTypes {
  static const List<String> all = [
    "Ganti Oli",
    "Servis Rem",
    "Perawatan Rantai",
    "Inspeksi Umum",
    "Ganti Ban",
    "Lainnya",
  ];

  static const Map<String, String> _legacyAliases = {
    "Oil Change": "Ganti Oli",
    "Brake Service": "Servis Rem",
    "Chain Maintenance": "Perawatan Rantai",
    "General Inspection": "Inspeksi Umum",
    "Tire Replacement": "Ganti Ban",
    "Other": "Lainnya",
  };

  /// Mengubah nilai lama (Inggris) menjadi nama canonical (Indonesia).
  static String canonical(String raw) {
    return _legacyAliases[raw] ?? raw;
  }

  /// Semua nilai yang mungkin tersimpan untuk satu jenis canonical.
  static List<String> variantsOf(String canonicalType) {
    final variants = <String>[canonicalType];
    for (final entry in _legacyAliases.entries) {
      if (entry.value == canonicalType) variants.add(entry.key);
    }
    return variants;
  }
}
