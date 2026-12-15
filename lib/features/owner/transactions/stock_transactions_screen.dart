import "package:flutter/material.dart";
import "package:motocare/data/models/inventory_item_model.dart";
import "package:motocare/data/models/inventory_model.dart";
import "package:motocare/data/models/stock_transaction_model.dart";
import "package:motocare/data/models/user_model.dart";
import "package:motocare/data/repositories/inventory_repository.dart";
import "package:motocare/data/repositories/supabase_inventory_repository.dart";
import "package:motocare/features/owner/owner_inventory_adapter.dart";
import "package:motocare/services/notification_service.dart";
import "package:motocare/utils/formatters.dart";

class StockTransactionsScreen extends StatefulWidget {
  final UserModel owner;
  const StockTransactionsScreen({super.key, required this.owner});

  @override
  State<StockTransactionsScreen> createState() =>
      _StockTransactionsScreenState();
}

class _StockTransactionsScreenState extends State<StockTransactionsScreen> {
  final InventoryRepository _repo = InventoryRepository();
  final SupabaseInventoryRepository _onlineRepo = SupabaseInventoryRepository();

  bool _isOnlineMode = false;
  String? _workshopId;
  List<InventoryModel> _onlineItems = [];
  List<StockTransactionModel> _onlineTransactions = [];

  List<StockTransaction> _transactions = [];
  List<InventoryItem> _items = [];
  bool _isLoading = true;
  String? _selectedType;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final onlineBundle = await OwnerInventoryAdapter.loadOnlineBundle(
        fallbackOwnerId: widget.owner.id ?? 0,
        repository: _onlineRepo,
      );
      if (onlineBundle != null) {
        final filteredOnlineTx = _selectedType == null
            ? onlineBundle.onlineTransactions
            : onlineBundle.onlineTransactions.where((tx) {
                if (_selectedType == "IN") {
                  return tx.transactionType == StockTransactionType.inFlow;
                }
                if (_selectedType == "OUT") {
                  return tx.transactionType == StockTransactionType.outFlow;
                }
                return true;
              }).toList();
        if (!mounted) return;
        setState(() {
          _isOnlineMode = true;
          _workshopId = onlineBundle.workshopId;
          _onlineItems = onlineBundle.onlineItems;
          _onlineTransactions = filteredOnlineTx;
          _items = onlineBundle.mappedItems;
          _transactions = onlineBundle.mappedTransactions;
          _isLoading = false;
        });
        return;
      }

      final ownerId = widget.owner.id;
      if (ownerId == null) {
        if (!mounted) return;
        setState(() {
          _isOnlineMode = false;
          _items = [];
          _transactions = [];
          _isLoading = false;
        });
        return;
      }

