import "package:flutter/material.dart";
import "package:motocare/data/models/user_model.dart";
import "package:motocare/data/models/inventory_item_model.dart";
import "package:motocare/data/repositories/inventory_repository.dart";
import "package:motocare/features/owner/inventory/add_edit_inventory_screen.dart";
import "package:motocare/utils/formatters.dart";

class InventoryListScreen extends StatefulWidget {
  final UserModel owner;
  const InventoryListScreen({super.key, required this.owner});

  @override
  State<InventoryListScreen> createState() => _InventoryListScreenState();
}

class _InventoryListScreenState extends State<InventoryListScreen> {
  final InventoryRepository _repo = InventoryRepository();
  List<InventoryItem> _items = [];
  bool _isLoading = true;
  String _searchQuery = "";
  String? _selectedCategory;

  @override
  void initState() {
    super.initState();
    _loadItems();
  }

  Future<void> _loadItems() async {
    setState(() => _isLoading = true);
    try {
      List<InventoryItem> items;
      if (_searchQuery.isNotEmpty) {
        items = await _repo.search(widget.owner.id!, _searchQuery);
      } else if (_selectedCategory != null && _selectedCategory!.isNotEmpty) {
        items = await _repo.filterByCategory(
          widget.owner.id!,
          _selectedCategory!,
        );
      } else {
        items = await _repo.getAll(widget.owner.id!);
      }
      setState(() {
        _items = items;
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Manajemen Inventaris")),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: const InputDecoration(
                      labelText: "Cari nama barang",
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (val) {
                      setState(() => _searchQuery = val);
                      _loadItems();
                    },
                  ),
                ),
                const SizedBox(width: 12),
                FutureBuilder<List<String>>(
                  future: _repo.getCategories(widget.owner.id!),
                  builder: (context, snapshot) {
                    final categories = snapshot.data ?? [];
                    return DropdownButton<String?>(
                      value: _selectedCategory,
                      hint: const Text("Kategori"),
                      items: [
                        const DropdownMenuItem(
                          value: null,
                          child: Text("Semua"),
                        ),
                        ...categories.map(
                          (cat) =>
                              DropdownMenuItem(value: cat, child: Text(cat)),
                        ),
                      ],
                      onChanged: (val) {
                        setState(() => _selectedCategory = val);
                        _loadItems();
                      },
                    );
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _items.isEmpty
                ? const Center(child: Text("Belum ada barang inventaris."))
                : ListView.builder(
                    itemCount: _items.length,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemBuilder: (context, index) {
                      final item = _items[index];
                      final isLowStock = item.stock <= item.minimumStock;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: isLowStock
                              ? const BorderSide(
                                  color: Colors.redAccent,
                                  width: 2,
                                )
                              : BorderSide.none,
                        ),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: isLowStock
                                ? Colors.red.shade100
                                : Colors.blue.shade100,
                            child: Icon(
                              Icons.inventory_2,
                              color: isLowStock ? Colors.red : Colors.blue,
                            ),
                          ),
                          title: Text(
                            item.itemName,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            "Kode: ${item.itemCode}\nKategori: ${item.category}\nStok: ${Formatters.formatNumber(item.stock)} (Min: ${Formatters.formatNumber(item.minimumStock)})\nHarga Jual: ${Formatters.formatCurrency(item.sellingPrice)}",
                          ),
                          isThreeLine: true,
                          trailing: PopupMenuButton<String>(
                            onSelected: (value) {
                              if (value == 'edit') {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => AddEditInventoryScreen(
                                      owner: widget.owner,
                                      item: item,
                                    ),
                                  ),
                                ).then((_) => _loadItems());
                              } else if (value == 'delete') {
                                _showDeleteConfirmation(item);
                              }
                            },
                            itemBuilder: (context) => [
                              const PopupMenuItem(
                                value: 'edit',
                                child: Text('Edit Barang'),
                              ),
                              const PopupMenuItem(
                                value: 'delete',
                                child: Text('Hapus Barang'),
                              ),
                            ],
                          ),
                          onTap: () {
                            // Re-added onTap as per original design requirement but moved edit logic to popup
                          },
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => AddEditInventoryScreen(owner: widget.owner),
            ),
          ).then((_) => _loadItems());
        },
        backgroundColor: const Color(0xFFF97316),
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text(
          "Tambah Barang",
          style: TextStyle(color: Colors.white),
        ),
      ),
    );
  }

  void _showDeleteConfirmation(InventoryItem item) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus Barang'),
        content: Text('Apakah Anda yakin ingin menghapus ${item.itemName}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () async {
              final hasTx = await _repo.hasTransactions(
                item.id!,
                widget.owner.id!,
              );
              if (!mounted) return;
              if (hasTx) {
                await _repo.archiveItem(item.id!, widget.owner.id!);
                if (!mounted) return;
                ScaffoldMessenger.of(this.context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Barang diarsipkan karena memiliki riwayat transaksi',
                    ),
                  ),
                );
              } else {
                await _repo.deleteItem(item.id!, widget.owner.id!);
                if (!mounted) return;
                ScaffoldMessenger.of(this.context).showSnackBar(
                  const SnackBar(content: Text('Barang berhasil dihapus')),
                );
              }
              Navigator.pop(this.context);
              _loadItems();
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
  }
}
