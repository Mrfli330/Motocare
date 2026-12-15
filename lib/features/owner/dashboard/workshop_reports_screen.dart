import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:motocare/data/models/inventory_item_model.dart';
import 'package:motocare/data/models/stock_transaction_model.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/data/repositories/inventory_repository.dart';
import 'package:motocare/features/owner/owner_inventory_adapter.dart';
import 'package:motocare/features/owner/dashboard/workshop_pdf_preview_screen.dart';
import 'package:motocare/features/owner/dashboard/workshop_word_preview_screen.dart';
import 'package:motocare/features/owner/dashboard/workshop_excel_preview_screen.dart';
import 'package:motocare/features/reports/excel_workshop_service.dart';
import 'package:motocare/features/reports/pdf_workshop_service.dart';
import 'package:motocare/features/reports/pdf_service.dart' show PdfOrientation;
import 'package:motocare/features/reports/period_filter.dart';
import 'package:motocare/features/reports/workshop_report_data.dart';
import 'package:motocare/features/reports/word_workshop_service.dart';
import 'package:motocare/utils/formatters.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Format ekspor Laporan Bengkel Owner.
enum WorkshopExportFormat { pdf, docx, xlsx }

class WorkshopReportsScreen extends StatefulWidget {
  final UserModel owner;
  const WorkshopReportsScreen({super.key, required this.owner});

  @override
  State<WorkshopReportsScreen> createState() => _WorkshopReportsScreenState();
}

class _WorkshopReportsScreenState extends State<WorkshopReportsScreen> {
  final InventoryRepository _repo = InventoryRepository();
  final PdfWorkshopService _pdfService = PdfWorkshopService();
  final ExcelWorkshopService _excelService = ExcelWorkshopService();
  final WordWorkshopService _wordService = WordWorkshopService();

  List<InventoryItem> _items = [];
  List<StockTransaction> _transactions = [];
  bool _isLoading = true;
  bool _isExporting = false;
  String? _loadError;

  String get _formatLabel => _formatNameFor(_selectedFormat);

  DateTime? _startDate;
  DateTime? _endDate;
  final PdfOrientation _orientation = PdfOrientation.portrait;
  WorkshopExportFormat _selectedFormat = WorkshopExportFormat.pdf;

