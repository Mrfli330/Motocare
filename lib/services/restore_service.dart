import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:motocare/data/database/database_helper.dart';
import 'package:motocare/features/reports/report_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Hasil proses restore.
class RestoreResult {
  final bool success;
  final String message;
  final String? safetyBackupPath;

  const RestoreResult({
    required this.success,
    required this.message,
    this.safetyBackupPath,
  });
}

/// Layanan restore data MotoCare dari satu file ZIP backup.
class RestoreService {
  RestoreService._();
  static final RestoreService instance = RestoreService._();

  // Versi database saat ini (harus selaras dengan DatabaseHelper._initDB).
  static const int _currentDbVersion = 8;
  static const String _appName = 'MotoCare';
  static const String _dbFileName = 'motocare.db';

  // Prefix direktori safety backup di temporary directory.
  static const String _safetyBackupPrefix = 'motocare_restore_safety_';

  // Kunci sesi yang hanya boleh dihapus oleh proses restore.
  static const List<String> _sessionKeys = [
    'session_user_id',
    'session_user_role',
    'session_user_roles',
    'session_user_email',
    'session_active_mode',
  ];

  final DatabaseHelper _dbHelper = DatabaseHelper.instance;
  final ReportStorage _storage = ReportStorage.instance;

  ArchiveFile? _findFile(List<ArchiveFile> files, String name) {
    for (final f in files) {
      if (f.name == name) return f;
    }
    return null;
  }

