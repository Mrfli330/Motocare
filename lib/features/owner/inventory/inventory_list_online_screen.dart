import "package:flutter/material.dart";
import "package:motocare/data/models/user_model.dart";
import "package:motocare/data/models/inventory_model.dart";
import "package:motocare/data/repositories/supabase_inventory_repository.dart";
import "package:motocare/features/workshops/workshop_map_service.dart";
import "package:motocare/services/mode_service.dart";
import "package:motocare/services/supabase_service.dart";
import "package:motocare/utils/formatters.dart";
import "package:motocare/features/owner/inventory/add_edit_inventory_online_screen.dart";

class InventoryListOnlineScreen extends StatefulWidget {
  final UserModel owner;
  final SupabaseInventoryRepository? repository;
  final String? workshopId;
  const InventoryListOnlineScreen({
    super.key,
    required this.owner,
    this.repository,
    this.workshopId,
  });

  @override
  State<InventoryListOnlineScreen> createState() =>
      _InventoryListOnlineScreenState();
}

class _InventoryListOnlineScreenState
    extends State<InventoryListOnlineScreen> {
  late final SupabaseInventoryRepository _repo;
  List<InventoryModel> _items = [];
  bool _isLoading = true;
  String? _error;
  String? _workshopId;

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? SupabaseInventoryRepository();
    _resolveWorkshop();
  }

  Future<void> _resolveWorkshop() async {
    if (widget.workshopId != null) {
      if (!mounted) return;
      setState(() {
        _workshopId = widget.workshopId;
        _isLoading = false;
      });
      await _loadItems();
      return;
    }
    try {
      // Coba pulihkan session online yang masih valid sebelum bertanya ke
      // ModeService — Supabase Auth menyimpan session di SecureStorage, dan
      // ModeService hanya menyimpan id untuk quick lookup.
      if (!_repo.isOnline) {
        if (!mounted) return;
        setState(() {
          _error = 'Supabase belum terkonfigurasi. '
              'Login Supabase untuk mengelola inventaris online.';
          _isLoading = false;
        });
        return;
      }

      var ownerId = await ModeService.instance.getOnlineUserId();

      // Bila id tidak ada di SharedPreferences, coba refresh session Supabase.
      if (ownerId == null) {
        try {
          final sb = SupabaseService.instance;
          if (sb != null) {
            final auth = sb.client.auth;
            var authUser = auth.currentUser;
            if (authUser == null) {
              try {
                await auth.refreshSession();
              } catch (_) {
                // Tidak ada session tersimpan; biarkan null.
              }
              authUser = auth.currentUser;
            }
            if (authUser != null) {
              ownerId = authUser.id;
              List<String> resolvedRoles = List<String>.from(widget.owner.roles);
              try {
                final profile = await sb.client
                    .from('profiles')
                    .select('roles')
                    .eq('id', authUser.id)
                    .maybeSingle();
                final rawRoles = profile?['roles'] as String?;
                if (rawRoles != null && rawRoles.trim().isNotEmpty) {
                  resolvedRoles = rawRoles
                      .split(',')
                      .map((e) => e.trim())
                      .where((e) => e.isNotEmpty)
                      .toList();
                }
              } catch (_) {
                // Fallback ke roles milik widget.owner bila profil belum terbaca.
              }
              await ModeService.instance.saveOnlineSession(
                userId: authUser.id,
                email: authUser.email ?? '',
                roles: resolvedRoles,
              );
            }
          }
        } catch (_) {
          // Refresh gagal: tetap lanjut dengan ownerId null.
        }
      }

      if (!mounted) return;
      if (ownerId == null) {
        setState(() {
          _error = 'Belum ada session online. '
              'Login Supabase untuk mengelola inventaris online.';
          _isLoading = false;
        });
        return;
      }
      final ws = await WorkshopMapService(null).getOwnWorkshop(ownerId);
      if (!mounted) return;
      if (ws == null) {
        setState(() {
          _error = 'Belum ada bengkel online. '
              'Buat profil bengkel terlebih dahulu.';
          _isLoading = false;
        });
        return;
      }
      setState(() {
        _workshopId = ws.id;
        _isLoading = false;
      });
      await _loadItems();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Gagal memuat workshop: $e';
        _isLoading = false;
      });
    }
  }

  Future<void> _loadItems() async {
    if (_workshopId == null) return;
    if (!_repo.isOnline) {
      if (!mounted) return;
      setState(() {
        _error = 'Supabase belum terkonfigurasi (offline).';
        _isLoading = false;
      });
      return;
    }
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final items = await _repo.listForWorkshop(_workshopId!);
      if (!mounted) return;
      setState(() {
        _items = items;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Gagal memuat inventaris: $e';
        _isLoading = false;
      });
    }
  }

  Future<void> _showArchiveConfirm(InventoryModel item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Arsipkan Barang'),
        content: Text(
          'Arsipkan "${item.itemName}"? Barang tidak akan muncul di daftar inventaris aktif.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Arsipkan'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _repo.archive(item.id, item.workshopId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Barang berhasil diarsipkan.')),
      );
      await _loadItems();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengarsipkan: $e')),
      );
    }
  }

  Future<void> _showDeleteConfirm(InventoryModel item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Barang'),
        content: Text(
          'Hapus permanen "${item.itemName}"? Tindakan ini tidak dapat dibatalkan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _repo.delete(item.id, item.workshopId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Barang berhasil dihapus.')),
      );
      await _loadItems();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menghapus: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manajemen Inventaris')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _buildErrorState(_error!)
              : _items.isEmpty
                  ? _buildEmptyState()
                  : RefreshIndicator(
                      onRefresh: _loadItems,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _items.length,
                        itemBuilder: (context, index) =>
                            _buildItemCard(_items[index]),
                      ),
                    ),
      floatingActionButton: _workshopId == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () async {
                final saved = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => AddEditInventoryOnlineScreen(
                      owner: widget.owner,
                      workshopId: _workshopId!,
                      repository: _repo,
                    ),
                  ),
                );
                if (saved == true && mounted) {
                  await _loadItems();
                }
              },
              backgroundColor: const Color(0xFFF97316),
              icon: const Icon(Icons.add, color: Colors.white),
              label: const Text(
                'Tambah Barang',
                style: TextStyle(color: Colors.white),
              ),
            ),
    );
  }

  Widget _buildErrorState(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.red),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () {
                setState(() {
                  _isLoading = true;
                  _error = null;
                });
                _resolveWorkshop();
              },
              icon: const Icon(Icons.refresh),
              label: const Text('Coba Lagi'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return RefreshIndicator(
      onRefresh: _loadItems,
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: const [
          SizedBox(height: 120),
          Icon(Icons.inventory_2_outlined, size: 64, color: Colors.grey),
          SizedBox(height: 16),
          Text(
            'Belum ada barang inventaris online.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16),
          ),
          SizedBox(height: 8),
          Text(
            'Tambahkan barang pertama melalui tombol Tambah Barang.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _buildItemCard(InventoryModel item) {
    final isLow = item.isLowStock;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: isLow
            ? const BorderSide(color: Colors.redAccent, width: 2)
            : BorderSide.none,
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor:
              isLow ? Colors.red.shade100 : Colors.blue.shade100,
          child: Icon(
            Icons.inventory_2,
            color: isLow ? Colors.red : Colors.blue,
          ),
        ),
        title: Text(
          item.itemName,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          'Kode: ${item.itemCode ?? "-"}\n'
          'Kategori: ${item.category}\n'
          'Stok: ${Formatters.formatNumber(item.stock)} (Min: ${Formatters.formatNumber(item.minimumStock)})'
          '${isLow ? " — Stok Menipis" : ""}\n'
          'Harga Jual: ${Formatters.formatCurrency(item.sellingPrice)}',
        ),
        isThreeLine: true,
        trailing: PopupMenuButton<String>(
          onSelected: (value) {
            if (value == 'edit') {
              Navigator.push<bool>(
                context,
                MaterialPageRoute(
                  builder: (_) => AddEditInventoryOnlineScreen(
                    owner: widget.owner,
                    workshopId: item.workshopId,
                    repository: _repo,
                    existing: item,
                  ),
                ),
              ).then((saved) {
                if (saved == true && mounted) _loadItems();
              });
            } else if (value == 'archive') {
              _showArchiveConfirm(item);
            } else if (value == 'delete') {
              _showDeleteConfirm(item);
            }
          },
          itemBuilder: (context) => const [
            PopupMenuItem(value: 'edit', child: Text('Edit Barang')),
            PopupMenuItem(value: 'archive', child: Text('Arsipkan Barang')),
            PopupMenuItem(value: 'delete', child: Text('Hapus Barang')),
          ],
        ),
      ),
    );
  }
}
