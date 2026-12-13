import 'package:motocare/data/models/inventory_item_model.dart';
import 'package:motocare/data/models/stock_transaction_model.dart';
import 'package:motocare/features/reports/period_filter.dart';

/// Data ringkas laporan bengkel yang dipakai bersama oleh ketiga format
/// ekspor (XLSX, PDF, DOCX) sehingga isinya selalu identik.
///
/// File ini dipanggil oleh [ExcelWorkshopService] (generate),
/// [WordWorkshopService] (generate), [PdfWorkshopService] (generate),
/// dan [WorkshopReportsScreen] (mengumpulkan data sebelum memanggil
/// ketiga service). Tidak ada file lain yang menyediakan gabungan
/// inventory + transaksi + period filter untuk laporan bengkel.
///
/// Membaca schema SQLite: tabel `inventory` (via [InventoryItem]) dan
/// `stock_transactions` (via [StockTransaction]). Tidak menulis schema
/// atau data apa pun.
///
/// Instruksi user: "Ketiganya harus menggunakan periode tanggal dan data
/// laporan yang sama."
class WorkshopReportData {
  final List<InventoryItem> items;
  final List<StockTransaction> transactions;
  final PeriodFilter period;

  WorkshopReportData({
    required this.items,
    required this.transactions,
    required this.period,
  });

  /// Semua transaksi pada periode [period] (tanggal dalam, inklusif).
  List<StockTransaction> get allTransactions => transactions;

  /// Hanya transaksi IN.
  List<StockTransaction> get incoming =>
      transactions.where((t) => t.transactionType == 'IN').toList();

  /// Hanya transaksi OUT.
  List<StockTransaction> get outgoing =>
      transactions.where((t) => t.transactionType == 'OUT').toList();

  int get incomingQuantity => incoming.fold(0, (sum, t) => sum + t.quantity);

  int get outgoingQuantity => outgoing.fold(0, (sum, t) => sum + t.quantity);

  /// Nilai pembelian stok saat ini (stock * buyingPrice).
  int get inventoryCostValue =>
      items.fold(0, (sum, i) => sum + i.stock * i.buyingPrice);

  /// Nilai jual potensial (stock * sellingPrice).
  int get inventorySellValue =>
      items.fold(0, (sum, i) => sum + i.stock * i.sellingPrice);

  int get totalQuantity => items.fold(0, (sum, i) => sum + i.stock);

  int get outOfStockCount => items.where((i) => i.stock == 0).length;

  List<InventoryItem> get lowStockItems =>
      items.where((i) => i.stock <= i.minimumStock && i.stock > 0).toList();

  bool get isEmpty => items.isEmpty && transactions.isEmpty;

  @override
  String toString() =>
      'WorkshopReportData(items=${items.length}, tx=${transactions.length}, $period)';
}
