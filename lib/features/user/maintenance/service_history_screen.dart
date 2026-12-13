import "package:flutter/material.dart";
import "package:motocare/data/models/user_model.dart";
import "package:motocare/data/models/maintenance_record_model.dart";
import "package:motocare/utils/formatters.dart";
import "package:motocare/data/repositories/maintenance_repository.dart";
import "package:motocare/core/constants/service_types.dart";
import "package:motocare/features/user/maintenance/add_edit_service_screen.dart";
import "package:motocare/features/user/maintenance/service_detail_screen.dart";

class ServiceHistoryScreen extends StatefulWidget {
  final UserModel user;
  const ServiceHistoryScreen({super.key, required this.user});

  @override
  State<ServiceHistoryScreen> createState() => _ServiceHistoryScreenState();
}

class _ServiceHistoryScreenState extends State<ServiceHistoryScreen> {
  final MaintenanceRepository _repo = MaintenanceRepository();
  List<MaintenanceRecord> _records = [];
  bool _isLoading = true;
  String? _loadError;
  String _searchQuery = "";
  String? _selectedFilter;
  String _sortBy = "service_date"; // service_date | odometer
  String _sortOrder = "DESC"; // ASC | DESC

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  Future<void> _loadRecords() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      List<MaintenanceRecord> records;
      // Note: Repository search/filter methods likely rely on raw serviceType values.
      // With legacy support, we might need a more complex search if users type the new name
      // but the DB has the old name (or vice-versa). Simplified for now.
      if (_searchQuery.isNotEmpty) {
        records = await _repo.search(widget.user.id!, _searchQuery);
      } else if (_selectedFilter != null && _selectedFilter!.isNotEmpty) {
        records = await _repo.filterByType(widget.user.id!, _selectedFilter!);
      } else {
        records = await _repo.getAllWithOrder(
          widget.user.id!,
          orderBy: _sortBy,
          sortOrder: _sortOrder,
        );
      }
      // Apply sort if search/filter returns unsorted results
      if (_sortBy == "odometer") {
        records.sort((a, b) {
          final cmp = a.odometer.compareTo(b.odometer);
          return _sortOrder == "DESC" ? -cmp : cmp;
        });
      } else {
        records.sort((a, b) {
          final cmp = a.serviceDate.compareTo(b.serviceDate);
          return _sortOrder == "DESC" ? -cmp : cmp;
        });
      }
      setState(() {
        _records = records;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
        _loadError = 'Gagal memuat riwayat: $e';
      });
      debugPrint('[MotoCare] ServiceHistory _loadRecords EXCEPTION: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Riwayat Perawatan")),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      decoration: const InputDecoration(
                        labelText: "Cari jenis perawatan",
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (val) {
                        setState(() => _searchQuery = val);
                        _loadRecords();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  DropdownButton<String>(
                    hint: const Text("Filter"),
                    value: _selectedFilter,
                    items: [
                      const DropdownMenuItem<String>(
                        value: null,
                        child: Text("Semua"),
                      ),
                      ...ServiceTypes.all.map(
                        (type) => DropdownMenuItem<String>(
                          value: type,
                          child: Text(type),
                        ),
                      ),
                    ],
                    onChanged: (val) {
                      setState(() {
                        _selectedFilter = val;
                        _searchQuery = ""; // Reset search if filter applied
                      });
                      _loadRecords();
                    },
                  ),
                  const SizedBox(width: 8),
                  DropdownButton<String>(
                    value: _sortBy,
                    items: const [
                      DropdownMenuItem(
                        value: "service_date",
                        child: Text("Tanggal"),
                      ),
                      DropdownMenuItem(
                        value: "odometer",
                        child: Text("Kilometer"),
                      ),
                    ],
                    onChanged: (val) {
                      setState(() {
                        _sortBy = val!;
                        _sortOrder = _sortBy == "service_date" ? "DESC" : "ASC";
                      });
                      _loadRecords();
                    },
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: Icon(
                      _sortOrder == "DESC"
                          ? Icons.arrow_downward
                          : Icons.arrow_upward,
                    ),
                    onPressed: () {
                      setState(
                        () =>
                            _sortOrder = _sortOrder == "DESC" ? "ASC" : "DESC",
                      );
                      _loadRecords();
                    },
                  ),
                ],
              ),
            ),
            if (_loadError != null)
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.error_outline,
                          color: Colors.red,
                          size: 40,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _loadError!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.red),
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: _loadRecords,
                          child: const Text('Coba Lagi'),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              Expanded(
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : _records.isEmpty
                    ? const Center(
                        child: Text("Tidak ada riwayat ditemukan."),
                      )
                    : ListView.builder(
                        itemCount: _records.length,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemBuilder: (context, index) {
                          final record = _records[index];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            child: ListTile(
                              title: Text(
                                ServiceTypes.canonical(record.serviceType),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              subtitle: Text(
                                "Tanggal: ${Formatters.formatDate(record.serviceDate)}\nOdometer: ${record.odometer} km\nCatatan: ${record.notes ?? "Tidak ada"}",
                              ),
                              isThreeLine: true,
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    Formatters.formatCurrency(record.cost),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF1E3A8A),
                                      fontSize: 16,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Tooltip(
                                    message: "Edit catatan servis",
                                    child: IconButton(
                                      icon: const Icon(
                                        Icons.edit,
                                        color: Color(0xFF3B82F6),
                                        size: 22,
                                      ),
                                      constraints: const BoxConstraints(
                                        minWidth: 44,
                                        minHeight: 44,
                                      ),
                                      onPressed: () async {
                                        final changed =
                                            await Navigator.push<bool>(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    AddEditServiceScreen(
                                                      user: widget.user,
                                                      record: record,
                                                    ),
                                              ),
                                            );
                                        if (changed == true) {
                                          _loadRecords();
                                        }
                                      },
                                    ),
                                  ),
                                  Tooltip(
                                    message: "Hapus catatan servis",
                                    child: IconButton(
                                      key: Key('delete_service_${record.id}'),
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        color: Color(0xFFEF4444),
                                        size: 22,
                                      ),
                                      constraints: const BoxConstraints(
                                        minWidth: 44,
                                        minHeight: 44,
                                      ),
                                      onPressed: () => _confirmDelete(record),
                                    ),
                                  ),
                                ],
                              ),
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ServiceDetailScreen(
                                      user: widget.user,
                                      record: record,
                                    ),
                                  ),
                                ).then((changed) {
                                  if (changed == true) _loadRecords();
                                });
                              },
                            ),
                          );
                        },
                      ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(MaintenanceRecord record) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text("Hapus Catatan"),
        content: Text(
          "Hapus catatan ${ServiceTypes.canonical(record.serviceType)} "
          "(${Formatters.formatDate(record.serviceDate)})?",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text("Batal"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text(
              "Hapus",
              style: TextStyle(color: Color(0xFFEF4444)),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _repo.delete(record.id!, widget.user.id!);
      if (!mounted) return;
      _loadRecords();
      messenger.showSnackBar(
        const SnackBar(content: Text("Catatan berhasil dihapus.")),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text("Gagal menghapus catatan: $e")),
      );
    }
  }
}
