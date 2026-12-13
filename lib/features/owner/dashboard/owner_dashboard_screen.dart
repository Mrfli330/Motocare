
import "package:flutter/material.dart";
import "package:motocare/data/models/user_model.dart";
import "package:motocare/data/models/inventory_item_model.dart";
import "package:motocare/data/repositories/inventory_repository.dart";
import "package:motocare/data/repositories/service_request_repository.dart";
import "package:motocare/data/models/service_request_model.dart";
import "package:motocare/features/owner/dashboard/workshop_reports_screen.dart";
import "package:motocare/services/mode_dialog.dart";
import "package:motocare/features/auth/screens/profile_screen.dart";
import "package:motocare/features/settings/backup_restore_screen.dart";
import "package:motocare/data/models/stock_transaction_model.dart";
import "package:motocare/features/workshops/workshop_form_screen.dart";
import "package:motocare/features/workshops/workshop_map_service.dart";
import "package:motocare/services/mode_service.dart";
import "package:motocare/services/supabase_service.dart";
import "package:motocare/utils/formatters.dart";
import "package:motocare/features/owner/inventory/inventory_list_online_screen.dart";
import "package:motocare/features/owner/transactions/stock_transactions_screen.dart";
import "package:motocare/features/chat/chat_screen.dart";
import "package:motocare/data/models/conversation_model.dart";
import "package:motocare/data/repositories/conversation_repository.dart";

class OwnerDashboardScreen extends StatefulWidget {
  final UserModel owner;

  const OwnerDashboardScreen({
    super.key,
    required this.owner,
  });

  @override
  State<OwnerDashboardScreen> createState() =>
      _OwnerDashboardScreenState();
}

class _OwnerDashboardScreenState extends State<OwnerDashboardScreen> {
  final InventoryRepository _inventoryRepo = InventoryRepository();

  final ServiceRequestRepository _serviceRequestRepo =
      ServiceRequestRepository();

  bool _isDialogOpen = false;

  List<InventoryItem> _items = [];
  List<StockTransaction> _transactions = [];

  bool _isLoading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      final items = await _inventoryRepo.getAll(widget.owner.id!);

      final transactions = await _inventoryRepo.getTransactions(
        widget.owner.id!,
      );

      setState(() {
        _items = items;
        _transactions = transactions;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
        _loadError = 'Gagal memuat dashboard: $e';
      });