  /// Memilih file ZIP backup melalui FilePicker.
  /// Mengembalikan null jika pengguna membatalkan dialog.
  Future<File?> pickBackupFile() async {
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: 'Pilih File Backup MotoCare',
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );
    if (result == null ||
        result.files.isEmpty ||
        result.files.single.path == null) {
      return null;
    }
    return File(result.files.single.path!);
  }

  /// Membaca dan mengurai manifest.json dari ZIP backup.
  /// Melempar Exception jika file tidak ditemukan atau manifest tidak bisa dibaca.
  Future<Map<String, dynamic>> readManifestFromZip(File zipFile) async {
    if (!await zipFile.exists()) {
      throw Exception('File backup tidak ditemukan.');
    }
    final archive = ZipDecoder().decodeBytes(await zipFile.readAsBytes());
    final manifestFile = _findFile(archive.files, 'manifest.json');
    if (manifestFile == null || manifestFile.content == null) {
      throw Exception('manifest.json tidak ditemukan dalam backup.');
    }
    final json = utf8.decode(manifestFile.content!);
    final decoded = jsonDecode(json);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('manifest.json tidak valid.');
    }
    return decoded;
  }

  /// Memvalidasi isi manifest. Melempar Exception jika tidak valid.
  void validateManifest(Map<String, dynamic> manifest) {
    if (manifest['app'] != _appName) {
      throw Exception('Ini bukan file backup MotoCare.');
    }

    final dbVersion = manifest['dbVersion'];
    if (dbVersion == null) {
      throw Exception('Versi database tidak tercatat dalam manifest.');
    }
    final version = int.tryParse(dbVersion.toString());
    if (version == null) {
      throw Exception('Versi database dalam manifest tidak valid.');
    }
    if (version > _currentDbVersion) {
      throw Exception(
        'Versi database backup ($version) lebih baru dari versi aplikasi ($_currentDbVersion).',
      );
    }
  }

  /// Memvalidasi semua entri ZIP agar tidak ada path berbahaya (zip-slip).
  /// Melempar Exception jika ada entri dengan path absolut atau mengandung '..'.
  void validateZipEntries(List<ArchiveFile> files) {
    for (final file in files) {
      final name = file.name;
      if (p.isAbsolute(name) || name.startsWith('/') || name.contains('..')) {
        throw Exception('Entri ZIP memiliki path berbahaya: $name');
      }
    }
  }

  /// Memvalidasi tidak ada file PDF duplikat dalam manifest.
  /// Melempar Exception jika ada dua entri dengan fileName yang sama,
  /// agar tidak terjadi tertimpa file saat dipulihkan.
  void validateNoDuplicateReports(List<dynamic> reports) {
    final seen = <String>{};
    for (final entry in reports) {
      if (entry is! Map) continue;
      final fileName = entry['fileName'] as String?;
      if (fileName == null || fileName.isEmpty) continue;
      if (!seen.add(fileName)) {
        throw Exception('Nama file PDF duplikat dalam manifest: $fileName');
      }
    }
  }

  /// Membersihkan safety backup lama (selain [keepPath]) yang tersimpan di
  /// temporary directory. Dipanggil setelah restore sukses untuk mencegah
  /// penumpukan file cadangan. Tidak mengubah safety backup terbaru.
  Future<void> cleanupOldSafetyBackups({String? keepPath}) async {
    try {
      final tmpDir = await getTemporaryDirectory();
      final dir = Directory(tmpDir.path);
      if (!await dir.exists()) return;
      await for (final entity in dir.list()) {
        if (entity is! Directory) continue;
        if (!entity.path.startsWith('${tmpDir.path}/$_safetyBackupPrefix')) {
          continue;
        }
        if (keepPath != null && entity.path == keepPath) continue;
        try {
          await entity.delete(recursive: true);
        } catch (_) {
          // Abaikan kesalahan penghapusan safety backup lama.
        }
      }
    } catch (_) {
      // Abaikan kesalahan seluruh proses pembersihan.
    }
  }

  /// Ekstrak isi file motocare.db dari ZIP.
  /// Melempar Exception jika file tidak ada dalam ZIP.
  Future<Uint8List> extractDbFromZip(List<ArchiveFile> files) async {
    final dbFile = _findFile(files, _dbFileName);
    if (dbFile == null || dbFile.content == null) {
      throw Exception('File $_dbFileName tidak ditemukan dalam backup.');
    }
    return Uint8List.fromList(dbFile.content!);
  }

  /// Verifikasi SHA-256 database yang diekstrak terhadap manifest.
  void verifyDbChecksum(Uint8List dbBytes, Map<String, dynamic> manifest) {
    final expected = manifest['dbSha256'] as String?;
    if (expected == null || expected.isEmpty) {
      throw Exception('Checksum database tidak tercatat dalam manifest.');
    }
    final actual = sha256.convert(dbBytes).toString();
    if (actual != expected) {
      throw Exception(
        'Checksum database tidak cocok. File backup mungkin rusak.',
      );
    }
  }

  /// Verifikasi SHA-256 dan ukuran seluruh PDF yang tercatat dalam manifest
  /// terhadap isi ZIP. Melempar Exception jika tidak cocok atau file hilang.
  void verifyPdfChecksums(List<ArchiveFile> files, List<dynamic> reports) {
    final byName = <String, ArchiveFile>{};
    for (final file in files) {
      byName['reports/${p.basename(file.name)}'] = file;
    }

    for (final entry in reports) {
      if (entry is! Map) continue;
      final fileName = entry['fileName'] as String?;
      if (fileName == null || fileName.isEmpty) continue;
      final key = 'reports/$fileName';
      final file = byName[key];
      if (file == null || file.content == null) {
        throw Exception('File PDF tidak ditemukan dalam backup: $fileName');
      }
      final bytes = Uint8List.fromList(file.content!);
      final expectedSha = entry['sha256'] as String?;
      if (expectedSha != null && expectedSha.isNotEmpty) {
        final actualSha = sha256.convert(bytes).toString();
        if (actualSha != expectedSha) {
          throw Exception('Checksum PDF tidak cocok: $fileName');
        }
      }
      final expectedSize = entry['size'] as int?;
      if (expectedSize != null && bytes.length != expectedSize) {
        throw Exception('Ukuran PDF tidak cocok: $fileName');
      }
    }
  }

  /// Memproses restore dari file ZIP yang dipilih pengguna.
  /// Selalu mengembalikan RestoreResult (tidak melempar ke luar) sehingga
  /// pemanggil dapat menampilkan pesan ke pengguna.
  Future<RestoreResult> restoreFromZip(File zipFile) async {
    String? safetyPath;
    Archive? archive;
    Map<String, dynamic>? manifest;
    Uint8List? dbBytes;

    try {
      if (!await zipFile.exists()) {
        return const RestoreResult(
          success: false,
          message: 'File backup tidak ditemukan.',
        );
      }

      // 1. Baca ZIP dan validasi struktur dasar.
      //    ZIP yang rusak/corrupt akan dilempar oleh ZipDecoder.
      try {
        archive = ZipDecoder().decodeBytes(await zipFile.readAsBytes());
      } catch (_) {
        throw Exception('File ZIP rusak atau tidak valid.');
      }
      validateZipEntries(archive.files);

      // 2. Baca dan validasi manifest.
      manifest = await readManifestFromZip(zipFile);
      validateManifest(manifest);

      // 3. Ekstrak database dan verifikasi checksum.
      dbBytes = await extractDbFromZip(archive.files);
      verifyDbChecksum(dbBytes, manifest);

      // 4. Verifikasi checksum PDF yang tercatat dalam manifest.
      final reports = manifest['reports'];
      if (reports is List) {
        validateNoDuplicateReports(reports);
        verifyPdfChecksums(archive.files, reports);
      }

      // 5. Buat safety backup sebelum mengubah data apa pun.
      safetyPath = await _createSafetyBackup();

      // 6. Tutup koneksi database agar file dapat diganti dengan aman.
      await _dbHelper.closeDatabase();

      // 7. Ganti database lama dengan database dari ZIP.
      await _replaceDatabase(dbBytes);

      // 8. Pulihkan PDF ke folder laporan aplikasi.
      await _restorePdfs(archive.files, manifest);

      // 9. Buka kembali database dan perbaiki referensi file_path laporan.
      await _dbHelper.reopenDatabase();
      await _fixReportFilePaths(manifest);

      // 10. Pemeriksaan integritas setelah restore.
      await _verifyDatabase();

      // 11. Hapus hanya kunci sesi MotoCare.
      await _clearSession();

      // 12. Bersihkan safety backup lama (jaga yang terbaru).
      await cleanupOldSafetyBackups(keepPath: safetyPath);

      return RestoreResult(
        success: true,
        message: 'Restore berhasil. Silakan login kembali.',
        safetyBackupPath: safetyPath,
      );
    } catch (e) {
      // Rollback ke keadaan sebelum restore.
      await _rollback(safetyPath);
      return RestoreResult(
        success: false,
        message: 'Restore gagal: $e. Data lama telah dikembalikan.',
        safetyBackupPath: safetyPath,
      );
    }
  }

  // -------------------------------------------------------------------------
  // Safety backup & rollback
  // -------------------------------------------------------------------------

  Future<String> _createSafetyBackup() async {
    final timestamp = _timestamp();
    final safetyDir = Directory(
      '${(await getTemporaryDirectory()).path}/motocare_restore_safety_$timestamp',
    );
    await safetyDir.create(recursive: true);

    // Salin database beserta WAL/SHM jika ada.
    final dbPath = await _dbHelper.databasePath;
    final dbFile = File(dbPath);
    if (await dbFile.exists()) {
      await dbFile.copy('${safetyDir.path}/$_dbFileName');
    }
    for (final ext in const ['-wal', '-shm']) {
      final sidecar = File('$dbPath$ext');
      if (await sidecar.exists()) {
        await sidecar.copy('${safetyDir.path}/$_dbFileName$ext');
      }
    }

    // Salin seluruh PDF laporan saat ini.
    final reportsDir = await _storage.reportsDirectory;
    final safetyReports = Directory('${safetyDir.path}/reports');
    await safetyReports.create(recursive: true);
    if (await reportsDir.exists()) {
      await for (final entity in reportsDir.list()) {
        if (entity is File) {
          await entity.copy('${safetyReports.path}/${p.basename(entity.path)}');
        }
      }
    }

    return safetyDir.path;
  }

  Future<void> _replaceDatabase(Uint8List dbBytes) async {
    final dbPath = await _dbHelper.databasePath;
    final dbFile = File(dbPath);
    await dbFile.writeAsBytes(dbBytes);
    // Hapus sisi sisi WAL/SHM lama agar tidak ada journal yang menunggu.
    for (final ext in const ['-wal', '-shm']) {
      final sidecar = File('$dbPath$ext');
      if (await sidecar.exists()) {
        await sidecar.delete();
      }
    }
  }

  Future<void> _restorePdfs(
    List<ArchiveFile> files,
    Map<String, dynamic> manifest,
  ) async {
    final reportsDir = await _storage.reportsDirectory;
    if (!await reportsDir.exists()) {
      await reportsDir.create(recursive: true);
    }

    final reports = manifest['reports'];
    if (reports is! List) return;

    for (final entry in reports) {
      if (entry is! Map) continue;
      final fileName = entry['fileName'] as String?;
      if (fileName == null || fileName.isEmpty) continue;
      final key = 'reports/$fileName';
      final file = _findFile(files, key);
      if (file == null || file.content == null) continue;
      final bytes = Uint8List.fromList(file.content!);
      final out = File('${reportsDir.path}/$fileName');
      await out.writeAsBytes(bytes);
    }
  }

  /// Memperbaiki kolom `file_path` pada tabel reports setelah restore.
  /// Manifest tidak menyimpan id baris database, jadi pencocokan dilakukan
  /// berdasarkan nama file (basename) terhadap baris reports yang ada di
  /// database hasil restore.
  Future<void> _fixReportFilePaths(Map<String, dynamic> manifest) async {
    final reports = manifest['reports'];
    if (reports is! List) return;

    final reportsDir = await _storage.reportsDirectory;
    final db = await _dbHelper.database;

    // Kumpulkan basename -> path baru.
    final newPathByName = <String, String>{};
    for (final entry in reports) {
      if (entry is! Map) continue;
      final fileName = entry['fileName'] as String?;
      if (fileName == null || fileName.isEmpty) continue;
      newPathByName[fileName] = p.join(reportsDir.path, fileName);
    }
    if (newPathByName.isEmpty) return;

    // Ambil semua baris reports, lalu perbarui yang basename-nya cocok.
    final rows = await db.query('reports', columns: ['id', 'file_path']);
    for (final row in rows) {
      final id = row['id'];
      final oldPath = row['file_path'] as String?;
      if (id == null || oldPath == null || oldPath.isEmpty) continue;
      final newPath = newPathByName[p.basename(oldPath)];
      if (newPath == null) continue;
      await db.update(
        'reports',
        {'file_path': newPath},
        where: 'id = ?',
        whereArgs: [id],
      );
    }
  }

  Future<void> _verifyDatabase() async {
    final db = await _dbHelper.database;

    final integrity = await db.rawQuery('PRAGMA integrity_check');
    if (integrity.isEmpty ||
        (integrity.first['integrity_check'] as String?) != 'ok') {
      throw Exception('Integritas database gagal setelah restore.');
    }

    final fkCheck = await db.rawQuery('PRAGMA foreign_key_check');
    if (fkCheck.isNotEmpty) {
      throw Exception(
        'Constraint kunci asing tidak terpenuhi setelah restore.',
      );
    }

    // Pastikan tabel inti masih bisa dibaca.
    final tables = [
      'users',
      'reports',
      'maintenance_records',
      'inventory',
      'stock_transactions',
      'reminders',
    ];
    for (final table in tables) {
      await db.query(table, limit: 1);
    }
  }

  Future<void> _clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in _sessionKeys) {
      await prefs.remove(key);
    }
  }

  Future<void> _rollback(String? safetyPath) async {
    if (safetyPath == null) return;
    try {
      final safetyDir = Directory(safetyPath);
      if (!await safetyDir.exists()) return;

      // Kembalikan database dan sisi sisi WAL/SHM.
      await _dbHelper.closeDatabase();
      final dbPath = await _dbHelper.databasePath;
      final safetyDb = File('${safetyDir.path}/$_dbFileName');
      if (await safetyDb.exists()) {
        await safetyDb.copy(dbPath);
      }
      for (final ext in const ['-wal', '-shm']) {
        final sidecar = File('$dbPath$ext');
        if (await sidecar.exists()) {
          await sidecar.delete();
        }
        final safetySidecar = File('${safetyDir.path}/$_dbFileName$ext');
        if (await safetySidecar.exists()) {
          await safetySidecar.copy('$dbPath$ext');
        }
      }

      // Kembalikan folder PDF sebelumnya.
      final reportsDir = await _storage.reportsDirectory;
      if (await reportsDir.exists()) {
        await reportsDir.delete(recursive: true);
      }
      await reportsDir.create(recursive: true);
      final safetyReports = Directory('${safetyDir.path}/reports');
      if (await safetyReports.exists()) {
        await for (final entity in safetyReports.list()) {
          if (entity is File) {
            await entity.copy('${reportsDir.path}/${p.basename(entity.path)}');
          }
        }
      }

      await _dbHelper.reopenDatabase();
    } catch (_) {
      // Jika rollback sendiri gagal, biarkan aplikasi coba buka DB kembali.
      try {
        await _dbHelper.reopenDatabase();
      } catch (__) {}
    }
  }

  String _timestamp() {
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}${two(now.second)}';
  }
}
