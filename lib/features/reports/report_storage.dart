import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// Penyimpanan PDF di penyimpanan internal aplikasi (documents dir),
/// bukan temporary directory, agar file tetap ada setelah aplikasi ditutup
/// atau perangkat di-restart.
class ReportStorage {
  static final ReportStorage instance = ReportStorage._init();

  ReportStorage._init();

  /// Mengembalikan direktori khusus aplikasi untuk menyimpan laporan.
  Future<Directory> get reportsDirectory async {
    final appDir = await getApplicationDocumentsDirectory();
    final dir = Directory('${appDir.path}/reports');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Simpan bytes PDF ke penyimpanan internal dan kembalikan path-nya.
  Future<String> savePdf(Uint8List bytes, String fileName) async {
    final dir = await reportsDirectory;
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(bytes);
    return file.path;
  }

  /// Hapus file PDF dari penyimpanan internal.
  Future<void> deletePdf(String filePath) async {
    try {
      final file = File(filePath);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Abaikan kesalahan penghapusan file; metadata di DB yang diubah.
    }
  }

  /// Cek apakah file PDF masih ada di penyimpanan internal.
  Future<bool> exists(String filePath) async {
    try {
      return await File(filePath).exists();
    } catch (_) {
      return false;
    }
  }
}
