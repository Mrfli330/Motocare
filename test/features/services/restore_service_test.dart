import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/services/restore_service.dart';

void main() {
  group('RestoreService validation', () {
    final service = RestoreService.instance;

    test('validateManifest rejects wrong app name', () {
      expect(
        () => service.validateManifest({'app': 'OtherApp', 'dbVersion': 6}),
        throwsException,
      );
    });

    test('validateManifest rejects missing dbVersion', () {
      expect(
        () => service.validateManifest({'app': 'MotoCare'}),
        throwsException,
      );
    });

    test('validateManifest rejects non-numeric dbVersion', () {
      expect(
        () => service.validateManifest({'app': 'MotoCare', 'dbVersion': 'abc'}),
        throwsException,
      );
    });

    test('validateManifest rejects newer db version', () {
      expect(
        () => service.validateManifest({'app': 'MotoCare', 'dbVersion': 9}),
        throwsException,
      );
    });

    test('validateManifest accepts current db version', () {
      expect(
        () => service.validateManifest({'app': 'MotoCare', 'dbVersion': 8}),
        returnsNormally,
      );
    });

    test('validateZipEntries rejects absolute path', () {
      expect(
        () => service.validateZipEntries([
          ArchiveFile('/etc/passwd', 1, [0]),
        ]),
        throwsException,
      );
    });

    test('validateZipEntries rejects parent directory traversal', () {
      expect(
        () => service.validateZipEntries([
          ArchiveFile('../outside.zip', 1, [0]),
        ]),
        throwsException,
      );
    });

    test('validateZipEntries accepts normal paths', () {
      expect(
        () => service.validateZipEntries([
          ArchiveFile('manifest.json', 1, [0]),
          ArchiveFile('motocare.db', 1, [0]),
          ArchiveFile('reports/report_a.pdf', 1, [0]),
        ]),
        returnsNormally,
      );
    });

    test('verifyDbChecksum rejects mismatched checksum', () {
      final bytes = Uint8List.fromList([1, 2, 3]);
      expect(
        () => service.verifyDbChecksum(bytes, {'dbSha256': 'deadbeef'}),
        throwsException,
      );
    });

    test('verifyDbChecksum rejects missing checksum', () {
      final bytes = Uint8List.fromList([1, 2, 3]);
      expect(() => service.verifyDbChecksum(bytes, {}), throwsException);
    });

    test('verifyPdfChecksums rejects missing file in zip', () {
      expect(
        () => service.verifyPdfChecksums([], [
          {'fileName': 'missing.pdf', 'sha256': 'x', 'size': 1},
        ]),
        throwsException,
      );
    });

    test('verifyPdfChecksums rejects mismatched checksum', () {
      final file = ArchiveFile(
        'reports/report_a.pdf',
        3,
        Uint8List.fromList([1, 2, 3]),
      );
      expect(
        () => service.verifyPdfChecksums(
          [file],
          [
            {'fileName': 'report_a.pdf', 'sha256': 'wrong', 'size': 3},
          ],
        ),
        throwsException,
      );
    });

    test('verifyPdfChecksums rejects mismatched size', () {
      final file = ArchiveFile(
        'reports/report_a.pdf',
        3,
        Uint8List.fromList([1, 2, 3]),
      );
      expect(
        () => service.verifyPdfChecksums(
          [file],
          [
            {
              'fileName': 'report_a.pdf',
              'sha256': '039058c6f2c0cb492c533b0a4d14ef77cc0f78abccced5287d84a1a2011cfb81',
              'size': 999,
            },
          ],
        ),
        throwsException,
      );
    });

    test('verifyPdfChecksums passes for valid entry', () {
      final bytes = Uint8List.fromList([1, 2, 3]);
      final file = ArchiveFile('reports/report_a.pdf', 3, bytes);
      expect(
        () => service.verifyPdfChecksums(
          [file],
          [
            {
              'fileName': 'report_a.pdf',
              'sha256': '039058c6f2c0cb492c533b0a4d14ef77cc0f78abccced5287d84a1a2011cfb81',
              'size': 3,
            },
          ],
        ),
        returnsNormally,
      );
    });

    test('validateNoDuplicateReports rejects duplicate fileName', () {
      expect(
        () => service.validateNoDuplicateReports([
          {'fileName': 'dup.pdf', 'sha256': 'a', 'size': 1},
          {'fileName': 'dup.pdf', 'sha256': 'b', 'size': 1},
        ]),
        throwsException,
      );
    });

    test('validateNoDuplicateReports accepts unique fileNames', () {
      expect(
        () => service.validateNoDuplicateReports([
          {'fileName': 'a.pdf', 'sha256': 'a', 'size': 1},
          {'fileName': 'b.pdf', 'sha256': 'b', 'size': 1},
        ]),
        returnsNormally,
      );
    });

    test('validateNoDuplicateReports ignores non-map entries', () {
      expect(
        () => service.validateNoDuplicateReports([
          'not-a-map',
          {'fileName': 'a.pdf', 'sha256': 'a', 'size': 1},
        ]),
        returnsNormally,
      );
    });

    test('extractDbFromZip throws when db missing', () {
      expect(
        () => service.extractDbFromZip([
          ArchiveFile('manifest.json', 1, [0]),
        ]),
        throwsException,
      );
    });

    test('readManifestFromZip throws when manifest missing', () async {
      final archive = Archive();
      archive.addFile(ArchiveFile('motocare.db', 3, [1, 2, 3]));
      final bytes = ZipEncoder().encode(archive);
      final tmp = File(
        '${Directory.systemTemp.path}/restore_test_nomanifest.zip',
      );
      await tmp.writeAsBytes(bytes!);
      addTearDown(() async {
        if (await tmp.exists()) await tmp.delete();
      });
      expect(() => service.readManifestFromZip(tmp), throwsException);
    });

    test('readManifestFromZip throws on invalid JSON manifest', () async {
      final archive = Archive();
      archive.addFile(ArchiveFile('manifest.json', 1, utf8.encode('not-json')));
      archive.addFile(ArchiveFile('motocare.db', 3, [1, 2, 3]));
      final bytes = ZipEncoder().encode(archive);
      final tmp = File('${Directory.systemTemp.path}/restore_test_badjson.zip');
      await tmp.writeAsBytes(bytes!);
      addTearDown(() async {
        if (await tmp.exists()) await tmp.delete();
      });
      expect(() => service.readManifestFromZip(tmp), throwsException);
    });

    test('readManifestFromZip throws on non-map manifest', () async {
      final archive = Archive();
      archive.addFile(ArchiveFile('manifest.json', 2, utf8.encode('[1, 2]')));
      archive.addFile(ArchiveFile('motocare.db', 3, [1, 2, 3]));
      final bytes = ZipEncoder().encode(archive);
      final tmp = File('${Directory.systemTemp.path}/restore_test_nonmap.zip');
      await tmp.writeAsBytes(bytes!);
      addTearDown(() async {
        if (await tmp.exists()) await tmp.delete();
      });
      expect(() => service.readManifestFromZip(tmp), throwsException);
    });

    test('readManifestFromZip returns valid manifest', () async {
      final manifest = {'app': 'MotoCare', 'dbVersion': 6, 'dbSha256': 'abc'};
      final archive = Archive();
      archive.addFile(
        ArchiveFile(
          'manifest.json',
          utf8.encode(jsonEncode(manifest)).length,
          utf8.encode(jsonEncode(manifest)),
        ),
      );
      archive.addFile(ArchiveFile('motocare.db', 3, [1, 2, 3]));
      final bytes = ZipEncoder().encode(archive);
      final tmp = File('${Directory.systemTemp.path}/restore_test_valid.zip');
      await tmp.writeAsBytes(bytes!);
      addTearDown(() async {
        if (await tmp.exists()) await tmp.delete();
      });
      final result = await service.readManifestFromZip(tmp);
      expect(result['app'], 'MotoCare');
      expect(result['dbVersion'], 6);
    });

    test('restoreFromZip returns failure for corrupt zip bytes', () async {
      final tmp = File('${Directory.systemTemp.path}/restore_test_corrupt.zip');
      await tmp.writeAsBytes([0, 1, 2, 3, 4, 5, 6, 7]);
      addTearDown(() async {
        if (await tmp.exists()) await tmp.delete();
      });
      final result = await service.restoreFromZip(tmp);
      expect(result.success, isFalse);
      expect(result.safetyBackupPath, isNull);
    });

    test('restoreFromZip returns failure for non-existent file', () async {
      final tmp = File('${Directory.systemTemp.path}/restore_test_missing.zip');
      final result = await service.restoreFromZip(tmp);
      expect(result.success, isFalse);
    });
  });
}
