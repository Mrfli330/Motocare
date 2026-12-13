import 'package:flutter/material.dart';
import 'package:motocare/data/models/motorcycle_model.dart';
import 'package:motocare/data/repositories/motorcycle_repository.dart';

/// Form tambah/edit kendaraan User (online via Supabase `motorcycles`).
///
/// Bila Supabase tidak terkonfigurasi (mode offline), aksi simpan akan
/// mengembalikan error yang ditampilkan ke pengguna.
class MotorcycleFormScreen extends StatefulWidget {
  /// UUID auth user (pemilik kendaraan).
  final String userId;

  /// Bila diisi, layar dalam mode edit untuk kendaraan tersebut.
  final MotorcycleModel? existing;

  const MotorcycleFormScreen({super.key, required this.userId, this.existing});

  @override
  State<MotorcycleFormScreen> createState() => _MotorcycleFormScreenState();
}

class _MotorcycleFormScreenState extends State<MotorcycleFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _brand = TextEditingController();
  final _model = TextEditingController();
  final _year = TextEditingController();
  final _plate = TextEditingController();
  final _odometer = TextEditingController();

  final MotorcycleRepository _repo = MotorcycleRepository();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _brand.text = e.brand;
      _model.text = e.model;
      _year.text = e.year > 0 ? '${e.year}' : '';
      _plate.text = e.licensePlate;
      _odometer.text = e.odometer > 0 ? '${e.odometer}' : '';
    }
  }

  @override
  void dispose() {
    _brand.dispose();
    _model.dispose();
    _year.dispose();
    _plate.dispose();
    _odometer.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final year = int.tryParse(_year.text.trim()) ?? 0;
      final odometer = int.tryParse(_odometer.text.trim()) ?? 0;
      if (widget.existing != null) {
        await _repo.update(
          id: widget.existing!.id,
          fields: {
            'brand': _brand.text.trim(),
            'model': _model.text.trim(),
            'year': year,
            'license_plate': _plate.text.trim(),
            'odometer': odometer,
          },
        );
      } else {
        await _repo.add(
          MotorcycleModel(
            id: '',
            userId: widget.userId,
            brand: _brand.text.trim(),
            model: _model.text.trim(),
            year: year,
            licensePlate: _plate.text.trim(),
            odometer: odometer,
          ),
        );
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

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return Scaffold(
      appBar: AppBar(title: Text(isEdit ? 'Edit Kendaraan' : 'Tambah Kendaraan')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _brand,
                  decoration: const InputDecoration(
                    labelText: 'Merk (Brand)',
                    prefixIcon: Icon(Icons.factory),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty)
                          ? 'Merk wajib diisi'
                          : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _model,
                  decoration: const InputDecoration(
                    labelText: 'Model',
                    prefixIcon: Icon(Icons.two_wheeler),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Model wajib diisi' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _year,
                  decoration: const InputDecoration(
                    labelText: 'Tahun',
                    prefixIcon: Icon(Icons.calendar_month),
                  ),
                  keyboardType: TextInputType.number,
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Tahun wajib diisi';
                    final y = int.tryParse(v.trim());
                    if (y == null || y < 1900 || y > 2100) {
                      return 'Tahun tidak valid';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _plate,
                  decoration: const InputDecoration(
                    labelText: 'Plat Nomor',
                    prefixIcon: Icon(Icons.confirmation_number),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Plat wajib diisi' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _odometer,
                  decoration: const InputDecoration(
                    labelText: 'Odometer (KM)',
                    prefixIcon: Icon(Icons.speed),
                  ),
                  keyboardType: TextInputType.number,
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return null;
                    final o = int.tryParse(v.trim());
                    if (o == null || o < 0) return 'Odometer tidak valid';
                    return null;
                  },
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save),
                  label: const Text('Simpan Kendaraan'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
