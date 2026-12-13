import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:docx_template/docx_template.dart'
    show
        DocxTemplate,
        TagPolicy,
        Content,
        TextContent,
        TableContent,
        RowContent;
import 'package:motocare/data/models/stock_transaction_model.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/features/reports/workshop_report_data.dart';
import 'package:motocare/utils/formatters.dart';

/// Layanan ekspor laporan bengkel ke format Word (.docx) berbasis template.
///
/// Memakai aset yang sama dengan [WordService] (`assets/report_template.docx`,
/// tag SDT `docname`, `passport`, `table(key1-key4)`, `tablelist`, `plainview`)
/// agar format tampilan konsisten. Periode dan data diambil dari
/// [WorkshopReportData] sehingga identik dengan XLSX/PDF.
class WordWorkshopService {
  static const _templateAsset = 'assets/report_template.docx';

  /// Layanan tanpa state: generate DOCX dari [WorkshopReportData] yang sama.
  /// Template diambil dari aset aplikasi (memastikan dokumen asli DOCX).
  Future<Uint8List?> generateWorkshopReport({
    required UserModel owner,
    required WorkshopReportData data,
    String? vehicleName,
    String? licensePlate,
    String? reportTitle,
    String? notes,
  }) async {
    final templateBytes = await rootBundle.load(_templateAsset);
    return generateFromTemplate(
      owner: owner,
      data: data,
      templateBytes: templateBytes.buffer.asUint8List(),
      vehicleName: vehicleName,
      licensePlate: licensePlate,
      reportTitle: reportTitle,
      notes: notes,
    );
  }

  /// Byte template eksternal (mis. hasil baca file) — berguna untuk test.
  Future<Uint8List?> generateFromTemplate({
    required UserModel owner,
    required WorkshopReportData data,
    required Uint8List templateBytes,
    String? vehicleName,
    String? licensePlate,
    String? reportTitle,
    String? notes,
  }) async {
    final docx = await DocxTemplate.fromBytes(templateBytes);
    final transactions = data.transactions;

    final content = Content()
      ..add(
        TextContent(
          'docname',
          reportTitle ?? 'Laporan Analisis Bengkel MotoCare',
        ),
      )
      ..add(
        TextContent(
          'passport',
          'Pemilik: ${owner.fullName} | '
              'Kendaraan: ${vehicleName ?? 'Tidak ada data'} | '
              'No. Polisi: ${licensePlate ?? 'Tidak ada data'} | '
              'Periode: ${data.period.label(Formatters.formatDate)}',
        ),
      )
      ..add(TableContent('table', _buildTableRows(transactions)));

    if (notes != null && notes.isNotEmpty) {
      content.add(TextContent('tablelist', notes));
      content.add(TextContent('plainview', 'Catatan: $notes'));
    }

    final bytes = await docx.generate(content, tagPolicy: TagPolicy.removeAll);
    return bytes == null ? null : Uint8List.fromList(bytes);
  }

  /// Baris tabel: header + 1 baris per transaksi + baris TOTAL.
  List<RowContent> _buildTableRows(List<StockTransaction> transactions) {
    final incomingQty = transactions
        .where((t) => t.transactionType == 'IN')
        .fold(0, (s, t) => s + t.quantity);
    final outgoingQty = transactions
        .where((t) => t.transactionType == 'OUT')
        .fold(0, (s, t) => s + t.quantity);

    final rows = <RowContent>[
      RowContent()
        ..add(TextContent('key1', 'No'))
        ..add(TextContent('key2', 'Tanggal'))
        ..add(TextContent('key3', 'Jenis / Jumlah'))
        ..add(TextContent('key4', 'Catatan')),
    ];

    if (transactions.isEmpty) {
      rows.add(
        RowContent()
          ..add(TextContent('key1', '-'))
          ..add(TextContent('key2', '-'))
          ..add(TextContent('key3', '-'))
          ..add(TextContent('key4', 'Tidak ada transaksi pada periode ini')),
      );
      return rows;
    }

    for (var i = 0; i < transactions.length; i++) {
      final tx = transactions[i];
      final isIn = tx.transactionType == 'IN';
      rows.add(
        RowContent()
          ..add(TextContent('key1', '${i + 1}'))
          ..add(TextContent('key2', Formatters.formatDate(tx.transactionDate)))
          ..add(
            TextContent(
              'key3',
              '${isIn ? 'Masuk' : 'Keluar'} - ${tx.quantity} unit',
            ),
          )
          ..add(TextContent('key4', tx.notes ?? '-')),
      );
    }

    rows.add(
      RowContent()
        ..add(TextContent('key1', 'TOTAL'))
        ..add(TextContent('key2', '${transactions.length} transaksi'))
        ..add(TextContent('key3', 'Masuk $incomingQty / Keluar $outgoingQty'))
        ..add(TextContent('key4', '-')),
    );
    return rows;
  }
}
