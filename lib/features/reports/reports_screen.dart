import 'package:flutter/material.dart';
import 'package:motocare/data/models/maintenance_record_model.dart';
import 'package:motocare/data/models/report_model.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/data/repositories/maintenance_repository.dart';
import 'package:motocare/data/repositories/report_repository.dart';
import 'package:motocare/features/reports/report_options_screen.dart';
import 'package:motocare/features/reports/report_pdf_view_screen.dart';
import 'package:motocare/features/reports/report_storage.dart';
import 'package:share_plus/share_plus.dart';
import 'package:motocare/utils/formatters.dart';

class ReportsScreen extends StatefulWidget {
  final UserModel user;
  const ReportsScreen({super.key, required this.user});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  final MaintenanceRepository _maintenanceRepo = MaintenanceRepository();
  final ReportRepository _reportRepo = ReportRepository();
  final ReportStorage _storage = ReportStorage.instance;

  List<ReportModel> _reports = [];
  List<MaintenanceRecord> _records = [];
  bool _isLoading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final records = await _maintenanceRepo.getAll(widget.user.id!);
      final reports = await _reportRepo.getAll(widget.user.id!);
      if (!mounted) return;
      setState(() {
        _records = records;
        _reports = reports;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = 'Gagal memuat laporan: $e';
      });
      debugPrint('[MotoCare] ReportsScreen _loadData EXCEPTION: $e');
    }
  }

  void _openCreateReport() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ReportOptionsScreen(user: widget.user, records: _records),
      ),
    ).then((_) => _loadData());
  }

  Future<void> _viewReport(ReportModel report) async {
    final exists = await _storage.exists(report.filePath);
    if (!exists) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('File PDF tidak ditemukan.')),
      );
      return;
    }
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ReportPdfViewScreen(filePath: report.filePath, title: report.title),
      ),
    );
  }

  Future<void> _shareReport(ReportModel report) async {
    try {
      final exists = await _storage.exists(report.filePath);
      if (!exists) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('File PDF tidak ditemukan.')),
        );
        return;
      }
      await Share.shareXFiles([
        XFile(report.filePath, name: report.title),
      ], text: 'Bagikan laporan Anda');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Gagal berbagi PDF: $e')));
    }
  }

  Future<void> _deleteReport(ReportModel report) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus Laporan'),
        content: const Text('Apakah Anda yakin ingin menghapus laporan ini?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await _storage.deletePdf(report.filePath);
      await _reportRepo.delete(report.id!, widget.user.id!);
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Laporan berhasil dihapus.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Gagal menghapus laporan: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Laporan')),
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
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView(
                padding: const EdgeInsets.all(16.0),
                children: [
                  // Bagian Buat Laporan Baru
                  Card(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: _openCreateReport,
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: const Color(0xFF1E3A8A)
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.description,
                                color: Color(0xFF1E3A8A),
                                size: 26,
                              ),
                            ),
                            const SizedBox(width: 14),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Buat Laporan Baru',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF1E3A8A),
                                    ),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'Buat laporan riwayat servis atau pengeluaran',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right, color: Colors.grey),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'Riwayat Laporan',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E3A8A),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_reports.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.picture_as_pdf,
                            size: 64,
                            color: Colors.grey,
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'Belum ada laporan',
                            style: TextStyle(color: Colors.grey, fontSize: 16),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton.icon(
                            onPressed: _openCreateReport,
                            icon: const Icon(Icons.add),
                            label: const Text('Buat Laporan Pertama'),
                          ),
                        ],
                      ),
                    )
                  else
                    ..._reports.map((report) => _buildReportCard(report)),
                ],
              ),
            ),
    );
  }

  Widget _buildReportCard(ReportModel report) {
    final typeLabel =
        (report.reportType == 'expenseReport' ||
            report.reportType == 'expense_report')
        ? 'Laporan Pengeluaran'
        : 'Laporan Riwayat Servis';
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.picture_as_pdf, color: Colors.red),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    report.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E3A8A),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    typeLabel,
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  Text(
                    'Dibuat: ${Formatters.formatDate(report.createdAt)}',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  if (report.startDate != null || report.endDate != null)
                    Text(
                      'Periode: ${report.startDate != null ? Formatters.formatDate(report.startDate!) : 'Semua'} s/d ${report.endDate != null ? Formatters.formatDate(report.endDate!) : 'Sekarang'}',
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.visibility, color: Color(0xFF3B82F6)),
              onPressed: () => _viewReport(report),
              tooltip: 'Lihat PDF',
            ),
            IconButton(
              icon: const Icon(Icons.share, color: Color(0xFF3B82F6)),
              onPressed: () => _shareReport(report),
              tooltip: 'Bagikan',
            ),
            IconButton(
              icon: const Icon(Icons.delete, color: Colors.red),
              onPressed: () => _deleteReport(report),
              tooltip: 'Hapus',
            ),
          ],
        ),
      ),
    );
  }
}
