import 'package:flutter/material.dart';
import 'package:motocare/data/models/workshop_model.dart';
import 'package:motocare/features/workshops/workshop_form_screen.dart';
import 'package:motocare/features/workshops/workshop_map_service.dart';

/// Halaman daftar dan pengelolaan seluruh lokasi/cabang bengkel milik Owner.
class OwnerWorkshopListScreen extends StatefulWidget {
  final String ownerId;

  const OwnerWorkshopListScreen({super.key, required this.ownerId});

  @override
  State<OwnerWorkshopListScreen> createState() =>
      _OwnerWorkshopListScreenState();
}

class _OwnerWorkshopListScreenState extends State<OwnerWorkshopListScreen> {
  final WorkshopMapService _service = WorkshopMapService(null);
  List<WorkshopModel> _workshops = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await _service.getOwnWorkshops(
        widget.ownerId,
        onlyActive: false,
      );
      if (!mounted) return;
      setState(() {
        _workshops = rows;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Gagal memuat lokasi bengkel: $e';
        _loading = false;
      });
    }
  }

  Future<void> _openForm({WorkshopModel? existing}) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => WorkshopFormScreen(
          existing: existing,
          ownerId: widget.ownerId,
        ),
      ),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            existing == null
                ? 'Lokasi bengkel baru berhasil ditambahkan.'
                : 'Profil bengkel berhasil diperbarui.',
          ),
        ),
      );
      await _load();
    }
  }

  Future<void> _toggleActive(WorkshopModel ws) async {
    try {
      await _service.setWorkshopActive(
        workshopId: ws.id,
        isActive: !ws.isActive,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            !ws.isActive
                ? '${ws.name} diaktifkan.'
                : '${ws.name} dinonaktifkan.',
          ),
        ),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengubah status bengkel: $e')),
      );
    }
  }

  Future<void> _deleteWorkshop(WorkshopModel ws) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Lokasi Bengkel?'),
        content: Text(
          'Hapus lokasi "${ws.name}"? Data terkait seperti booking atau percakapan pada lokasi ini dapat ikut terhapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _service.deleteWorkshop(ws.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${ws.name} berhasil dihapus.')),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menghapus lokasi bengkel: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lokasi Bengkel Saya'),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        backgroundColor: const Color(0xFFF97316),
        icon: const Icon(Icons.add_location_alt, color: Colors.white),
        label: const Text(
          'Tambah Lokasi Bengkel',
          style: TextStyle(color: Colors.white),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: _load,
                          child: const Text('Coba Lagi'),
                        ),
                      ],
                    ),
                  ),
                )
              : _workshops.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.store_mall_directory_outlined,
                              size: 64,
                              color: Colors.grey,
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Belum ada lokasi bengkel terdaftar.',
                              style: TextStyle(color: Colors.grey),
                            ),
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              onPressed: () => _openForm(),
                              icon: const Icon(Icons.add_location_alt),
                              label: const Text('Tambah Lokasi Bengkel'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
                        itemCount: _workshops.length,
                        itemBuilder: (context, index) {
                          final ws = _workshops[index];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          ws.name,
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFF1E3A8A),
                                          ),
                                        ),
                                      ),
                                      Chip(
                                        label: Text(
                                          ws.isActive ? 'Aktif' : 'Nonaktif',
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                        backgroundColor: ws.isActive
                                            ? Colors.green.withValues(alpha: 0.14)
                                            : Colors.grey.withValues(alpha: 0.2),
                                        labelStyle: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: ws.isActive
                                              ? Colors.green.shade800
                                              : Colors.grey.shade700,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(ws.address),
                                  if (ws.operatingHours != null &&
                                      ws.operatingHours!.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(
                                        'Jam: ${ws.operatingHours}',
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ),
                                  if (ws.phoneNumber != null &&
                                      ws.phoneNumber!.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(
                                        'Telp: ${ws.phoneNumber}',
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ),
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      ws.hasCoordinates
                                          ? 'Koordinat: ${ws.latitude!.toStringAsFixed(5)}, ${ws.longitude!.toStringAsFixed(5)}'
                                          : 'Koordinat belum diatur',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: ws.hasCoordinates
                                            ? Colors.grey.shade700
                                            : Colors.orange.shade800,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      OutlinedButton.icon(
                                        onPressed: () =>
                                            _openForm(existing: ws),
                                        icon: const Icon(Icons.edit, size: 16),
                                        label: const Text('Edit'),
                                      ),
                                      OutlinedButton.icon(
                                        onPressed: () => _toggleActive(ws),
                                        icon: Icon(
                                          ws.isActive
                                              ? Icons.visibility_off_outlined
                                              : Icons.visibility_outlined,
                                          size: 16,
                                        ),
                                        label: Text(
                                          ws.isActive
                                              ? 'Nonaktifkan'
                                              : 'Aktifkan',
                                        ),
                                      ),
                                      OutlinedButton.icon(
                                        onPressed: () => _deleteWorkshop(ws),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: Colors.red,
                                        ),
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          size: 16,
                                        ),
                                        label: const Text('Hapus'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
