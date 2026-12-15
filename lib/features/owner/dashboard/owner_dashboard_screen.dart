
import "package:flutter/material.dart";
import "package:motocare/data/models/booking_model.dart";
import "package:motocare/data/models/user_model.dart";
import "package:motocare/data/models/inventory_item_model.dart";
import "package:motocare/data/repositories/booking_repository.dart";
import "package:motocare/data/repositories/inventory_repository.dart";
import "package:motocare/data/repositories/service_request_repository.dart";
import "package:motocare/data/models/service_request_model.dart";
import "package:motocare/features/owner/booking/booking_list_owner_screen.dart";
import "package:motocare/features/owner/dashboard/workshop_reports_screen.dart";
import "package:motocare/features/owner/owner_inventory_adapter.dart";
import "package:motocare/services/mode_dialog.dart";
import "package:motocare/features/auth/screens/profile_screen.dart";
import "package:motocare/features/settings/backup_restore_screen.dart";
import "package:motocare/data/models/stock_transaction_model.dart";
import "package:motocare/data/models/workshop_model.dart";
import "package:motocare/features/owner/workshops/owner_workshop_list_screen.dart";
import "package:motocare/features/workshops/workshop_form_screen.dart";
import "package:motocare/features/workshops/workshop_map_service.dart";
import "package:motocare/services/damage_report_storage_service.dart";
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
  final BookingRepository _bookingRepo = BookingRepository();

  bool _isDialogOpen = false;

  List<InventoryItem> _items = [];
  List<StockTransaction> _transactions = [];
  int _activeBookingsCount = 0;
  int _pendingBookingsCount = 0;

  late Future<List<ServiceRequestModel>> _incomingRequestsFuture;
  late Future<List<ConversationModel>> _incomingChatsFuture;
  late Future<List<WorkshopModel>> _ownWorkshopsFuture;

  bool _isLoading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _refreshOnlineCards();
    _loadData();
  }

  void _refreshOnlineCards() {
    _ownWorkshopsFuture = _fetchOwnWorkshops();
    _incomingRequestsFuture = _fetchIncomingRequests();
    _incomingChatsFuture = _fetchIncomingChats();
  }

  Future<List<WorkshopModel>> _fetchOwnWorkshops() async {
    final ownerId = await OwnerInventoryAdapter.resolveOnlineOwnerId();
    if (ownerId == null) return <WorkshopModel>[];
    return WorkshopMapService(null).getOwnWorkshops(ownerId, onlyActive: false);
  }

  Future<List<ServiceRequestModel>> _fetchIncomingRequests() async {
    final ownerId = await OwnerInventoryAdapter.resolveOnlineOwnerId();
    if (ownerId == null) return <ServiceRequestModel>[];
    final workshops =
        await WorkshopMapService(null).getOwnWorkshops(ownerId, onlyActive: false);
    if (workshops.isEmpty) return <ServiceRequestModel>[];
    return _serviceRequestRepo
        .listForWorkshops(workshops.map((w) => w.id).toList());
  }

  Future<List<ConversationModel>> _fetchIncomingChats() async {
    final ownerId = await OwnerInventoryAdapter.resolveOnlineOwnerId();
    if (ownerId == null) return <ConversationModel>[];
    final workshops =
        await WorkshopMapService(null).getOwnWorkshops(ownerId, onlyActive: false);
    if (workshops.isEmpty) return <ConversationModel>[];
    return ConversationRepository()
        .listForWorkshops(workshops.map((w) => w.id).toList());
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
      _refreshOnlineCards();
    });

    try {
      final onlineBundle = await OwnerInventoryAdapter.loadOnlineBundle(
        fallbackOwnerId: widget.owner.id ?? 0,
      );
      if (onlineBundle != null) {
        int activeBookings = 0;
        int pendingBookings = 0;
        try {
          final ownWorkshops = await WorkshopMapService(null).getOwnWorkshops(
            onlineBundle.ownerAuthId,
            onlyActive: false,
          );
          final workshopIds = ownWorkshops.isNotEmpty
              ? ownWorkshops.map((w) => w.id).toList()
              : <String>[onlineBundle.workshopId];
          final bookings = await _bookingRepo.listForWorkshops(workshopIds);
          activeBookings = bookings.where((b) => b.status.isActive).length;
          pendingBookings =
              bookings.where((b) => b.status == BookingStatus.pending).length;
        } catch (_) {
          // Abaikan jika booking belum termuat.
        }
        if (!mounted) return;
        setState(() {
          _items = onlineBundle.mappedItems;
          _transactions = onlineBundle.mappedTransactions;
          _activeBookingsCount = activeBookings;
          _pendingBookingsCount = pendingBookings;
          _isLoading = false;
        });
        return;
      }

      final ownerId = widget.owner.id;
      if (ownerId == null) {
        if (!mounted) return;
        setState(() {
          _items = [];
          _transactions = [];
          _activeBookingsCount = 0;
          _pendingBookingsCount = 0;
          _isLoading = false;
        });
        return;
      }

      final items = await _inventoryRepo.getAll(ownerId);
      final transactions = await _inventoryRepo.getTransactions(ownerId);

      if (!mounted) return;
      setState(() {
        _items = items;
        _transactions = transactions;
        _activeBookingsCount = 0;
        _pendingBookingsCount = 0;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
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

  Future<void> _openBookings() async {
    final ownerId = await OwnerInventoryAdapter.resolveOnlineOwnerId();
    if (!mounted) return;
    if (ownerId == null || ownerId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Login online untuk melihat booking masuk.'),
        ),
      );
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BookingListOwnerScreen(ownerId: ownerId),
      ),
    );
    if (mounted) _loadData();
  }

  Future<String?> _resolveAuthenticatedOwnerId() async {
    final supabase = SupabaseService.instance;
    if (supabase == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Supabase belum terkonfigurasi. Periksa koneksi aplikasi.',
            ),
          ),
        );
      }
      return null;
    }
    final currentUser = supabase.client.auth.currentUser;
    if (currentUser == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Sesi online tidak ditemukan. Silakan login kembali.',
            ),
          ),
        );
      }
      return null;
    }
    return currentUser.id;
  }

  /// Membuka daftar dan pengelolaan seluruh lokasi bengkel milik Owner.
  Future<void> _openWorkshopLocation() async {
    try {
      final ownerId = await _resolveAuthenticatedOwnerId();
      if (!mounted || ownerId == null) return;

      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => OwnerWorkshopListScreen(ownerId: ownerId),
        ),
      );

      if (mounted) _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal membuka lokasi bengkel: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  /// Membuka form untuk menambahkan lokasi bengkel baru milik Owner.
  Future<void> _openAddWorkshop() async {
    try {
      final ownerId = await _resolveAuthenticatedOwnerId();
      if (!mounted || ownerId == null) return;

      final saved = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => WorkshopFormScreen(
            existing: null,
            ownerId: ownerId,
          ),
        ),
      );

      if (!mounted || saved != true) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Lokasi bengkel baru berhasil ditambahkan.'),
        ),
      );
      _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menambah lokasi bengkel: $e'),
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
                                      _buildSummaryItem(
                                        "Booking Baru",
                                        Formatters.formatNumber(
                                          _pendingBookingsCount,
                                        ),
                                        Icons.event_note,
                                        isWarning: _pendingBookingsCount > 0,
                                        itemWidth: itemWidth,
                                      ),
                                      _buildSummaryItem(
                                        "Booking Aktif",
                                        Formatters.formatNumber(
                                          _activeBookingsCount,
                                        ),
                                        Icons.build_circle_outlined,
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
                          icon: Icons.event_available,
                          iconColor: Colors.indigo,
                          title: "Manajemen Booking",
                          subtitle:
                              "Terima, tolak, reschedule, dan perbarui status servis",
                          onTap: _openBookings,
                        ),

                        _buildMenuCard(
                          icon: Icons.location_on,
                          iconColor: Colors.red,
                          title: "Lokasi Bengkel",
                          subtitle:
                              "Kelola semua cabang & lokasi bengkel Anda",
                          onTap: _openWorkshopLocation,
                        ),

                        _buildMenuCard(
                          icon: Icons.add_location_alt,
                          iconColor: Colors.deepOrange,
                          title: "Tambah Lokasi Bengkel",
                          subtitle:
                              "Daftarkan lokasi bengkel baru agar tampil di peta User",
                          onTap: _openAddWorkshop,
                        ),

                        const SizedBox(height: 12),

                        _buildOwnWorkshopsCard(context),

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

  /// Kartu "Lokasi Bengkel Saya": menampilkan seluruh lokasi/cabang bengkel
  /// yang dimiliki Owner dengan akses cepat tambah cabang atau edit.
  Widget _buildOwnWorkshopsCard(BuildContext context) {
    return FutureBuilder<List<WorkshopModel>>(
      future: _ownWorkshopsFuture,
      builder: (context, snapshot) {
        final workshops = snapshot.data ?? const <WorkshopModel>[];
        if (snapshot.connectionState == ConnectionState.waiting ||
            workshops.isEmpty) {
          return const SizedBox.shrink();
        }
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Lokasi Bengkel Saya (${workshops.length})',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1E3A8A),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _openAddWorkshop,
                      icon: const Icon(Icons.add_location_alt, size: 18),
                      label: const Text('Tambah'),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                ...workshops.map(
                  (ws) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      Icons.store,
                      color: ws.isActive ? const Color(0xFF1E3A8A) : Colors.grey,
                    ),
                    title: Text(
                      ws.name,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      ws.address,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _openWorkshopLocation,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Kartu "Laporan Masuk": daftar laporan kerusakan terbaru dari User
  /// yang ditujukan ke workshop milik Owner. Memakai
  /// `ServiceRequestRepository.listForWorkshops`.
  Widget _buildIncomingRequestsCard(BuildContext context) {
    return FutureBuilder<List<ServiceRequestModel>>(
      future: _incomingRequestsFuture,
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
      future: _incomingChatsFuture,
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

        final allConversations =
            snapshot.data ?? const <ConversationModel>[];
        final activeOwnerId = SupabaseService
                .instance?.client.auth.currentUser?.id;
        final conversations = activeOwnerId != null
            ? allConversations
                .where((c) => c.userId != activeOwnerId)
                .toList()
            : allConversations;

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
                      final shortId =
                          c.id.length >= 8 ? c.id.substring(0, 8) : c.id;
                      final displayTitle = c.userName != null &&
                              c.userName!.trim().isNotEmpty
                          ? c.userName!.trim()
                          : 'Pelanggan ($shortId)';
                      final avatarLetter =
                          displayTitle.substring(0, 1).toUpperCase();
                      final previewOwnerId = activeOwnerId;
                      final lastMsg = c.lastMessage?.trim();
                      final previewText = (lastMsg != null && lastMsg.isNotEmpty)
                          ? (previewOwnerId != null &&
                                  c.lastMessageSenderId == previewOwnerId
                              ? 'Anda: $lastMsg'
                              : 'Pelanggan: $lastMsg')
                          : 'Belum ada pesan';
                      final timeDt = c.lastMessageAt ?? c.updatedAt;
                      final timeText = Formatters.formatTime(timeDt);

                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: const Color(0xFF1E3A8A)
                              .withValues(alpha: 0.12),
                          child: Text(
                            avatarLetter,
                            style: const TextStyle(
                              color: Color(0xFF1E3A8A),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        title: Text(
                          displayTitle,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if ((c.userEmail != null &&
                                    c.userEmail!.trim().isNotEmpty) ||
                                (c.workshopName != null &&
                                    c.workshopName!.trim().isNotEmpty))
                              Text(
                                [
                                  if (c.userEmail != null &&
                                      c.userEmail!.trim().isNotEmpty)
                                    c.userEmail!.trim(),
                                  if (c.workshopName != null &&
                                      c.workshopName!.trim().isNotEmpty)
                                    c.workshopName!.trim(),
                                ].join(' • '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.black54,
                                ),
                              ),
                            Text(
                              previewText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (timeText.isNotEmpty)
                              Text(
                                timeText,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey,
                                ),
                              ),
                            const SizedBox(width: 4),
                            const Icon(Icons.chevron_right),
                          ],
                        ),
                        onTap: () async {
                          final ownerId = SupabaseService
                                  .instance?.client.auth.currentUser?.id ??
                              await OwnerInventoryAdapter.resolveOnlineOwnerId();

                          if (!context.mounted) return;
                          if (ownerId == null || ownerId.isEmpty) return;

                          await Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => ChatScreen(
                                conversationId: c.id,
                                currentUserId: ownerId,
                                title: displayTitle,
                                peerName: displayTitle,
                                peerSubtitle: [
                                  c.userEmail ?? 'Pelanggan',
                                  if (c.workshopName != null &&
                                      c.workshopName!.trim().isNotEmpty)
                                    c.workshopName!.trim(),
                                ].join(' • '),
                                isOwnerView: true,
                              ),
                            ),
                          );
                          if (mounted) {
                            setState(() {
                              _incomingChatsFuture = _fetchIncomingChats();
                            });
                          }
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

  void _openFullScreenPhoto(String imageUrl) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          children: [
            InteractiveViewer(
              child: Center(
                child: Image.network(
                  imageUrl,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Gagal memuat gambar',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<List<String>> _loadRequestAttachmentUrls(
    String serviceRequestId,
  ) async {
    final paths = await _serviceRequestRepo.listAttachments(serviceRequestId);
    if (paths.isEmpty) return const <String>[];
    final requesterId = SupabaseService.instance?.client.auth.currentUser?.id ??
        await OwnerInventoryAdapter.resolveOnlineOwnerId() ??
        '';
    if (requesterId.isEmpty) return const <String>[];

    final storage = DamageReportStorageService();
    final urls = <String>[];
    for (final p in paths) {
      if (p.startsWith('http://') || p.startsWith('https://')) {
        urls.add(p);
        continue;
      }
      try {
        final signed = await storage.signedUrl(
          path: p,
          requesterId: requesterId,
          relationVerified: true,
        );
        urls.add(signed);
      } catch (e) {
        debugPrint('[MotoCare] Damage attachment signedUrl failed: $e');
      }
    }
    return urls;
  }

  Future<void> _openRequestDetail(ServiceRequestModel req) async {
    final attachmentUrlsFuture = _loadRequestAttachmentUrls(req.id);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetCtx) {
        String currentStatus = req.status;
        bool updating = false;
        return StatefulBuilder(
          builder: (sheetCtx, setSheetState) {
            Future<void> changeStatus(String nextStatus) async {
              setSheetState(() => updating = true);
              try {
                await _serviceRequestRepo.updateStatus(req.id, nextStatus);
                if (!sheetCtx.mounted) return;
                setSheetState(() {
                  currentStatus = nextStatus;
                  updating = false;
                });
                if (mounted) {
                  setState(() {
                    _incomingRequestsFuture = _fetchIncomingRequests();
                  });
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Status laporan diubah: $nextStatus')),
                  );
                }
              } catch (e) {
                if (sheetCtx.mounted) {
                  setSheetState(() => updating = false);
                }
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Gagal mengubah status: $e')),
                  );
                }
              }
            }

            return SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            req.title,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1E3A8A),
                            ),
                          ),
                        ),
                        Chip(label: Text(currentStatus)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Nomor: ${req.requestNumber}',
                      style: const TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                    if (req.createdAt != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Dibuat: ${Formatters.formatDateTime(req.createdAt)}',
                        style: const TextStyle(color: Colors.grey, fontSize: 12),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Text(req.description),
                    const SizedBox(height: 16),
                    const Text(
                      'Foto Lampiran Kerusakan:',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    FutureBuilder<List<String>>(
                      future: attachmentUrlsFuture,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Center(
                              child: SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                            ),
                          );
                        }
                        final urls = snapshot.data ?? const <String>[];
                        if (urls.isEmpty) {
                          return const Text(
                            'Tidak ada foto lampiran.',
                            style: TextStyle(fontSize: 12, color: Colors.grey),
                          );
                        }
                        return Column(
                          children: urls
                              .map(
                                (url) => Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: GestureDetector(
                                    onTap: () => _openFullScreenPhoto(url),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(10),
                                      child: Image.network(
                                        url,
                                        height: 160,
                                        width: double.infinity,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, _, _) => Container(
                                          height: 80,
                                          alignment: Alignment.center,
                                          color: Colors.grey.shade200,
                                          child: const Text(
                                            'Gagal memuat foto lampiran',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.grey,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Perbarui Status Penanganan:',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (currentStatus == 'submitted')
                          FilledButton(
                            onPressed: updating
                                ? null
                                : () => changeStatus('in_progress'),
                            child: const Text('Proses (In Progress)'),
                          ),
                        if (currentStatus != 'completed')
                          FilledButton.tonal(
                            onPressed: updating
                                ? null
                                : () => changeStatus('completed'),
                            child: const Text('Tandai Selesai'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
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
      onTap: () => _openRequestDetail(req),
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
