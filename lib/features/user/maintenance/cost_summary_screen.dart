import "package:flutter/material.dart";
import "package:motocare/data/models/user_model.dart";
import "package:motocare/data/models/maintenance_record_model.dart";
import "package:motocare/logic/maintenance_calculator.dart";
import "package:motocare/utils/formatters.dart";
import "package:motocare/core/constants/service_types.dart";

class CostSummaryScreen extends StatefulWidget {
  final UserModel user;
  final List<MaintenanceRecord> records;

  const CostSummaryScreen({
    super.key,
    required this.user,
    required this.records,
  });

  @override
  State<CostSummaryScreen> createState() => _CostSummaryScreenState();
}

class _CostSummaryScreenState extends State<CostSummaryScreen> {
  String _selectedPeriod = "Semua Waktu";
  DateTime? _selectedDate;
  int? _selectedMonth;
  int? _selectedYear;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();

    List<MaintenanceRecord> filteredRecords =
        MaintenanceCalculator.filterByPeriod(
          widget.records,
          _selectedPeriod,
          referenceDate: now,
          selectedDate: _selectedDate,
          selectedMonth: _selectedMonth,
          selectedYear: _selectedYear,
        );

    int totalExpenses = MaintenanceCalculator.calculateTotal(filteredRecords);

    final groupedCosts = MaintenanceCalculator.groupByServiceType(
      filteredRecords,
    );

    List<Widget> groupedWidgets = [];
    if (groupedCosts.isEmpty) {
      groupedWidgets.add(
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 20),
          child: Center(
            child: Text(
              "Tidak ada data untuk periode ini",
              style: TextStyle(color: Colors.grey),
            ),
          ),
        ),
      );
    } else {
      groupedWidgets.addAll(
        groupedCosts.entries.map(
          (e) => Card(
            child: ListTile(
              title: Text(e.key),
              trailing: Text(
                Formatters.formatCurrency(e.value),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1E3A8A),
                ),
              ),
            ),
          ),
        ),
      );
    }

    List<Widget> expenseHistory = [];
    if (filteredRecords.isEmpty) {
      expenseHistory.add(const SizedBox.shrink());
    } else {
      expenseHistory.add(
        ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: filteredRecords.length,
          itemBuilder: (context, index) {
            final r = filteredRecords[index];
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(ServiceTypes.canonical(r.serviceType)),
                subtitle: Text(
                  "Tanggal: ${Formatters.formatDate(r.serviceDate)} • Odometer: ${r.odometer} km",
                ),
                trailing: Text(
                  Formatters.formatCurrency(r.cost),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1E3A8A),
                  ),
                ),
              ),
            );
          },
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text("Ringkasan Biaya")),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    "Periode:",
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  DropdownButton<String>(
                    value: _selectedPeriod,
                    items:
                        const [
                              "Semua Waktu",
                              "Bulan Ini",
                              "Tahun Ini",
                              "Tanggal Tertentu",
                              "Bulan Tertentu",
                              "Tahun Tertentu",
                            ]
                            .map(
                              (period) => DropdownMenuItem(
                                value: period,
                                child: Text(period),
                              ),
                            )
                            .toList(),
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() {
                        _selectedPeriod = value;
                        if (value == "Tanggal Tertentu") {
                          _selectedDate = null;
                          _selectedMonth = null;
                          _selectedYear = null;
                        } else if (value == "Bulan Tertentu") {
                          _selectedDate = null;
                          _selectedYear = null;
                        } else if (value == "Tahun Tertentu") {
                          _selectedDate = null;
                          _selectedMonth = null;
                        }
                      });
                    },
                  ),
                ],
              ),
              if (_selectedPeriod == "Tanggal Tertentu") ...[
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _selectedDate ?? DateTime(2000),
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null) {
                      setState(() => _selectedDate = picked);
                    }
                  },
                  icon: const Icon(Icons.calendar_today),
                  label: Text(
                    _selectedDate == null
                        ? "Pilih Tanggal"
                        : "${_selectedDate!.day.toString().padLeft(2, '0')} ${_getMonthName(_selectedDate!.month)} ${_selectedDate!.year}",
                  ),
                ),
              ],
              if (_selectedPeriod == "Bulan Tertentu") ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: _selectedMonth ?? DateTime.now().month,
                        decoration: const InputDecoration(labelText: "Bulan"),
                        items: List.generate(
                          12,
                          (i) => DropdownMenuItem(
                            value: i + 1,
                            child: Text(_getMonthName(i + 1)),
                          ),
                        ),
                        onChanged: (value) {
                          setState(() => _selectedMonth = value);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: _selectedYear ?? DateTime.now().year,
                        decoration: const InputDecoration(labelText: "Tahun"),
                        items: List.generate(
                          100,
                          (i) => DropdownMenuItem(
                            value: 2000 + i,
                            child: Text((2000 + i).toString()),
                          ),
                        ),
                        onChanged: (value) {
                          setState(() => _selectedYear = value);
                        },
                      ),
                    ),
                  ],
                ),
              ],
              if (_selectedPeriod == "Tahun Tertentu") ...[
                const SizedBox(height: 16),
                DropdownButtonFormField<int>(
                  initialValue: _selectedYear ?? DateTime.now().year,
                  decoration: const InputDecoration(labelText: "Tahun"),
                  items: List.generate(
                    100,
                    (i) => DropdownMenuItem(
                      value: 2000 + i,
                      child: Text((2000 + i).toString()),
                    ),
                  ),
                  onChanged: (value) {
                    setState(() => _selectedYear = value);
                  },
                ),
              ],
              const SizedBox(height: 16),
              _buildStatCard(
                "Total Pengeluaran ($_selectedPeriod)",
                Formatters.formatCurrency(totalExpenses),
              ),
              const SizedBox(height: 24),
              const Text(
                "Biaya per Jenis",
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              ...groupedWidgets,
              const SizedBox(height: 24),
              const Text(
                "Riwayat Biaya",
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              ...expenseHistory,
            ],
          ),
        ),
      ),
    );
  }

  String _getMonthName(int month) {
    const months = [
      "",
      "Januari",
      "Februari",
      "Maret",
      "April",
      "Mei",
      "Juni",
      "Juli",
      "Agustus",
      "September",
      "Oktober",
      "November",
      "Desember",
    ];
    return months[month];
  }

  Widget _buildStatCard(String label, String value) {
    return Card(
      color: const Color(0xFF1E3A8A),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Text(label, style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 8),
            Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