      debugPrint(
        '[MotoCare] OwnerDashboard _loadData EXCEPTION: $e',
      );
    }
  }

  /// Dipicu ikon Logout di AppBar: dialog konfirmasi khusus logout.
  /// Batal = tetap di dashboard; Logout = clearSession + ke LoginScreen.
  void _logout() async {
    if (_isDialogOpen) return;

    _isDialogOpen = true;

    final confirmed = await ModeDialog.showLogoutConfirm(
      context,
      ModeDialog.ownerMode,
    );

    if (!mounted) return;

    _isDialogOpen = false;

    if (confirmed) {
      await ModeDialog.performLogout(context);
    }
  }

  /// Dipicu tombol Back Android / swipe back pada dashboard utama:
  /// pilihan pindah mode / keluar aplikasi (tanpa hapus sesi) / batal.
  void _onBackPressed() async {
    if (_isDialogOpen) return;

    _isDialogOpen = true;

    final result = await ModeDialog.showBackOptions(
      context,
      widget.owner,
      ModeDialog.ownerMode,
    );

    if (!mounted) return;

    _isDialogOpen = false;

    await ModeDialog.handleBackAction(
      context,
      result,
      widget.owner,
      currentMode: ModeDialog.ownerMode,
    );
  }

  void _openTransactions() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => StockTransactionsScreen(
          owner: widget.owner,
        ),
      ),
    ).then((_) => _loadData());
  }

  void _openReports() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => WorkshopReportsScreen(
          owner: widget.owner,
        ),
      ),
    ).then((_) => _loadData());
  }

  /// Membuka form profil bengkel milik Owner.
  /// ID pemilik selalu diambil dari sesi Supabase Auth.
  Future<void> _openWorkshopLocation() async {
    try {
      final supabase = SupabaseService.instance;

      if (supabase == null) {
        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Supabase belum terkonfigurasi. Periksa koneksi aplikasi.',
            ),
          ),
        );

        return;
      }

      final currentUser = supabase.client.auth.currentUser;

      if (currentUser == null) {
        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Sesi online tidak ditemukan. Silakan login kembali.',
            ),
          ),
        );

        return;
      }

      final ownerId = currentUser.id;

      final existing = await WorkshopMapService(null)
          .getOwnWorkshop(ownerId);

      if (!mounted) return;

      final saved = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => WorkshopFormScreen(
            existing: existing,
            ownerId: ownerId,
          ),
        ),
      );

      if (!mounted || saved != true) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profil bengkel berhasil disimpan.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Gagal membuka profil bengkel: $e',
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    int totalItems = _items.length;

    int totalStock = _items.fold(
      0,
      (sum, item) => sum + item.stock,
    );

    int lowStockCount = _items
        .where((item) => item.stock <= item.minimumStock)
        .length;

    int outOfStockCount = _items
        .where((item) => item.stock == 0)
        .length;

    int inTransactions = _transactions
        .where((tx) => tx.transactionType == "IN")
        .length;

    int outTransactions = _transactions
        .where((tx) => tx.transactionType == "OUT")
        .length;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;

        // Back Android / swipe back: dialog pilihan, BUKAN logout langsung.
        _onBackPressed();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text("Bengkel: ${widget.owner.fullName}"),
          actions: [
            IconButton(
              icon: const Icon(Icons.settings),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ProfileScreen(
                      user: widget.owner,
                    ),
                  ),
                );
              },
              tooltip: 'Pengaturan',
            ),
            IconButton(
              icon: const Icon(Icons.storage),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => BackupRestoreScreen(
                      user: widget.owner,
                    ),
                  ),
                );
              },
              tooltip: 'Cadangkan & Pulihkan Data',
            ),
            IconButton(
              icon: const Icon(Icons.logout),
              onPressed: _logout,
              tooltip: "Logout",
            ),
          ],
        ),
        body: _isLoading
            ? const Center(
                child: CircularProgressIndicator(),
              )
            : SafeArea(
                child: RefreshIndicator(
                  onRefresh: _loadData,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Homepage tagline sesuai spec (M3).
                        const Padding(
                          padding: EdgeInsets.only(bottom: 8.0),
                          child: Text(
                            'Kelola pelanggan, laporan kerusakan, jadwal servis, sparepart, dan pekerjaan bengkel melalui MotoCare.',
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.black54,
                            ),
                          ),
                        ),

                        // Overview Card
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [
                                Color(0xFF1E3A8A),
                                Color(0xFF3B82F6),
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                "Ringkasan Bengkel",
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 16),
                              LayoutBuilder(
                                builder: (context, constraints) {
                                  final itemWidth =
                                      (constraints.maxWidth - 24) / 3;

                                  return Wrap(
                                    spacing: 12,
                                    runSpacing: 16,
                                    children: [
                                      _buildSummaryItem(
                                        "Jenis Barang",
                                        Formatters.formatNumber(totalItems),
                                        Icons.inventory_2,
                                        itemWidth: itemWidth,
                                      ),
                                      _buildSummaryItem(
                                        "Total Stok",
                                        Formatters.formatNumber(totalStock),
                                        Icons.storage,
                                        itemWidth: itemWidth,
                                      ),
                                      _buildSummaryItem(
                                        "Stok Menipis",
                                        Formatters.formatNumber(lowStockCount),
                                        Icons.warning_amber,
                                        isWarning: lowStockCount > 0,
                                        itemWidth: itemWidth,
                                      ),
                                      _buildSummaryItem(
                                        "Stok Habis",
                                        Formatters.formatNumber(outOfStockCount),
                                        Icons.remove_shopping_cart,
                                        isWarning: outOfStockCount > 0,
                                        itemWidth: itemWidth,
                                      ),
                                      _buildSummaryItem(
                                        "Stok Masuk",
                                        Formatters.formatNumber(inTransactions),
                                        Icons.arrow_downward,
                                        itemWidth: itemWidth,
                                      ),
                                      _buildSummaryItem(
                                        "Stok Keluar",
                                        Formatters.formatNumber(outTransactions),
                                        Icons.arrow_upward,
                                        itemWidth: itemWidth,
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 20),

                        if (_loadError != null)
                          Card(
                            color: Colors.red.shade50,
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Text(
                                _loadError!,
                                style: TextStyle(
                                  color: Colors.red.shade900,
                                ),
                              ),
                            ),
                          ),

                        const Text(
                          "Menu Pengelolaan",
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1E3A8A),
                          ),
                        ),

                        const SizedBox(height: 8),

                        _buildMenuCard(
                          icon: Icons.inventory_2,
                          iconColor: Colors.blue,
                          title: "Manajemen Inventaris",
                          subtitle:
                              "Kelola barang, harga beli, dan stok bengkel",
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => InventoryListOnlineScreen(
                                  owner: widget.owner,
                                ),
                              ),
                            ).then((_) => _loadData());
                          },
                        ),

                        _buildMenuCard(
                          icon: Icons.swap_vert,
                          iconColor: Colors.orange,
                          title: "Transaksi Stok",
                          subtitle:
                              "Catat barang masuk dan barang keluar",
                          onTap: _openTransactions,
                        ),

                        _buildMenuCard(
                          icon: Icons.assessment,
                          iconColor: Colors.green,
                          title: "Laporan Bengkel",
                          subtitle:
                              "Lihat ringkasan dan laporan aktivitas bengkel",
                          onTap: _openReports,
                        ),

                        _buildMenuCard(
                          icon: Icons.location_on,
                          iconColor: Colors.red,
                          title: "Lokasi Bengkel",
                          subtitle:
                              "Kelola profil, alamat, dan lokasi bengkel",
                          onTap: _openWorkshopLocation,
                        ),

                        const SizedBox(height: 12),

                        _buildIncomingRequestsCard(context),

                        const SizedBox(height: 12),

                        _buildIncomingChatsCard(context),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildSummaryItem(
    String label,
    String value,
    IconData icon, {
    bool isWarning = false,
    double itemWidth = 92,
  }) {
    // Lebar tetap + Wrap: kartu tidak pernah menyempit ekstrem pada layar
    // sempit, sehingga label/angka tetap terbaca dan tidak overflow.
    return SizedBox(
      width: itemWidth,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            color: isWarning ? Colors.amberAccent : Colors.white,
            size: 22,
          ),
          const SizedBox(height: 6),
          Text(
            value,
            textAlign: TextAlign.center,
            maxLines: 1,
            style: TextStyle(
              color: isWarning ? Colors.amberAccent : Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 11,
            ),
            overflow: TextOverflow.ellipsis,
            maxLines: 2,
          ),
        ],
      ),
    );
  }

  Widget _buildMenuCard({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: iconColor.withValues(alpha: 0.12),
                child: Icon(
                  icon,
                  color: iconColor,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1E3A8A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Colors.grey,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right,
                color: Colors.grey,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Kartu "Laporan Masuk": daftar laporan kerusakan terbaru dari User
  /// yang ditujukan ke workshop milik Owner. Memakai
  /// `ServiceRequestRepository.listForWorkshop`.
  Widget _buildIncomingRequestsCard(BuildContext context) {
    return FutureBuilder<List<ServiceRequestModel>>(
      future: ModeService.instance.getOnlineUserId().then(
        (ownerId) async {
          if (ownerId == null) {
            return <ServiceRequestModel>[];
          }

          final ws = await WorkshopMapService(null)
              .getOwnWorkshop(ownerId);

          if (ws == null) {
            return <ServiceRequestModel>[];
          }

          return _serviceRequestRepo.listForWorkshop(ws.id);
        },
      ),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: CircularProgressIndicator(),
              ),
            ),
          );
        }

        if (snapshot.hasError) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Gagal memuat laporan: ${snapshot.error}',
                style: const TextStyle(
                  color: Colors.red,
                ),
              ),
            ),
          );
        }

        final requests =
            snapshot.data ?? const <ServiceRequestModel>[];

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Laporan Masuk',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1E3A8A),
                  ),
                ),
                const SizedBox(height: 8),
                if (requests.isEmpty)
                  const Text(
                    'Belum ada laporan masuk.',
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey,
                    ),
                  )
                else
                  Column(
                    children: [
                      for (final r in requests)
                        _buildRequestTile(r),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Kartu "Chat Masuk": daftar percakapan User dengan bengkel milik Owner.
  /// Membuka ChatScreen percakapan terpilih.
  Widget _buildIncomingChatsCard(BuildContext context) {
    return FutureBuilder<List<ConversationModel>>(
      future: ModeService.instance.getOnlineUserId().then(
        (ownerId) async {
          if (ownerId == null) {
            return <ConversationModel>[];
          }

          final ws = await WorkshopMapService(null)
              .getOwnWorkshop(ownerId);

          if (ws == null) {
            return <ConversationModel>[];
          }

          return ConversationRepository().listForWorkshop(ws.id);
        },
      ),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: CircularProgressIndicator(),
              ),
            ),
          );
        }

        if (snapshot.hasError) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Gagal memuat chat: ${snapshot.error}',
                style: const TextStyle(
                  color: Colors.red,
                ),
              ),
            ),
          );
        }

        final conversations =
            snapshot.data ?? const <ConversationModel>[];

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Chat Masuk',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1E3A8A),
                  ),
                ),
                const SizedBox(height: 8),
                if (conversations.isEmpty)
                  const Text(
                    'Belum ada percakapan masuk.',
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey,
                    ),
                  )
                else
                  Column(
                    children: conversations.map((c) {
                      return ListTile(
                        dense: true,
                        leading: const Icon(
                          Icons.chat_bubble_outline,
                          color: Color(0xFF1E3A8A),
                        ),
                        title: Text(
                          'Percakapan ${c.id.substring(0, 8)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        trailing: const Icon(
                          Icons.chevron_right,
                        ),
                        onTap: () async {
                          final ownerId = await ModeService.instance
                              .getOnlineUserId();

                          if (!context.mounted) return;
                          if (ownerId == null) return;

                          await Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => ChatScreen(
                                conversationId: c.id,
                                currentUserId: ownerId,
                                title: 'Chat User',
                              ),
                            ),
                          );
                        },
                      );
                    }).toList(),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildRequestTile(ServiceRequestModel req) {
    final status = req.status;

    final color = switch (status) {
      'submitted' => Colors.orange,
      'in_progress' => Colors.blue,
      'completed' => Colors.green,
      _ => Colors.grey,
    };

    return ListTile(
      dense: true,
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.15),
        child: Text(
          status.length > 2
              ? status.toUpperCase().substring(0, 3)
              : status.toUpperCase(),
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      title: Text(
        req.title,
        style: const TextStyle(
          fontWeight: FontWeight.bold,
        ),
      ),
      subtitle: Text(
        '(${req.requestNumber})\n${req.description}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 12,
        ),
      ),
      trailing: Chip(
        label: Text(
          status,
          style: const TextStyle(fontSize: 11),
        ),
        backgroundColor: color.withValues(alpha: 0.15),
        labelStyle: TextStyle(
          fontSize: 11,
          color: color,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
