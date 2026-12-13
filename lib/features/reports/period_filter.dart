/// Nilai filter periode laporan yang inklusif.
///
/// Dipakai oleh [ExcelWorkshopService], [PdfWorkshopService],
/// [WordWorkshopService], dan [WorkshopReportsScreen] untuk memfilter
/// transaksi stok berdasarkan rentang tanggal. Tidak ada file yang melayani
/// tujuan ini secara identik — [ExcelService._filterByDate] dan
/// [PdfWorkshopService] hanya melakukan filter ad-hoc di dalam kode masing-masing.
///
/// Schema data yang dibaca: kolom [StockTransaction.transactionDate]
/// (ISO string "YYYY-MM-DDTHH:MM:SS"). Tidak menulis schema apa pun.
///
/// Instruksi user: "Sediakan Tanggal Mulai dan Tanggal Akhir... Validasi
/// tanggal akhir tidak boleh lebih awal dari tanggal mulai... Perhitungan
/// tanggal harus inklusif."
class PeriodFilter {
  final DateTime? startDate;
  final DateTime? endDate;

  const PeriodFilter({this.startDate, this.endDate});

  /// Buat filter dengan tanggal yang sudah divalidasi.
  factory PeriodFilter.create({DateTime? start, DateTime? end}) {
    if (start != null && end != null && end.isBefore(start)) {
      throw ArgumentError(
        'Tanggal akhir tidak boleh lebih awal dari tanggal mulai.',
      );
    }
    return PeriodFilter(startDate: start, endDate: end);
  }

  /// Validasi: end tidak boleh lebih awal dari start.
  bool get isValid {
    if (startDate == null || endDate == null) return true;
    return !endDate!.isBefore(startDate!);
  }

  /// Pesan error validasi (null bila valid).
  String? get validationError {
    if (isValid) return null;
    return 'Tanggal akhir tidak boleh lebih awal dari tanggal mulai.';
  }

  /// Normalisasi [startDate] ke 00:00:00.
  DateTime? get normalizedStart {
    if (startDate == null) return null;
    return DateTime(startDate!.year, startDate!.month, startDate!.day);
  }

  /// Normalisasi [endDate] ke 23:59:59.999999 agar transaksi pada hari akhir
  /// ikut terhitung (inklusif).
  DateTime? get normalizedEnd {
    if (endDate == null) return null;
    return DateTime(
      endDate!.year,
      endDate!.month,
      endDate!.day,
      23,
      59,
      59,
      999,
    );
  }

  /// Cek apakah [isoDateString] berada dalam periode inklusif.
  ///
  /// String ISO yang tidak bisa di-parse dianggap termasuk (aman untuk data
  /// historis yang formatnya tidak dikenal); jangan buang data yang tidak
  /// bisa di-parse.
  bool contains(String isoDateString) {
    if (startDate == null && endDate == null) return true;
    final d = DateTime.tryParse(isoDateString);
    if (d == null) return true;
    final s = normalizedStart;
    final e = normalizedEnd;
    if (s != null && d.isBefore(s)) return false;
    if (e != null && d.isAfter(e)) return false;
    return true;
  }

  /// Label periode untuk ditampilkan di UI dan dokumen.
  String label(String Function(String) formatDate) {
    final s = startDate != null
        ? formatDate(startDate!.toIso8601String())
        : 'Semua Waktu';
    final e = endDate != null
        ? formatDate(endDate!.toIso8601String())
        : 'Sekarang';
    return '$s s/d $e';
  }

  PeriodFilter copyWith({DateTime? startDate, DateTime? endDate}) {
    return PeriodFilter(
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PeriodFilter &&
      other.startDate == startDate &&
      other.endDate == endDate;

  @override
  int get hashCode => Object.hash(startDate, endDate);

  @override
  String toString() => 'PeriodFilter($startDate, $endDate)';
}
