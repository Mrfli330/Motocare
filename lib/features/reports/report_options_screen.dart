import 'package:flutter/material.dart';
import 'package:motocare/data/models/maintenance_record_model.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/features/reports/report_viewer_screen.dart';

/// Tipe laporan yang tersedia.
enum ReportType {
  serviceHistory('Laporan Riwayat Servis'),
  expenseReport('Laporan Pengeluaran');

  const ReportType(this.label);
  final String label;
}

/// Layar pilihan untuk membuat laporan PDF.
class ReportOptionsScreen extends StatefulWidget {
  final UserModel user;
  final List<MaintenanceRecord> records;

  const ReportOptionsScreen({
    super.key,
    required this.user,
    required this.records,
  });

  @override
  State<ReportOptionsScreen> createState() => _ReportOptionsScreenState();
}

class _ReportOptionsScreenState extends State<ReportOptionsScreen> {
  ReportType _selectedReportType = ReportType.serviceHistory;

  // Informasi kendaraan (opsional)
  String _vehicleName = '';
  String _licensePlate = '';

  // Filter tanggal
  DateTime? _startDate;
  DateTime? _endDate;

  void _selectDate(BuildContext context, bool isStart) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
    );

    if (picked != null) {
      setState(() {
        if (isStart) {
          _startDate = picked;
        } else {
          _endDate = picked;
        }
      });
    }
  }

  void _generateReport() {
    if (_startDate == null || _endDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Silakan pilih rentang tanggal laporan.')),
      );
      return;
    }

    if (_startDate!.isAfter(_endDate!)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tanggal mulai tidak boleh melebihi tanggal akhir.'),
        ),
      );
      return;
    }

    // Filter records berdasarkan rentang tanggal untuk preview di ReportViewerScreen
    final filteredRecords = widget.records.where((record) {
      final date = DateTime.tryParse(record.serviceDate);
      if (date == null) return false;
      return !date.isBefore(_startDate!) && !date.isAfter(_endDate!);
    }).toList();

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReportViewerScreen(
          user: widget.user,
          records: filteredRecords,
          reportType: _selectedReportType,
          vehicleName: _vehicleName,
          licensePlate: _licensePlate,
          startDate: _startDate,
          endDate: _endDate,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pilih Laporan'),
        actions: [
          IconButton(
            icon: const Icon(Icons.help_outline),
            onPressed: () {
              showDialog(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Info Laporan'),
                  content: const Text(
                    'Silakan pilih jenis laporan, tambahkan informasi kendaraan jika diperlukan, '
                    'dan tentukan rentang tanggal untuk filter data.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Tutup'),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final bool compact = constraints.maxWidth < 380;
            return Padding(
              padding: EdgeInsets.all(compact ? 12.0 : 16.0),
              child: Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Pilihan Tipe Laporan
                          const Text(
                            'Jenis Laporan',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Card(
                            child: RadioGroup<ReportType>(
                              groupValue: _selectedReportType,
                              onChanged: (ReportType? value) {
                                if (value == null) return;
                                setState(() {
                                  _selectedReportType = value;
                                });
                              },
                              child: Column(
                                children: [
                                  ListTile(
                                    title: const Text('Laporan Riwayat Servis'),
                                    subtitle: const Text(
                                      'Menampilkan detail semua servis yang pernah dilakukan',
                                    ),
                                    leading: Radio<ReportType>(
                                      value: ReportType.serviceHistory,
                                    ),
                                  ),
                                  ListTile(
                                    title: const Text('Laporan Pengeluaran'),
                                    subtitle: const Text(
                                      'Menampilkan ringkasan biaya perawatan dalam periode tertentu',
                                    ),
                                    leading: Radio<ReportType>(
                                      value: ReportType.expenseReport,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),

                          // Informasi Kendaraan (Optional)
                          const Text(
                            'Informasi Kendaraan (Opsional)',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16.0),
                              child: Column(
                                children: [
                                  TextField(
                                    decoration: const InputDecoration(
                                      labelText: 'Nama Kendaraan',
                                      hintText: 'Contoh: Honda CBR 250RR',
                                      border: OutlineInputBorder(),
                                    ),
                                    onChanged: (value) {
                                      _vehicleName = value;
                                    },
                                  ),
                                  const SizedBox(height: 12),
                                  TextField(
                                    decoration: const InputDecoration(
                                      labelText: 'Nomor Polisi',
                                      hintText: 'Contoh: B 1234 AB',
                                      border: OutlineInputBorder(),
                                    ),
                                    onChanged: (value) {
                                      _licensePlate = value;
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),

                          // Filter Tanggal
                          const Text(
                            'Filter Tanggal',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16.0),
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: ListTile(
                                          leading: const Icon(
                                            Icons.calendar_today,
                                          ),
                                          title: Text(
                                            _startDate != null
                                                ? 'Mulai: ${_formatDate(_startDate!)}'
                                                : 'Pilih Tanggal Mulai',
                                            style: _startDate == null
                                                ? const TextStyle(
                                                    color: Colors.grey,
                                                  )
                                                : null,
                                          ),
                                          trailing: const Icon(
                                            Icons.chevron_right,
                                          ),
                                          onTap: () =>
                                              _selectDate(context, true),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: ListTile(
                                          leading: const Icon(
                                            Icons.calendar_today,
                                          ),
                                          title: Text(
                                            _endDate != null
                                                ? 'Akhir: ${_formatDate(_endDate!)}'
                                                : 'Pilih Tanggal Akhir',
                                            style: _endDate == null
                                                ? const TextStyle(
                                                    color: Colors.grey,
                                                  )
                                                : null,
                                          ),
                                          trailing: const Icon(
                                            Icons.chevron_right,
                                          ),
                                          onTap: () =>
                                              _selectDate(context, false),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 32),
                        ],
                      ),
                    ),
                  ),
                  // Footer: tombol Generate selalu terlihat, tidak terpotong
                  // meski keyboard terbuka atau layar pendek.
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _generateReport,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1E3A8A),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Generate Laporan',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final months = [
      '',
      'Januari',
      'Februari',
      'Maret',
      'April',
      'Mei',
      'Juni',
      'Juli',
      'Agustus',
      'September',
      'Oktober',
      'November',
      'Desember',
    ];
    return '${date.day} ${months[date.month]} ${date.year}';
  }
}
