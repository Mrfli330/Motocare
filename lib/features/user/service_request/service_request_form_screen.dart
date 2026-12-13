import 'dart:io';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:motocare/data/models/service_request_model.dart';
import 'package:motocare/data/models/motorcycle_model.dart';
import 'package:motocare/data/repositories/service_request_repository.dart';
import 'package:motocare/data/repositories/motorcycle_repository.dart';
import 'package:motocare/services/damage_report_storage_service.dart';

/// Form buat laporan kerusakan User (online via Supabase `service_requests`).
///
/// Opsional: pilih 1 file foto (upload ke bucket `damage-reports` setelah
/// laporan dibuat). Foto disimpan sebagai `request_attachments`.
class ServiceRequestFormScreen extends StatefulWidget {
  final String userId;
  final String workshopId;
  final String requestNumber;

  const ServiceRequestFormScreen({
    super.key,
    required this.userId,
    required this.workshopId,
    required this.requestNumber,
  });

  @override
  State<ServiceRequestFormScreen> createState() =>
      _ServiceRequestFormScreenState();
}

class _ServiceRequestFormScreenState extends State<ServiceRequestFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final ServiceRequestRepository _repo = ServiceRequestRepository();
  final MotorcycleRepository _motoRepo = MotorcycleRepository();

  List<MotorcycleModel> _motorcycles = const <MotorcycleModel>[];
  String? _selectedMotorcycleId;
  String? _photoPath;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadMotorcycles();
  }

  Future<void> _loadMotorcycles() async {
    final list = await _motoRepo.listMine();
    if (!mounted) return;
    setState(() {
      _motorcycles = list;
      if (list.isNotEmpty) {
        _selectedMotorcycleId = list.first.id;
      }
      _loading = false;
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final motoId = _selectedMotorcycleId;
    if (motoId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih kendaraan terlebih dahulu')),
      );
      return;
    }
    setState(() => _saving = true);
    final storageService = DamageReportStorageService();
    try {
      final created = await _repo.add(
        ServiceRequestModel(
          id: '',
          requestNumber: widget.requestNumber,
          userId: widget.userId,
          workshopId: widget.workshopId,
          motorcycleId: motoId,
          title: _title.text.trim(),
          description: _description.text.trim(),
        ),
      );
      if (_photoPath != null && storageService.isOnline) {
        final fileName =
            'foto-${DateTime.now().millisecondsSinceEpoch}.jpg';
        final path =
            DamageReportStorageService.serviceRequestPath(
              widget.userId,
              created.id,
              fileName,
            );
        await storageService.upload(
          userId: widget.userId,
          serviceRequestId: created.id,
          fileName: fileName,
          fileBytes: await File(_photoPath!).readAsBytes(),
        );
        await _repo.addAttachment(created.id, path);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menyimpan: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickPhoto() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      dialogTitle: 'Pilih foto kerusakan',
    );
    final path = result?.files.singleOrNull?.path;
    if (path == null) return;
    setState(() => _photoPath = path);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Buat Laporan Kerusakan')),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DropdownButtonFormField<String>(
                        initialValue: _selectedMotorcycleId,
                        decoration: const InputDecoration(
                          labelText: 'Kendaraan',
                          prefixIcon: Icon(Icons.two_wheeler),
                        ),
                        items: _motorcycles
                            .map((m) => DropdownMenuItem(
                                  value: m.id,
                                  child: Text(m.displayName),
                                ))
                            .toList(),
                        onChanged: (v) =>
                            setState(() => _selectedMotorcycleId = v),
                        validator: (v) =>
                            (v == null) ? 'Kendaraan wajib dipilih' : null,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _title,
                        decoration: const InputDecoration(
                          labelText: 'Judul Kerusakan',
                          prefixIcon: Icon(Icons.report_problem),
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Judul wajib diisi'
                            : null,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _description,
                        decoration: const InputDecoration(
                          labelText: 'Deskripsi',
                          prefixIcon: Icon(Icons.notes),
                        ),
                        maxLines: 4,
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Deskripsi wajib diisi'
                            : null,
                      ),
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        onPressed: _pickPhoto,
                        icon: const Icon(Icons.attach_file),
                        label: Text(
                          _photoPath == null ? 'Tambah Foto' : 'Foto Dipilih',
                        ),
                      ),
                      const SizedBox(height: 24),
                      ElevatedButton.icon(
                        onPressed: _saving ? null : _save,
                        icon: _saving
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.send),
                        label: const Text('Kirim Laporan'),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
