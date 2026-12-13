import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/utils/formatters.dart';

/// Layar pratinjau dokumen Word (.docx) Laporan Bengkel Owner.
///
/// Membaca isi asli [docxBytes] (word/document.xml dari arsip DOCX) dan
/// menampilkannya sebagai teks/baris sehingga pratinjau bukan judul samar saja.
class WorkshopWordPreviewScreen extends StatelessWidget {
  final Uint8List docxBytes;
  final UserModel owner;
  final DateTime? startDate;
  final DateTime? endDate;

  const WorkshopWordPreviewScreen({
    super.key,
    required this.docxBytes,
    required this.owner,
    this.startDate,
    this.endDate,
  });

  /// Ekstrak baris/teks dari word/document.xml.
  /// Setiap hasil adalah daftar sel; daftar tunggal = paragraf biasa.
  List<List<String>> _extractBlocks(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);
    final docFile = archive.findFile('word/document.xml');
    if (docFile == null) return const [];
    final xml = utf8.decode(docFile.content as List<int>);

    final blocks = <List<String>>[];

    // Baris tabel w:tr -> sel-sel w:tc.
    final rowRe = RegExp(r'<w:tr[^>]*>.*?</w:tr>', dotAll: true);
    for (final m in rowRe.allMatches(xml)) {
      final row = m.group(0)!;
      final cells = <String>[];
      final tcRe = RegExp(r'<w:tc[^>]*>.*?</w:tc>', dotAll: true);
      for (final tc in tcRe.allMatches(row)) {
        final cell = tc.group(0)!;
        final texts = <String>[];
        final tRe = RegExp(r'<w:t[^>]*>([^<]*)</w:t>');
        for (final tm in tRe.allMatches(cell)) {
          texts.add(tm.group(1)!);
        }
        final cellText = texts.join();
        if (cellText.isNotEmpty) cells.add(cellText);
      }
      if (cells.isNotEmpty) blocks.add(cells);
    }

    // Paragraf non-tabel (w:p tanpa w:tc).
    final paraRe = RegExp(r'<w:p\b[^>]*>.*?</w:p>', dotAll: true);
    for (final m in paraRe.allMatches(xml)) {
      final para = m.group(0)!;
      if (para.contains('<w:tc')) continue;
      final texts = <String>[];
      final tRe = RegExp(r'<w:t[^>]*>([^<]*)</w:t>');
      for (final tm in tRe.allMatches(para)) {
        texts.add(tm.group(1)!);
      }
      final paraText = texts.join();
      if (paraText.isNotEmpty) blocks.add([paraText]);
    }

    return blocks;
  }

  @override
  Widget build(BuildContext context) {
    final hasPeriod = startDate != null || endDate != null;
    final blocks = _extractBlocks(docxBytes);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pratinjau Word'),
        backgroundColor: const Color(0xFF1E3A8A),
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Laporan Analisis Bengkel (Word)',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E3A8A),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text('Pemilik: ${owner.fullName}'),
                  if (hasPeriod)
                    Text(
                      'Periode: ${startDate != null ? Formatters.formatDate(startDate!.toIso8601String()) : 'Awal'} s/d ${endDate != null ? Formatters.formatDate(endDate!.toIso8601String()) : 'Sekarang'}',
                    ),
                  const SizedBox(height: 12),
                  Text(
                    '${blocks.length} baris/paragraf ditemukan pada dokumen.',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: blocks.isEmpty
                  ? const Center(
                      child: Text('Tidak ada konten yang dapat ditampilkan.'),
                    )
                  : ListView.builder(
                      itemCount: blocks.length,
                      itemBuilder: (context, i) {
                        final cells = blocks[i];
                        return ListTile(
                          title: Text(cells.join(' ')),
                          subtitle: cells.length > 1
                              ? Text(
                                  cells.sublist(1).join(' | '),
                                  style: const TextStyle(fontSize: 12),
                                )
                              : null,
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
