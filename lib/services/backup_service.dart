import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:motocare/data/database/database_helper.dart';
import 'package:motocare/data/models/report_model.dart';
import 'package:motocare/features/reports/report_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Hasil proses backup.
class BackupResult {
  final String zipPath;
  final int reportCount;
  final int missingReportCount;
  final List<String> missingReports;
  BackupResult({
    required this.zipPath,
    required this.reportCount,
    required this.missingReportCount,
    required this.missingReports,
  });
}

/// Layanan backup data MotoCare ke satu file ZIP (lokal/offline).
class BackupService {
  BackupService._();
  static final BackupService instance = BackupService._();

  final DatabaseHelper _dbHelper = DatabaseHelper.instance;
  final ReportStorage _storage = ReportStorage.instance;

  /// Membuat backup. Mengembalikan path file ZIP.
  /// [onProgress] menerima pesan status (opsional).
  Future<BackupResult> createBackup({
    void Function(String status)? onProgress,
  }) async {
    onProgress?.call('Menutup database...');
    // Tutup DB agar file tidak sedang ditulis (journal/WAL aman).
    await _dbHelper.closeDatabase();

    try {
      final dbPath = await _dbHelper.databasePath;
      final dbFile = File(dbPath);
      if (!await dbFile.exists()) {
        throw Exception('File database tidak ditemukan: $dbPath');
      }

      // Hash DB
      onProgress?.call('Menghitung checksum database...');
      final dbBytes = await dbFile.readAsBytes();
      final dbHash = sha256.convert(dbBytes).toString();
      final dbSize = dbBytes.length;

      // Buka DB read-only sementara untuk ambil metadata laporan SEMUA akun
      // (User dan Owner), tanpa filter user_id agar backup mencakup keseluruhan
      // data laporan yang tersimpan di database lokal.
      onProgress?.call('Membaca metadata laporan...');
      final db = await _dbHelper.reopenDatabase();
      List<ReportModel> allReports = [];
      try {
        final rows = await db.query(
          'reports',
          columns: [
            'id',
            'user_id',
            'title',
            'report_type',
            'file_path',
            'created_at',
            'start_date',
            'end_date',
          ],
          orderBy: 'created_at DESC',
        );
        allReports = rows.map((e) => ReportModel.fromMap(e)).toList();
      } catch (_) {
        allReports = [];
      }
      // Tutup lagi setelah query selesai (akan reopen di akhir proses).
      await _dbHelper.closeDatabase();

      // Kumpulkan file PDF yang akan dicadangkan berdasarkan file_path di DB.
      // Lokasi asli file diambil dari data database, dengan fallback ke folder
      // laporan aplikasi jika path di DB sudah tidak valid (misal berkas
      // dipindahkan). Tidak ada PDF asli yang dipindahkan atau dihapus.
      onProgress?.call('Mengumpulkan berkas PDF laporan...');
      final reportEntries = <Map<String, dynamic>>[];
      final missing = <String>[];
      final addedNames = <String>{};

      for (final report in allReports) {
        final fileName = p.basename(report.filePath);
        final candidates = <File>[];
        final direct = File(report.filePath);
        if (await direct.exists()) {
          candidates.add(direct);
        }
        // Fallback: cari basename di folder laporan aplikasi (penyimpanan internal).
        final appDirFile = File(
          '${(await _storage.reportsDirectory).path}/$fileName',
        );
        if (await appDirFile.exists() && appDirFile.path != direct.path) {
          candidates.add(appDirFile);
        }

        File? chosen;
        for (final c in candidates) {
          if (await c.exists()) {
            chosen = c;
            break;
          }
        }

        if (chosen == null) {
          missing.add(fileName);
          debugPrint(
            'Backup: PDF tidak ditemukan untuk $fileName (db path: ${report.filePath})',
          );
          continue;
        }

        // Hindari duplikasi nama berkas di ZIP.
        if (addedNames.contains(fileName)) {
          continue;
        }
        addedNames.add(fileName);

        final bytes = await chosen.readAsBytes();
        reportEntries.add({
          'fileName': fileName,
          'sha256': sha256.convert(bytes).toString(),
          'size': bytes.length,
          'dbFilePath': report.filePath,
          'actualFilePath': chosen.path,
        });
      }

      // Manifest
      // dbVersion HARUS selaras dengan DatabaseHelper._initDB (v8 saat ini).
      // Nilai ini dipakai RestoreService untuk memvalidasi kompatibilitas.
      final manifest = {
        'app': 'MotoCare',
        'dbVersion': 8,
        'createdAt': DateTime.now().toIso8601String(),
        'dbName': 'motocare.db',
        'dbSha256': dbHash,
        'dbSize': dbSize,
        'reportCount': reportEntries.length,
        'reports': reportEntries,
        'missingReports': missing,
      };

      if (missing.isNotEmpty) {
        debugPrint('Backup: PDF hilang: $missing');
      }

      onProgress?.call('Menyusun arsip ZIP...');
      final archive = Archive();
      // manifest.json
      final manifestBytes = utf8.encode(jsonEncode(manifest));
      archive.addFile(
        ArchiveFile('manifest.json', manifestBytes.length, manifestBytes),
      );
      // motocare.db
      archive.addFile(ArchiveFile('motocare.db', dbBytes.length, dbBytes));
      // reports/*
      for (final entry in reportEntries) {
        final fileName = entry['fileName'] as String;
        final actualPath = entry['actualFilePath'] as String;
        final bytes = await File(actualPath).readAsBytes();
        archive.addFile(ArchiveFile('reports/$fileName', bytes.length, bytes));
      }

      onProgress?.call('Menulis file ZIP...');
      final encoded = ZipEncoder().encode(archive);
      if (encoded == null) {
        throw Exception('Gagal membuat arsip ZIP.');
      }
      final zipBytes = Uint8List.fromList(encoded);

      // Simpan ke temporary lalu user pilih lokasi via file_picker.
      final tmpDir = await getTemporaryDirectory();
      final ts = _timestamp();
      final defaultName = 'MotoCare_Backup_$ts.zip';
      final tmpFile = File(p.join(tmpDir.path, defaultName));
      await tmpFile.writeAsBytes(zipBytes);

      // Minta user memilih lokasi penyimpanan.
      final savePath = await FilePicker.platform.saveFile(
        dialogTitle: 'Simpan Backup MotoCare',
        fileName: defaultName,
        type: FileType.custom,
        allowedExtensions: ['zip'],
        bytes: zipBytes,
      );

      String finalPath;
      if (savePath != null && savePath.isNotEmpty) {
        finalPath = savePath;
        // Pastikan file tersimpan (beberapa platform sudah via bytes).
        final f = File(finalPath);
        if (!await f.exists()) {
          await f.writeAsBytes(zipBytes);
        }
      } else {
        // User membatalkan dialog — simpan di temp, laporkan path.
        finalPath = tmpFile.path;
      }

      onProgress?.call('Selesai.');

      // Reopen DB agar aplikasi tetap berfungsi.
      await _dbHelper.reopenDatabase();

      return BackupResult(
        zipPath: finalPath,
        reportCount: reportEntries.length,
        missingReportCount: missing.length,
        missingReports: missing,
      );
    } catch (e) {
      // Pastikan DB dibuka kembali meskipun gagal.
      try {
        await _dbHelper.reopenDatabase();
      } catch (_) {}
      rethrow;
    }
  }

  String _timestamp() {
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}${two(now.second)}';
  }
}
