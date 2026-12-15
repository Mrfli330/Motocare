import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

Future<void> main() async {
  await integrationDriver(
    responseDataCallback: (Map<String, dynamic>? data) async {
      final shots = data?['shots'];
      if (shots is Map<String, dynamic>) {
        final outDir = Directory(
          r'C:\Users\08zak\.gemini\antigravity\brain\95620c5f-7fa2-44dd-ab86-5a2ded40df54\scratch\e2e_shots',
        );
        await outDir.create(recursive: true);
        for (final entry in shots.entries) {
          final bytes = base64Decode(entry.value as String);
          final file = File('${outDir.path}\\${entry.key}');
          await file.writeAsBytes(bytes, flush: true);
        }
      }
    },
  );
}
