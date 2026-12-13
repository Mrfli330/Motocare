import "package:flutter/material.dart";
import "package:motocare/data/models/user_model.dart";
import "package:motocare/data/models/inventory_item_model.dart";
import "package:motocare/data/repositories/inventory_repository.dart";
import "package:motocare/utils/formatters.dart";

class AddEditInventoryScreen extends StatefulWidget {
  final UserModel owner;
  final InventoryItem? item;

  const AddEditInventoryScreen({super.key, required this.owner, this.item});

  @override
  State<AddEditInventoryScreen> createState() => _AddEditInventoryScreenState();
}

class _AddEditInventoryScreenState extends State<AddEditInventoryScreen> {
  final _formKey = GlobalKey<FormState>();
  final InventoryRepository _repo = InventoryRepository();

  late TextEditingController _nameController;
  late TextEditingController _categoryController;
  late TextEditingController _codeController;
  late TextEditingController _stockController;
  late TextEditingController _minStockController;
  late TextEditingController _priceController;
  late TextEditingController _buyPriceController;
  late TextEditingController _descController;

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
    final item = widget.item;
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

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    try {
      final now = DateTime.now().toIso8601String();
      final category = _categoryController.text.trim().isEmpty
          ? _selectedCategory
          : _categoryController.text.trim();
      final newStock = Formatters.parseNumber(_stockController.text);

      // Check for duplicate item code
      final exists = await _repo.itemCodeExists(
        widget.owner.id!,
        _codeController.text.trim(),
        excludeId: widget.item?.id,
      );
      if (exists) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text("Kode item sudah ada.")));
        }
        setState(() => _isLoading = false);
        return;
      }

      if (widget.item == null) {
        final item = InventoryItem(
          ownerId: widget.owner.id!,
          itemName: _nameController.text.trim(),
          category: category,
          itemCode: _codeController.text.trim(),
          stock: newStock,
          minimumStock: Formatters.parseNumber(_minStockController.text),
          sellingPrice: Formatters.parseNumber(_priceController.text),
          buyingPrice: Formatters.parseNumber(_buyPriceController.text),
          description: _descController.text.trim().isEmpty
              ? null
              : _descController.text.trim(),
          createdAt: now,
        );
        final newItemId = await _repo.insertItem(item);
        // Catat transaksi stok masuk awal secara otomatis agar riwayat
        // transaksi stok konsisten dengan stok barang yang ditambahkan.
        if (newStock > 0) {
          await _repo.recordStockAdjustment(
            inventoryId: newItemId,
            ownerId: widget.owner.id!,
            delta: newStock,
            date: now.split("T").first,
            notes: "Stok awal barang baru",
          );
        }
      } else {
        final oldStock = widget.item!.stock;
        final updated = widget.item!.copyWith(
          itemName: _nameController.text.trim(),
          category: category,
          itemCode: _codeController.text.trim(),
          stock: newStock,
          minimumStock: Formatters.parseNumber(_minStockController.text),
          sellingPrice: Formatters.parseNumber(_priceController.text),
          buyingPrice: Formatters.parseNumber(_buyPriceController.text),
          description: _descController.text.trim().isEmpty
              ? null
              : _descController.text.trim(),
          updatedAt: now,
        );
        await _repo.updateItem(updated);
        // Selaraskan riwayat transaksi dengan perubahan stok manual.
        await _repo.recordStockAdjustment(
          inventoryId: updated.id!,
          ownerId: updated.ownerId,
          delta: newStock - oldStock,
          date: now.split("T").first,
        );
      }

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Barang berhasil disimpan!")),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text("Gagal: $e")));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.item != null;
    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(title: Text(isEditing ? "Ubah Barang" : "Tambah Barang")),
      body: SafeArea(
        top: false,
        child: Builder(
          builder: (context) {
            // SafeArea di atas hanya menangani padding sistem (status/nav bar).
            // resizeToAvoidBottomInset menangani keyboard: viewInsets sudah
            // dikonsumsi Scaffold, jadi tidak boleh ditambahkan lagi di sini
            // agar tidak terjadi padding ganda.
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _nameController,
                      decoration: const InputDecoration(
                        labelText: "Nama Barang",
                        prefixIcon: Icon(Icons.label),
                      ),
                      validator: (val) => val == null || val.isEmpty
                          ? "Masukkan nama barang"
                          : null,
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _selectedCategory,
                            decoration: const InputDecoration(
                              labelText: "Kategori",
                            ),
                            items: _categories.map((cat) {
                              return DropdownMenuItem(
                                value: cat,
                                child: Text(cat),
                              );
                            }).toList(),
                            onChanged: (val) {
                              setState(() => _selectedCategory = val!);
                              _categoryController.clear();
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _categoryController,
                      decoration: const InputDecoration(
                        labelText: "Atau masukkan kategori sendiri",
                        prefixIcon: Icon(Icons.category),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _codeController,
                      decoration: const InputDecoration(
                        labelText: "Kode Barang / SKU",
                        prefixIcon: Icon(Icons.qr_code),
                      ),
                      validator: (val) => val == null || val.isEmpty
                          ? "Masukkan kode barang"
                          : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _stockController,
                      decoration: const InputDecoration(
                        labelText: "Stok Saat Ini",
                        prefixIcon: Icon(Icons.inventory),
                      ),
                      keyboardType: TextInputType.number,
                      inputFormatters: [ThousandsSeparatorInputFormatter()],
                      validator: (val) => Formatters.parseNumber(val ?? "") < 0
                          ? "Stok tidak boleh negatif"
                          : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _minStockController,
                      decoration: const InputDecoration(
                        labelText: "Batas Minimum Stok",
                        prefixIcon: Icon(Icons.warning_amber),
                      ),
                      keyboardType: TextInputType.number,
                      inputFormatters: [ThousandsSeparatorInputFormatter()],
                      validator: (val) => Formatters.parseNumber(val ?? "") < 0
                          ? "Stok minimum tidak boleh negatif"
                          : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _priceController,
                      decoration: const InputDecoration(
                        labelText: "Harga Jual (Rp)",
                        prefixIcon: Icon(Icons.attach_money),
                      ),
                      keyboardType: TextInputType.number,
                      inputFormatters: [ThousandsSeparatorInputFormatter()],
                      validator: (val) => Formatters.parseNumber(val ?? "") < 0
                          ? "Harga jual tidak boleh negatif"
                          : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _buyPriceController,
                      decoration: const InputDecoration(
                        labelText: "Harga Beli / Modal (Rp)",
                        prefixIcon: Icon(Icons.attach_money),
                      ),
                      keyboardType: TextInputType.number,
                      inputFormatters: [ThousandsSeparatorInputFormatter()],
                      validator: (val) => Formatters.parseNumber(val ?? "") < 0
                          ? "Harga beli tidak boleh negatif"
                          : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _descController,
                      decoration: const InputDecoration(
                        labelText: "Deskripsi / Catatan (Opsional)",
                        prefixIcon: Icon(Icons.note),
                      ),
                      maxLines: 3,
                    ),
                    const SizedBox(height: 32),
                    ElevatedButton(
                      onPressed: _isLoading ? null : _save,
                      child: _isLoading
                          ? const CircularProgressIndicator(color: Colors.white)
                          : Text(
                              isEditing ? "Perbarui Barang" : "Simpan Barang",
                            ),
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
