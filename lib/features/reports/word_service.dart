import 'dart:typed_data';

import 'package:docx_template/docx_template.dart'
    show
        DocxTemplate,
        TagPolicy,
        ImagePolicy,
        Content,
        TextContent,
        TableContent,
        RowContent;
import 'package:motocare/core/constants/service_types.dart';
import 'package:motocare/data/models/maintenance_record_model.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/logic/maintenance_calculator.dart';
import 'package:motocare/utils/formatters.dart';

/// Layanan ekspor laporan ke format Word (DOCX).
class WordService {
  final Uint8List? _templateBytes;

  WordService(this._templateBytes);

  Future<Uint8List?> generateServiceHistoryReport({
    required UserModel user,
    required List<MaintenanceRecord> records,
    String? vehicleName,
    String? licensePlate,
    DateTime? startDate,
    DateTime? endDate,
    String? reportTitle,
    String? notes,
  }) async {
    if (_templateBytes == null) return null;
    final docx = await DocxTemplate.fromBytes(_templateBytes);
    final filtered = _filterByDate(records, startDate, endDate);
    final content = Content()
      ..add(TextContent('docname', reportTitle ?? 'Laporan Riwayat Servis'))
      ..add(
        TextContent(
          'passport',
          'Pemilik: ${user.fullName} | Kendaraan: '
              '${vehicleName ?? 'Tidak ada data'} | No. Polisi: '
              '${licensePlate ?? 'Tidak ada data'} | Periode: '
              '${_periodLabel(startDate, endDate)}',
        ),
      )
      ..add(
        TableContent('table', [
          RowContent()
            ..add(TextContent('key1', 'Tanggal'))
            ..add(TextContent('key2', 'Jenis Servis'))
            ..add(TextContent('key3', 'Odometer'))
            ..add(TextContent('key4', 'Biaya')),
          for (final r in filtered)
            RowContent()
              ..add(TextContent('key1', Formatters.formatDate(r.serviceDate)))
              ..add(TextContent('key2', ServiceTypes.canonical(r.serviceType)))
              ..add(
                TextContent(
                  'key3',
                  r.odometer > 0
                      ? '${Formatters.formatNumber(r.odometer)} km'
                      : '-',
                ),
              )
              ..add(TextContent('key4', Formatters.formatCurrency(r.cost))),
          RowContent()
            ..add(TextContent('key1', 'TOTAL'))
            ..add(TextContent('key2', '${filtered.length} catatan'))
            ..add(TextContent('key3', '-'))
            ..add(
              TextContent(
                'key4',
                Formatters.formatCurrency(
                  MaintenanceCalculator.calculateTotal(filtered),
                ),
              ),
            ),
        ]),
      );

    if (notes != null && notes.isNotEmpty) {
      content.add(TextContent('tablelist', notes));
      content.add(TextContent('plainview', 'Catatan: $notes'));
    }

    final bytes = await docx.generate(
      content,
      tagPolicy: TagPolicy.removeAll,
      imagePolicy: ImagePolicy.remove,
    );
    return bytes == null ? null : Uint8List.fromList(bytes);
  }

  Future<Uint8List?> generateExpenseReport({
    required UserModel user,
    required List<MaintenanceRecord> records,
    String? vehicleName,
    String? licensePlate,
    DateTime? startDate,
    DateTime? endDate,
    String? reportTitle,
    String? notes,
  }) async {
    if (_templateBytes == null) return null;
    final docx = await DocxTemplate.fromBytes(_templateBytes);
    final filtered = _filterByDate(records, startDate, endDate);
    final grouped = MaintenanceCalculator.groupByServiceType(filtered);
    final totalAll = MaintenanceCalculator.calculateTotal(filtered);

    final content = Content()
      ..add(TextContent('docname', reportTitle ?? 'Laporan Pengeluaran'))
      ..add(
        TextContent(
          'passport',
          'Pemilik: ${user.fullName} | Kendaraan: '
              '${vehicleName ?? 'Tidak ada data'} | No. Polisi: '
              '${licensePlate ?? 'Tidak ada data'} | Periode: '
              '${_periodLabel(startDate, endDate)}',
        ),
      )
      ..add(
        TableContent('table', [
          RowContent()
            ..add(TextContent('key1', 'Jenis Servis'))
            ..add(TextContent('key2', 'Jumlah'))
            ..add(TextContent('key3', 'Total Biaya'))
            ..add(TextContent('key4', 'Persentase')),
          for (final entry in grouped.entries)
            RowContent()
              ..add(TextContent('key1', entry.key))
              ..add(
                TextContent(
                  'key2',
                  '${filtered.where((r) => ServiceTypes.canonical(r.serviceType) == entry.key).length} kali',
                ),
              )
              ..add(TextContent('key3', Formatters.formatCurrency(entry.value)))
              ..add(
                TextContent(
                  'key4',
                  totalAll == 0
                      ? '0%'
                      : '${(entry.value / totalAll * 100).toStringAsFixed(1)}%',
                ),
              ),
          RowContent()
            ..add(TextContent('key1', 'TOTAL'))
            ..add(TextContent('key2', '${filtered.length} kali'))
            ..add(TextContent('key3', Formatters.formatCurrency(totalAll)))
            ..add(TextContent('key4', '100%')),
        ]),
      );

    if (notes != null && notes.isNotEmpty) {
      content.add(TextContent('tablelist', notes));
      content.add(TextContent('plainview', 'Catatan: $notes'));
    }

    final bytes = await docx.generate(
      content,
      tagPolicy: TagPolicy.removeAll,
      imagePolicy: ImagePolicy.remove,
    );
    return bytes == null ? null : Uint8List.fromList(bytes);
  }

  String _periodLabel(DateTime? start, DateTime? end) {
    final s = start != null
        ? Formatters.formatDate(start.toIso8601String())
        : 'Semua Waktu';
    final e = end != null
        ? Formatters.formatDate(end.toIso8601String())
        : 'Sekarang';
    return '$s s/d $e';
  }

  List<MaintenanceRecord> _filterByDate(
    List<MaintenanceRecord> records,
    DateTime? start,
    DateTime? end,
  ) {
    if (start == null && end == null) return records;
    return records.where((r) {
      final d = DateTime.tryParse(r.serviceDate);
      if (d == null) return true;
      if (start != null && end != null) {
        return !d.isBefore(start) && !d.isAfter(end);
      }
      if (start != null) return !d.isBefore(start);
      if (end != null) return !d.isAfter(end);
      return true;
    }).toList();
  }
}
