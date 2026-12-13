import 'package:flutter/material.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/data/models/inventory_model.dart';
import 'package:motocare/data/repositories/supabase_inventory_repository.dart';
import 'package:motocare/utils/formatters.dart';

class AddEditInventoryOnlineScreen extends StatefulWidget {
  final UserModel owner;
  final String workshopId;
  final SupabaseInventoryRepository? repository;
  final InventoryModel? existing;

  const AddEditInventoryOnlineScreen({
    super.key,
    required this.owner,
    required this.workshopId,
    this.repository,
    this.existing,
  });

  @override
  State<AddEditInventoryOnlineScreen> createState() =>
      _AddEditInventoryOnlineScreenState();
}

class _AddEditInventoryOnlineScreenState
    extends State<AddEditInventoryOnlineScreen> {
  final _formKey = GlobalKey<FormState>();
  late final SupabaseInventoryRepository _repo;

  late final TextEditingController _nameController;
  late final TextEditingController _categoryController;
  late final TextEditingController _codeController;
  late final TextEditingController _stockController;
  late final TextEditingController _minStockController;
  late final TextEditingController _priceController;
  late final TextEditingController _buyPriceController;
  late final TextEditingController _descController;

  bool _isLoading = false;

  final List<String> _categories = [
    "Oli & Pelumas",
    "Filter",
    "Busi",
    "Lampu",
    "Ban",
    "Rantai",
    "Kampas Rem",
    "Aki",
    "Sparepart Mesin",
    "Aksesoris",
    "Lainnya",
  ];

  String _selectedCategory = "Oli & Pelumas";

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? SupabaseInventoryRepository();
    final item = widget.existing;
    _nameController = TextEditingController(text: item?.itemName ?? "");
    _categoryController = TextEditingController(text: item?.category ?? "");
    _codeController = TextEditingController(text: item?.itemCode ?? "");
    _stockController = TextEditingController(
      text: Formatters.formatNumber(item?.stock ?? 0),
    );
    _minStockController = TextEditingController(
      text: Formatters.formatNumber(item?.minimumStock ?? 0),
    );
    _priceController = TextEditingController(
      text: Formatters.formatNumber(item?.sellingPrice ?? 0),
    );
    _buyPriceController = TextEditingController(
      text: Formatters.formatNumber(item?.buyingPrice ?? 0),
    );
    _descController = TextEditingController(text: item?.description ?? "");
    if (item != null && _categories.contains(item.category)) {
      _selectedCategory = item.category;
    } else {
      _selectedCategory = _categories.first;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _categoryController.dispose();
    _codeController.dispose();
    _stockController.dispose();
    _minStockController.dispose();
    _priceController.dispose();
    _buyPriceController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    try {
      final category = _categoryController.text.trim().isEmpty
          ? _selectedCategory
          : _categoryController.text.trim();
      final newStock = Formatters.parseNumber(_stockController.text);
      final minStock = Formatters.parseNumber(_minStockController.text);
      final sellPrice = Formatters.parseNumber(_priceController.text);
      final buyPrice = Formatters.parseNumber(_buyPriceController.text);
      final code = _codeController.text.trim();
      final desc = _descController.text.trim();

      if (widget.existing == null) {
        final model = InventoryModel(
          id: '',
          workshopId: widget.workshopId,
          itemName: _nameController.text.trim(),
          category: category,
          itemCode: code.isEmpty ? null : code,
          stock: newStock,
          minimumStock: minStock,
          sellingPrice: sellPrice,
          buyingPrice: buyPrice,
          description: desc.isEmpty ? null : desc,
          isArchived: false,
        );
        await _repo.add(model);
      } else {
        final updated = widget.existing!.copyWith(
          itemName: _nameController.text.trim(),
          category: category,
          itemCode: code.isEmpty ? null : code,
          stock: newStock,
          minimumStock: minStock,
          sellingPrice: sellPrice,
          buyingPrice: buyPrice,
          description: desc.isEmpty ? null : desc,
        );
        await _repo.update(updated);
      }

      if (mounted) {
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Barang berhasil disimpan!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menyimpan: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existing != null;
    return Scaffold(
      appBar: AppBar(title: Text(isEditing ? 'Ubah Barang' : 'Tambah Barang')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Nama Barang',
                    prefixIcon: Icon(Icons.label),
                  ),
                  validator: (val) =>
                      val == null || val.trim().isEmpty ? 'Masukkan nama barang' : null,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: _selectedCategory,
                  decoration: const InputDecoration(labelText: 'Kategori'),
                  items: _categories
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (val) {
                    setState(() => _selectedCategory = val!);
                    _categoryController.clear();
                  },
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _categoryController,
                  decoration: const InputDecoration(
                    labelText: 'Atau masukkan kategori sendiri',
                    prefixIcon: Icon(Icons.category),
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _codeController,
                  decoration: const InputDecoration(
                    labelText: 'Kode Barang / SKU',
                    prefixIcon: Icon(Icons.qr_code),
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _stockController,
                  decoration: const InputDecoration(
                    labelText: 'Stok Saat Ini',
                    prefixIcon: Icon(Icons.inventory),
                  ),
                  keyboardType: TextInputType.number,
                  inputFormatters: [ThousandsSeparatorInputFormatter()],
                  validator: (val) =>
                      Formatters.parseNumber(val ?? '') < 0 ? 'Stok tidak boleh negatif' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _minStockController,
                  decoration: const InputDecoration(
                    labelText: 'Batas Minimum Stok',
                    prefixIcon: Icon(Icons.warning_amber),
                  ),
                  keyboardType: TextInputType.number,
                  inputFormatters: [ThousandsSeparatorInputFormatter()],
                  validator: (val) =>
                      Formatters.parseNumber(val ?? '') < 0 ? 'Stok minimum tidak boleh negatif' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _priceController,
                  decoration: const InputDecoration(
                    labelText: 'Harga Jual (Rp)',
                    prefixIcon: Icon(Icons.attach_money),
                  ),
                  keyboardType: TextInputType.number,
                  inputFormatters: [ThousandsSeparatorInputFormatter()],
                  validator: (val) =>
                      Formatters.parseNumber(val ?? '') < 0 ? 'Harga jual tidak boleh negatif' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _buyPriceController,
                  decoration: const InputDecoration(
                    labelText: 'Harga Beli / Modal (Rp)',
                    prefixIcon: Icon(Icons.attach_money),
                  ),
                  keyboardType: TextInputType.number,
                  inputFormatters: [ThousandsSeparatorInputFormatter()],
                  validator: (val) =>
                      Formatters.parseNumber(val ?? '') < 0 ? 'Harga beli tidak boleh negatif' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _descController,
                  decoration: const InputDecoration(
                    labelText: 'Deskripsi / Catatan (Opsional)',
                    prefixIcon: Icon(Icons.note),
                  ),
                  maxLines: 3,
                ),
                const SizedBox(height: 32),
                ElevatedButton(
                  onPressed: _isLoading ? null : _save,
                  child: _isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(isEditing ? 'Perbarui Barang' : 'Simpan Barang'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
