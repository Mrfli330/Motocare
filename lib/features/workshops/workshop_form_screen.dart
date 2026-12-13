
// ignore_for_file: public_member_api_docs

import 'package:flutter/material.dart';
import 'package:motocare/data/models/workshop_model.dart';
import 'package:motocare/features/workshops/coordinate_picker_screen.dart';
import 'package:motocare/features/workshops/workshop_map_service.dart';
import 'package:motocare/services/supabase_service.dart';

/// Form untuk membuat atau mengubah profil bengkel milik Owner.
class WorkshopFormScreen extends StatefulWidget {
  /// null berarti membuat bengkel baru.
  final WorkshopModel? existing;

  /// ID pengguna dari Supabase Auth.
  final String ownerId;

  const WorkshopFormScreen({
    super.key,
    this.existing,
    required this.ownerId,
  });

  @override
  State<WorkshopFormScreen> createState() => _WorkshopFormScreenState();
}

class _WorkshopFormScreenState extends State<WorkshopFormScreen> {
  final _formKey = GlobalKey<FormState>();

  final _service = WorkshopMapService(
    SupabaseService.instance?.client,
  );

  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _hoursCtrl;

  double? _lat;
  double? _lng;

  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();

    _nameCtrl = TextEditingController(
      text: widget.existing?.name ?? '',
    );

    _descCtrl = TextEditingController(
      text: widget.existing?.description ?? '',
    );

    _addressCtrl = TextEditingController(
      text: widget.existing?.address ?? '',
    );

    _phoneCtrl = TextEditingController(
      text: widget.existing?.phoneNumber ?? '',
    );

    _hoursCtrl = TextEditingController(
      text: widget.existing?.operatingHours ?? '',
    );

    _lat = widget.existing?.latitude;
    _lng = widget.existing?.longitude;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _addressCtrl.dispose();
    _phoneCtrl.dispose();
    _hoursCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final supabase = SupabaseService.instance;

      if (supabase == null) {
        throw const WorkshopMapServiceException(
          'Supabase belum terkonfigurasi. Periksa koneksi aplikasi.',
        );
      }

      // Gunakan identitas dari sesi Supabase Auth yang sedang aktif.
      // Jangan menggunakan ID pengguna SQLite sebagai owner_id.
      final currentUser = supabase.client.auth.currentUser;

      if (currentUser == null) {
        throw const WorkshopMapServiceException(
          'Sesi Supabase tidak ditemukan. Silakan login kembali.',
        );
      }

      final authenticatedOwnerId = currentUser.id;

      if (authenticatedOwnerId != widget.ownerId) {
        throw const WorkshopMapServiceException(
          'Identitas akun tidak sesuai dengan sesi login. '
          'Silakan keluar dan login kembali.',
        );
      }

      // Pastikan bengkel yang diedit benar-benar milik akun aktif.
      if (widget.existing != null &&
          widget.existing!.ownerId != authenticatedOwnerId) {
        throw const WorkshopMapServiceException(
          'Anda tidak memiliki izin untuk mengubah profil bengkel ini.',
        );
      }

      final fields = <String, dynamic>{
        'name': _nameCtrl.text.trim(),
        'description': _descCtrl.text.trim().isEmpty
            ? null
            : _descCtrl.text.trim(),
        'address': _addressCtrl.text.trim(),
        'phone_number': _phoneCtrl.text.trim().isEmpty
            ? null
            : _phoneCtrl.text.trim(),
        'operating_hours': _hoursCtrl.text.trim().isEmpty
            ? null
            : _hoursCtrl.text.trim(),
        'latitude': _lat,
        'longitude': _lng,
      };

      if (widget.existing != null) {
        // Perbarui bengkel yang sudah ada.
        await _service.upsertWorkshop(
          workshopId: widget.existing!.id,
          fields: fields,
        );
      } else {
        // Buat bengkel baru.
        // owner_id selalu berasal dari Supabase Auth.
        await supabase.client.from('workshops').insert({
          ...fields,
          'owner_id': authenticatedOwnerId,
        });
      }

      if (!mounted) return;

      // Kembali dengan nilai true hanya jika operasi tidak melempar error.
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _error = _friendlyError(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  String _friendlyError(Object error) {
    final message = error.toString();

    if (message.contains('duplicate key')) {
      return 'Profil bengkel dengan data tersebut sudah terdaftar.';
    }

    if (message.contains('row-level security') ||
        message.contains('permission denied') ||
        message.contains('42501')) {
      return 'Supabase menolak penyimpanan. Periksa izin akun '
          'dan kebijakan akses bengkel.';
    }

    if (message.contains('SocketException') ||
        message.contains('Failed host lookup')) {
      return 'Tidak dapat terhubung ke internet. Periksa koneksi Anda.';
    }

    if (message.contains('JWT') ||
        message.contains('token') ||
        message.contains('Auth')) {
      return 'Sesi login bermasalah. Silakan login kembali.';
    }

    return message;
  }

  Future<void> _pickCoordinates() async {
    final result = await Navigator.of(context).push<(double, double)>(
      MaterialPageRoute(
        builder: (_) => CoordinatePickerScreen(
          initialLat: _lat,
          initialLng: _lng,
        ),
      ),
    );

    if (!mounted || result == null) return;

    setState(() {
      _lat = result.$1;
      _lng = result.$2;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.existing == null
              ? 'Tambah Bengkel'
              : 'Ubah Bengkel',
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                Card(
                  color: Colors.red.shade50,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.error_outline,
                          color: Colors.red.shade700,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _error!,
                            style: TextStyle(
                              color: Colors.red.shade900,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              TextFormField(
                controller: _nameCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nama bengkel',
                  prefixIcon: Icon(Icons.store),
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Nama bengkel wajib diisi.';
                  }
                  return null;
                },
              ),

              const SizedBox(height: 12),

              TextFormField(
                controller: _descCtrl,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Deskripsi',
                  prefixIcon: Icon(Icons.description_outlined),
                  border: OutlineInputBorder(),
                ),
                maxLines: 2,
              ),

              const SizedBox(height: 12),

              TextFormField(
                controller: _addressCtrl,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Alamat',
                  prefixIcon: Icon(Icons.location_on_outlined),
                  border: OutlineInputBorder(),
                ),
                maxLines: 2,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Alamat bengkel wajib diisi.';
                  }
                  return null;
                },
              ),

              const SizedBox(height: 12),

              TextFormField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Nomor telepon',
                  prefixIcon: Icon(Icons.phone_outlined),
                  border: OutlineInputBorder(),
                ),
              ),

              const SizedBox(height: 12),

              TextFormField(
                controller: _hoursCtrl,
                decoration: const InputDecoration(
                  labelText: 'Jam operasional',
                  hintText: 'Contoh: Senin-Sabtu, 08.00-17.00',
                  prefixIcon: Icon(Icons.access_time),
                  border: OutlineInputBorder(),
                ),
              ),

              const SizedBox(height: 16),

              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.blue.withValues(alpha: 0.2),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Lokasi Bengkel',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _lat != null && _lng != null
                          ? 'Koordinat: $_lat, $_lng'
                          : 'Koordinat belum dipilih.',
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _saving ? null : _pickCoordinates,
                      icon: const Icon(Icons.map_outlined),
                      label: const Text('Pilih dari peta'),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              SizedBox(
                height: 50,
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Simpan Profil Bengkel',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