      final items = await _repo.getAll(ownerId);
      final transactions = await _repo.getTransactions(
        ownerId,
        type: _selectedType,
      );
      if (!mounted) return;
      setState(() {
        _isOnlineMode = false;
        _workshopId = null;
        _onlineItems = [];
        _onlineTransactions = [];
        _items = items;
        _transactions = transactions;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memuat transaksi: $e')),
      );
    }
  }

  InventoryItem? _getItemById(int id) {
    try {
      return _items.firstWhere((item) => item.id == id);
    } catch (_) {
      return null;
    }
  }

  InventoryModel? _getOnlineItemById(String id) {
    try {
      return _onlineItems.firstWhere((item) => item.id == id);
    } catch (_) {
      return null;
    }
  }

  Future<void> _deleteOnlineTransaction(StockTransactionModel tx) async {
    final item = _getOnlineItemById(tx.inventoryId);
    final itemName = item?.itemName ?? "Barang Tidak Dikenal";
    final typeLabel =
        tx.transactionType == StockTransactionType.inFlow ? "IN" : "OUT";

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus Transaksi'),
        content: Text(
          'Apakah Anda yakin ingin menghapus transaksi ini?\n\n'
          'Barang: $itemName\n'
          'Jenis: $typeLabel\n'
          'Jumlah: ${tx.quantity}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              final nav = Navigator.of(dialogContext);
              try {
                await _onlineRepo.deleteTransaction(tx);
                if (!mounted) return;
                nav.pop();
                _loadData();
                messenger.showSnackBar(
                  const SnackBar(content: Text('Transaksi berhasil dihapus')),
                );
              } catch (e) {
                if (!mounted) return;
                nav.pop();
                messenger.showSnackBar(
                  SnackBar(content: Text('Gagal menghapus: $e')),
                );
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteTransaction(StockTransaction tx) async {
    final item = _getItemById(tx.inventoryId);
    final itemName = item?.itemName ?? "Barang Tidak Dikenal";

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus Transaksi'),
        content: Text(
          'Apakah Anda yakin ingin menghapus transaksi ini?\n\n'
          'Barang: $itemName\n'
          'Jenis: ${tx.transactionType}\n'
          'Jumlah: ${tx.quantity}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              final nav = Navigator.of(dialogContext);
              try {
                await _repo.deleteTransaction(tx.id!, widget.owner.id!);
                if (!mounted) return;
                nav.pop();
                _loadData();
                messenger.showSnackBar(
                  const SnackBar(content: Text('Transaksi berhasil dihapus')),
                );
              } catch (e) {
                if (!mounted) return;
                nav.pop();
                messenger.showSnackBar(
                  SnackBar(content: Text('Gagal menghapus: $e')),
                );
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
  }

  void _showStockDialog(String type) {
    InventoryItem? selectedItem;
    InventoryModel? selectedOnlineItem;
    final quantityController = TextEditingController();
    final dateController = TextEditingController(
      text: DateTime.now().toIso8601String().split("T")[0],
    );
    final notesController = TextEditingController();
    final messenger = ScaffoldMessenger.of(context);

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          return AlertDialog(
            title: Text(type == "IN" ? "Stok Masuk" : "Stok Keluar"),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_isOnlineMode)
                    DropdownButtonFormField<InventoryModel>(
                      initialValue: selectedOnlineItem,
                      decoration: const InputDecoration(
                        labelText: "Pilih Barang",
                      ),
                      items: _onlineItems.map((item) {
                        return DropdownMenuItem(
                          value: item,
                          child: Text("${item.itemName} (Stok: ${item.stock})"),
                        );
                      }).toList(),
                      onChanged: (val) =>
                          setDialogState(() => selectedOnlineItem = val),
                    )
                  else
                    DropdownButtonFormField<InventoryItem>(
                      initialValue: selectedItem,
                      decoration: const InputDecoration(
                        labelText: "Pilih Barang",
                      ),
                      items: _items.map((item) {
                        return DropdownMenuItem(
                          value: item,
                          child: Text("${item.itemName} (Stok: ${item.stock})"),
                        );
                      }).toList(),
                      onChanged: (val) =>
                          setDialogState(() => selectedItem = val),
                    ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: quantityController,
                    decoration: const InputDecoration(labelText: "Jumlah"),
                    keyboardType: TextInputType.number,
                    inputFormatters: [ThousandsSeparatorInputFormatter()],
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: dateController,
                    decoration: const InputDecoration(labelText: "Tanggal"),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: notesController,
                    decoration: const InputDecoration(
                      labelText: "Catatan (Opsional)",
                    ),
                    maxLines: 2,
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text("Batal"),
              ),
              ElevatedButton(
                onPressed: () async {
                  if (_isOnlineMode && selectedOnlineItem == null) {
                    messenger.showSnackBar(
                      const SnackBar(
                        content: Text("Pilih barang terlebih dahulu"),
                      ),
                    );
                    return;
                  }
                  if (!_isOnlineMode && selectedItem == null) {
                    messenger.showSnackBar(
                      const SnackBar(
                        content: Text("Pilih barang terlebih dahulu"),
                      ),
                    );
                    return;
                  }
                  final qty = Formatters.parseNumber(quantityController.text);
                  if (qty <= 0) {
                    messenger.showSnackBar(
                      const SnackBar(
                        content: Text("Masukkan jumlah yang valid"),
                      ),
                    );
                    return;
                  }

                  try {
                    if (_isOnlineMode) {
                      final txType = type == "IN"
                          ? StockTransactionType.inFlow
                          : StockTransactionType.outFlow;
                      final parsedDate =
                          DateTime.tryParse(dateController.text.trim()) ??
                              DateTime.now();
                      await _onlineRepo.recordTransaction(
                        StockTransactionModel(
                          id: '',
                          inventoryId: selectedOnlineItem!.id,
                          workshopId: _workshopId!,
                          transactionType: txType,
                          quantity: qty,
                          transactionDate: parsedDate,
                          notes: notesController.text.trim().isEmpty
                              ? null
                              : notesController.text.trim(),
                        ),
                      );
                      final remainingStock = type == "IN"
                          ? selectedOnlineItem!.stock + qty
                          : selectedOnlineItem!.stock - qty;
                      if (type != "IN" &&
                          remainingStock <= selectedOnlineItem!.minimumStock) {
                        await NotificationService().showNotification(
                          selectedOnlineItem!.id.hashCode.abs(),
                          "Stok Menipis!",
                          "Stok ${selectedOnlineItem!.itemName} tinggal $remainingStock (Min: ${selectedOnlineItem!.minimumStock}).",
                        );
                      }
                    } else {
                      if (type == "IN") {
                        await _repo.stockIn(
                          inventoryId: selectedItem!.id!,
                          ownerId: widget.owner.id!,
                          quantity: qty,
                          date: dateController.text.trim(),
                          notes: notesController.text.trim().isEmpty
                              ? null
                              : notesController.text.trim(),
                        );
                      } else {
                        await _repo.stockOut(
                          inventoryId: selectedItem!.id!,
                          ownerId: widget.owner.id!,
                          quantity: qty,
                          date: dateController.text.trim(),
                          notes: notesController.text.trim().isEmpty
                              ? null
                              : notesController.text.trim(),
                        );
                      }

                      if (type != "IN") {
                        final updatedItem = await _repo.getById(
                          selectedItem!.id!,
                          widget.owner.id!,
                        );
                        if (updatedItem != null &&
                            updatedItem.stock <= updatedItem.minimumStock) {
                          await NotificationService().showNotification(
                            updatedItem.id!,
                            "Stok Menipis!",
                            "Stok ${updatedItem.itemName} tinggal ${updatedItem.stock} (Min: ${updatedItem.minimumStock}).",
                          );
                        }
                      }
                    }

                    if (!dialogContext.mounted) return;
                    Navigator.pop(dialogContext);
                    if (!mounted) return;
                    _loadData();
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(
                          type == "IN"
                              ? "Stok berhasil ditambahkan!"
                              : "Stok berhasil dikurangi!",
                        ),
                      ),
                    );
                  } catch (e) {
                    if (mounted) {
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(
                            "Gagal: ${e.toString().replaceAll("Exception: ", "")}",
                          ),
                        ),
                      );
                    }
                  }
                },
                child: const Text("Simpan"),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEmpty = _isOnlineMode
        ? _onlineTransactions.isEmpty
        : _transactions.isEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text("Riwayat Transaksi Stok"),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 8.0),
              child: Row(
                children: [
                  const Text(
                    "Filter:",
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(width: 12),
                  DropdownButton<String?>(
                    value: _selectedType,
                    hint: const Text("Filter"),
                    items: const [
                      DropdownMenuItem(value: null, child: Text("Semua")),
                      DropdownMenuItem(value: "IN", child: Text("Masuk")),
                      DropdownMenuItem(value: "OUT", child: Text("Keluar")),
                    ],
                    onChanged: (val) {
                      setState(() => _selectedType = val);
                      _loadData();
                    },
                  ),
                ],
              ),
            ),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : isEmpty
                      ? const Center(child: Text("Belum ada transaksi stok."))
                      : _isOnlineMode
                          ? ListView.builder(
                              itemCount: _onlineTransactions.length,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                              itemBuilder: (context, index) {
                                final tx = _onlineTransactions[index];
                                final item = _getOnlineItemById(tx.inventoryId);
                                final isIn = tx.transactionType ==
                                    StockTransactionType.inFlow;
                                final txDate = (tx.transactionDate ??
                                        tx.createdAt ??
                                        DateTime.now())
                                    .toIso8601String()
                                    .split('T')
                                    .first;
                                return Card(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  child: ListTile(
                                    leading: CircleAvatar(
                                      backgroundColor: isIn
                                          ? Colors.green.shade100
                                          : Colors.red.shade100,
                                      child: Icon(
                                        isIn
                                            ? Icons.arrow_downward
                                            : Icons.arrow_upward,
                                        color: isIn ? Colors.green : Colors.red,
                                      ),
                                    ),
                                    title: Text(
                                      "${item?.itemName ?? "Barang Tidak Dikenal"} - ${isIn ? "Masuk" : "Keluar"}",
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    subtitle: Text(
                                      "Tanggal: $txDate\nJumlah: ${Formatters.formatNumber(tx.quantity)}\nCatatan: ${tx.notes ?? "Tidak ada"}",
                                    ),
                                    isThreeLine: true,
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          isIn
                                              ? "+${Formatters.formatNumber(tx.quantity)}"
                                              : "-${Formatters.formatNumber(tx.quantity)}",
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16,
                                            color: isIn
                                                ? Colors.green
                                                : Colors.red,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        IconButton(
                                          icon: const Icon(
                                            Icons.delete,
                                            size: 20,
                                          ),
                                          color: Colors.red,
                                          onPressed: () =>
                                              _deleteOnlineTransaction(tx),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            )
                          : ListView.builder(
                              itemCount: _transactions.length,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                              itemBuilder: (context, index) {
                                final tx = _transactions[index];
                                final item = _getItemById(tx.inventoryId);
                                final isIn = tx.transactionType == "IN";
                                return Card(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  child: ListTile(
                                    leading: CircleAvatar(
                                      backgroundColor: isIn
                                          ? Colors.green.shade100
                                          : Colors.red.shade100,
                                      child: Icon(
                                        isIn
                                            ? Icons.arrow_downward
                                            : Icons.arrow_upward,
                                        color: isIn ? Colors.green : Colors.red,
                                      ),
                                    ),
                                    title: Text(
                                      "${item?.itemName ?? "Barang Tidak Dikenal"} - ${isIn ? "Masuk" : "Keluar"}",
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    subtitle: Text(
                                      "Tanggal: ${tx.transactionDate}\nJumlah: ${Formatters.formatNumber(tx.quantity)}\nCatatan: ${tx.notes ?? "Tidak ada"}",
                                    ),
                                    isThreeLine: true,
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          isIn
                                              ? "+${Formatters.formatNumber(tx.quantity)}"
                                              : "-${Formatters.formatNumber(tx.quantity)}",
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16,
                                            color: isIn
                                                ? Colors.green
                                                : Colors.red,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        IconButton(
                                          icon: const Icon(
                                            Icons.delete,
                                            size: 20,
                                          ),
                                          color: Colors.red,
                                          onPressed: () =>
                                              _deleteTransaction(tx),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 16.0),
              decoration: BoxDecoration(
                color: Theme.of(context).scaffoldBackgroundColor,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 8,
                    offset: const Offset(0, -2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _showStockDialog("IN"),
                      icon: const Icon(Icons.add_box),
                      label: const Text("Stok Masuk"),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _showStockDialog("OUT"),
                      icon: const Icon(Icons.remove_circle),
                      label: const Text("Stok Keluar"),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