  Uint8List? _generatedBytes;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void didUpdateWidget(covariant WorkshopReportsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Reset generated when settings change
    setState(() => _generatedBytes = null);
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final onlineBundle = await OwnerInventoryAdapter.loadOnlineBundle(
        fallbackOwnerId: widget.owner.id ?? 0,
      );
      if (onlineBundle != null) {
        if (!mounted) return;
        setState(() {
          _items = onlineBundle.mappedItems;
          _transactions = onlineBundle.mappedTransactions;
          _isLoading = false;
        });
        return;
      }

      final ownerId = widget.owner.id;
      if (ownerId == null) {
        if (!mounted) return;
        setState(() {
          _items = [];
          _transactions = [];
          _isLoading = false;
        });
        return;
      }

      final items = await _repo.getAll(ownerId);
      final transactions = await _repo.getTransactions(ownerId);
      if (!mounted) return;
      setState(() {
        _items = items;
        _transactions = transactions;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = 'Gagal memuat laporan: $e';
      });
      debugPrint('[MotoCare] WorkshopReports _loadData EXCEPTION: $e');
    }
  }

  /// Data gabungan inventory + transaksi + period (sama untuk ketiga format).
  WorkshopReportData _buildReportData() => WorkshopReportData(
    items: _items,
    transactions: _transactions,
    period: PeriodFilter(startDate: _startDate, endDate: _endDate),
  );

  Future<void> _selectDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      initialDateRange: _startDate != null && _endDate != null
          ? DateTimeRange(start: _startDate!, end: _endDate!)
          : null,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFF1E3A8A),
              onPrimary: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _startDate = picked.start;
        _endDate = picked.end;
      });
    }
  }

  void _resetDateFilter() {
    setState(() {
      _startDate = null;
      _endDate = null;
      // Filter berubah -> data laporan berubah -> byte lama tidak valid lagi.
      _generatedBytes = null;
    });
  }

  /// Ganti format ekspor dan buang byte hasil sebelumnya.
  ///
  /// [_selectedFormat] adalah sumber tunggal pilihan format. Byte hasil format
  /// lama WAJIB dibuang karena isinya beda format (PDF vs DOCX vs XLSX);
  /// tombol Pratinjau memakai format yang sedang aktif.
  void _selectFormat(WorkshopExportFormat format) {
    if (_selectedFormat == format) return;
    setState(() {
      _selectedFormat = format;
      _generatedBytes = null;
    });
  }

  String _fileExtFor(WorkshopExportFormat format) {
    switch (format) {
      case WorkshopExportFormat.pdf:
        return 'pdf';
      case WorkshopExportFormat.docx:
        return 'docx';
      case WorkshopExportFormat.xlsx:
        return 'xlsx';
    }
  }

  IconData _formatIconFor(WorkshopExportFormat format) {
    switch (format) {
      case WorkshopExportFormat.pdf:
        return Icons.picture_as_pdf;
      case WorkshopExportFormat.docx:
        return Icons.description;
      case WorkshopExportFormat.xlsx:
        return Icons.table_chart;
    }
  }

  String _formatNameFor(WorkshopExportFormat format) {
    switch (format) {
      case WorkshopExportFormat.pdf:
        return 'PDF';
      case WorkshopExportFormat.docx:
        return 'Word';
      case WorkshopExportFormat.xlsx:
        return 'Excel';
    }
  }

  String _fileName(String ext) {
    final now = DateTime.now();
    final dateStr =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    return 'Laporan_Bengkel_MotoCare_$dateStr.$ext';
  }

  Future<void> _generateSelected() async {
    if (_items.isEmpty && _transactions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Tidak ada data untuk diekspor.")),
      );
      return;
    }
    setState(() => _isExporting = true);
    try {
      final data = _buildReportData();
      Uint8List? bytes;
      String label = "";

      switch (_selectedFormat) {
        case WorkshopExportFormat.pdf:
          bytes = await _pdfService.generateWorkshopReportFromData(
            owner: widget.owner,
            data: data,
            reportTitle: 'Laporan Analisis Bengkel MotoCare',
            orientation: _orientation,
          );
          label = "PDF";
          break;
        case WorkshopExportFormat.docx:
          bytes = await _wordService.generateWorkshopReport(
            owner: widget.owner,
            data: data,
            reportTitle: 'Laporan Analisis Bengkel MotoCare',
          );
          label = "Word";
          break;
        case WorkshopExportFormat.xlsx:
          bytes = _excelService.generateWorkshopReport(
            owner: widget.owner,
            data: data,
            reportTitle: 'Laporan Analisis Bengkel MotoCare',
          );
          label = "Excel";
          break;
      }

      if (!mounted) return;
      setState(() {
        _generatedBytes = bytes;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$label berhasil dibuat.')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Gagal membuat laporan: $e')));
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _openPreview() async {
    if (_generatedBytes == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Silakan buat laporan $_formatLabel terlebih dahulu.'),
        ),
      );
      return;
    }
    if (!mounted) return;

    try {
      switch (_selectedFormat) {
        case WorkshopExportFormat.pdf:
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => WorkshopPdfPreviewScreen(
                pdfBytes: _generatedBytes!,
                owner: widget.owner,
                startDate: _startDate,
                endDate: _endDate,
                orientation: _orientation,
              ),
            ),
          );
          break;
        case WorkshopExportFormat.docx:
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => WorkshopWordPreviewScreen(
                docxBytes: _generatedBytes!,
                owner: widget.owner,
                startDate: _startDate,
                endDate: _endDate,
              ),
            ),
          );
          break;
        case WorkshopExportFormat.xlsx:
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => WorkshopExcelPreviewScreen(
                xlsxBytes: _generatedBytes!,
                owner: widget.owner,
                startDate: _startDate,
                endDate: _endDate,
              ),
            ),
          );
          break;
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal membuka pratinjau $_formatLabel: $e')),
      );
    }
  }

  Future<void> _saveBytes(
    Uint8List bytes,
    String fileName,
    String label,
  ) async {
    try {
      final String? selectedDirectory = await FilePicker.platform
          .getDirectoryPath();
      if (selectedDirectory == null) return; // user cancelled
      await File('$selectedDirectory/$fileName').writeAsBytes(bytes);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$label tersimpan di $selectedDirectory/$fileName'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Gagal menyimpan $label: $e')));
    }
  }

  Future<void> _shareBytes(
    Uint8List bytes,
    String fileName,
    String label,
  ) async {
    try {
      final dir = await getTemporaryDirectory();
      final file = await File('${dir.path}/$fileName').writeAsBytes(bytes);
      await Share.shareXFiles([
        XFile(file.path, name: fileName),
      ], text: 'Bagikan $label MotoCare');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Gagal membagikan $label: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalValue = _items.fold(
      0,
      (sum, item) => sum + (item.stock * item.buyingPrice),
    );
    final totalSellingValue = _items.fold(
      0,
      (sum, item) => sum + (item.stock * item.sellingPrice),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text("Laporan Bengkel"),
        backgroundColor: const Color(0xFF1E3A8A),
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
          ? Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.error_outline, color: Colors.red, size: 40),
                  const SizedBox(height: 12),
                  Text(
                    _loadError!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.red),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _loadData,
                    child: const Text('Coba Lagi'),
                  ),
                ],
              ),
            ),
          )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSummaryCard(totalValue, totalSellingValue),
                  const SizedBox(height: 16),
                  _buildFilterAndExportBar(),
                  const SizedBox(height: 24),
                  const Text(
                    "Status Inventaris",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  _buildInventoryStatus(),
                  const SizedBox(height: 24),
                  const Text(
                    "Analisis Stok Menipis",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  _buildLowStockTable(),
                ],
              ),
            ),
    );
  }

  Widget _buildFilterAndExportBar() {
    final filterActive = _startDate != null || _endDate != null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _selectDateRange,
                    icon: const Icon(
                      Icons.date_range,
                      color: Color(0xFF1E3A8A),
                    ),
                    label: Text(
                      filterActive
                          ? "${Formatters.formatDate(_startDate!.toIso8601String())} - ${Formatters.formatDate(_endDate!.toIso8601String())}"
                          : "Filter Tanggal Transaksi",
                      style: const TextStyle(
                        color: Color(0xFF1E3A8A),
                        fontSize: 13,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                if (filterActive) ...[
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.red),
                    onPressed: _resetDateFilter,
                    tooltip: "Hapus Filter",
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    label: const Text("PDF"),
                    selected: _selectedFormat == WorkshopExportFormat.pdf,
                    onSelected: _isExporting
                        ? null
                        : (_) => _selectFormat(WorkshopExportFormat.pdf),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ChoiceChip(
                    label: const Text("Word"),
                    selected: _selectedFormat == WorkshopExportFormat.docx,
                    onSelected: _isExporting
                        ? null
                        : (_) => _selectFormat(WorkshopExportFormat.docx),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ChoiceChip(
                    label: const Text("Excel"),
                    selected: _selectedFormat == WorkshopExportFormat.xlsx,
                    onSelected: _isExporting
                        ? null
                        : (_) => _selectFormat(WorkshopExportFormat.xlsx),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isExporting ? null : _generateSelected,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1E3A8A),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                icon: _isExporting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            Colors.white,
                          ),
                        ),
                      )
                    : Icon(_formatIconFor(_selectedFormat)),
                label: Text(
                  _isExporting ? "Memproses..." : "Buat $_formatLabel",
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _isExporting ? null : _openPreview,
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF1E3A8A),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                icon: const Icon(Icons.preview),
                label: Text('Pratinjau $_formatLabel'),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed:
                        (_isExporting ||
                            _selectedFormat != WorkshopExportFormat.pdf ||
                            _generatedBytes == null)
                        ? null
                        : () => _saveBytes(
                            _generatedBytes!,
                            _fileName('pdf'),
                            'PDF',
                          ),
                    icon: const Icon(Icons.save),
                    label: const Text("Simpan PDF"),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed:
                        (_isExporting ||
                            _selectedFormat != WorkshopExportFormat.xlsx ||
                            _generatedBytes == null)
                        ? null
                        : () => _saveBytes(
                            _generatedBytes!,
                            _fileName('xlsx'),
                            'Excel',
                          ),
                    icon: const Icon(Icons.save),
                    label: const Text("Simpan Excel"),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed:
                        (_isExporting ||
                            _selectedFormat != WorkshopExportFormat.docx ||
                            _generatedBytes == null)
                        ? null
                        : () => _saveBytes(
                            _generatedBytes!,
                            _fileName('docx'),
                            'Word',
                          ),
                    icon: const Icon(Icons.save),
                    label: const Text("Simpan Word"),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isExporting || _generatedBytes == null
                        ? null
                        : () => _shareBytes(
                            _generatedBytes!,
                            _fileName(_fileExtFor(_selectedFormat)),
                            _formatNameFor(_selectedFormat),
                          ),
                    icon: const Icon(Icons.share),
                    label: const Text("Bagikan"),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryCard(int costValue, int sellValue) {
    return Card(
      color: const Color(0xFF1E3A8A),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          children: [
            const Text(
              "Estimasi Nilai Inventaris",
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
            const SizedBox(height: 8),
            Text(
              Formatters.formatCurrency(costValue),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            const Divider(color: Colors.white24, height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _buildSmallStat(
                  "Potensi Pendapatan",
                  Formatters.formatCurrency(sellValue),
                ),
                _buildSmallStat(
                  "Potensi Profit",
                  Formatters.formatCurrency(sellValue - costValue),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSmallStat(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 12),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _buildInventoryStatus() {
    final categories = <String, int>{};
    for (var item in _items) {
      categories[item.category] = (categories[item.category] ?? 0) + item.stock;
    }

    if (categories.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16.0),
          child: Center(child: Text("Belum ada data inventaris.")),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          children: categories.entries.map((e) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(e.key),
                  Text(
                    "${Formatters.formatNumber(e.value)} unit",
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildLowStockTable() {
    final lowStockItems = _items
        .where((i) => i.stock <= i.minimumStock)
        .toList();
    if (lowStockItems.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: Text("Semua stok aman.")),
        ),
      );
    }

    return Card(
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: lowStockItems.length,
        separatorBuilder: (context, index) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final item = lowStockItems[index];
          final isOutOfStock = item.stock == 0;
          return ListTile(
            title: Text(item.itemName),
            subtitle: Text("Sisa: ${item.stock} | Min: ${item.minimumStock}"),
            trailing: Icon(
              Icons.warning,
              color: isOutOfStock ? Colors.red : Colors.amber,
            ),
          );
        },
      ),
    );
  }
}
