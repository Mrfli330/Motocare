import "package:flutter/material.dart";
import "package:motocare/data/models/user_model.dart";
import "package:motocare/data/models/maintenance_record_model.dart";
import "package:motocare/data/models/reminder_model.dart";
import "package:motocare/data/repositories/maintenance_repository.dart";
import "package:motocare/data/repositories/reminder_repository.dart";
import "package:motocare/features/user/booking/booking_list_user_screen.dart";
import "package:motocare/services/mode_dialog.dart";
import "package:motocare/services/supabase_service.dart";
import "package:motocare/features/user/motorcycle/motorcycle_form_screen.dart";
import "package:motocare/data/repositories/motorcycle_repository.dart";
import "package:motocare/data/models/motorcycle_model.dart";
import "package:motocare/services/mode_service.dart";
import "package:motocare/data/models/workshop_model.dart";
import "package:motocare/features/workshops/workshop_map_service.dart";
import "package:motocare/features/user/service_request/service_request_form_screen.dart";
import "package:motocare/features/chat/chat_screen.dart";
import "package:motocare/data/repositories/conversation_repository.dart";
import "package:motocare/utils/formatters.dart";
import "package:motocare/features/user/maintenance/add_edit_service_screen.dart";
import "package:motocare/features/user/maintenance/service_detail_screen.dart";
import "package:motocare/features/user/maintenance/service_history_screen.dart";
import "package:motocare/features/user/maintenance/cost_summary_screen.dart";
import "package:motocare/core/constants/service_types.dart";
import "package:motocare/features/user/reminder/reminder_list_screen.dart";
import "package:motocare/features/user/reminder/add_edit_reminder_screen.dart";
import "package:motocare/features/user/reminder/reminder_detail_screen.dart";
import "package:motocare/features/reports/reports_screen.dart";
import "package:motocare/logic/reminder_calculator.dart";
import "package:motocare/features/auth/screens/profile_screen.dart";
import "package:motocare/features/settings/backup_restore_screen.dart";
import "package:motocare/features/workshops/workshop_map_screen.dart";

class ReminderIndicatorInfo {
  final Color color;
  final String colorName;
  final String badgeText;
  final String titleText;
  final String subtitleText;
  final String descriptionText;
  final IconData icon;
  final ReminderModel? reminder;

  ReminderIndicatorInfo({
    required this.color,
    required this.colorName,
    required this.badgeText,
    required this.titleText,
    required this.subtitleText,
    required this.descriptionText,
    required this.icon,
    this.reminder,
  });
}

class UserDashboardScreen extends StatefulWidget {
  final UserModel user;
  final MaintenanceRepository? maintenanceRepository;
  final ReminderRepository? reminderRepository;

  const UserDashboardScreen({
    super.key,
    required this.user,
    this.maintenanceRepository,
    this.reminderRepository,
  });

  @override
  State<UserDashboardScreen> createState() => _UserDashboardScreenState();
}

class _UserDashboardScreenState extends State<UserDashboardScreen>
    with WidgetsBindingObserver {
  late final MaintenanceRepository _maintenanceRepo;
  late final ReminderRepository _reminderRepo;

  List<MaintenanceRecord> _records = [];
  List<ReminderModel> _reminders = [];
  bool _isLoading = true;
  bool _hasDataErrors = false;
  String _lastOdometer = "Belum ada";
  int? _currentOdometerValue;
  bool _isDialogOpen = false;

  Future<WorkshopPage>? _workshopsFuture;
  Future<String?>? _onlineUserIdFuture;
  Future<List<MotorcycleModel>>? _motorcyclesFuture;

  String? _loadError;

  @override
  void initState() {
    super.initState();
    _maintenanceRepo = widget.maintenanceRepository ?? MaintenanceRepository();
    _reminderRepo = widget.reminderRepository ?? ReminderRepository.instance;
    WidgetsBinding.instance.addObserver(this);
    _initOnlineFutures();
    _loadData();
  }

  Future<String?> _resolveOnlineUserId() async {
    final live = SupabaseService.instance?.client.auth.currentUser?.id;
    if (live != null && live.isNotEmpty) return live;
    return ModeService.instance.getOnlineUserId();
  }

  void _initOnlineFutures() {
    _workshopsFuture = WorkshopMapService(null)
        .searchWorkshops(const WorkshopSearchFilter());
    _onlineUserIdFuture = _resolveOnlineUserId();
    final motoRepo = MotorcycleRepository();
    _motorcyclesFuture =
        motoRepo.isOnline ? motoRepo.listMine() : Future.value(<MotorcycleModel>[]);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    // Hitung ulang status pengingat saat aplikasi kembali aktif,
    // sehingga status selalu mengikuti tanggal perangkat terkini.
    if (state == AppLifecycleState.resumed) {
      _refreshReminderStatuses();
    }
  }

  /// Menghitung ulang status pengingat berdasarkan tanggal dan odometer terkini.
  Future<void> _refreshReminderStatuses() async {
    try {
      final userId = widget.user.id;
      if (userId == null) return;
      final reminders = await _reminderRepo.getAllReminders(userId);
      final updated = reminders.map((r) {
        final status = ReminderCalculator.calculateStatus(
          r,
          currentOdometer: _currentOdometerValue,
        );
        return status == r.status ? r : r.copyWith(status: status);
      }).toList();
      if (!mounted) return;
      setState(() {
        _reminders = updated.where((r) => r.status != 'Selesai').toList();
      });
    } catch (e) {
      // Abaikan error saat refresh status, data lama tetap ditampilkan.
    }
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _loadError = null;
      _hasDataErrors = false;
      _initOnlineFutures();
    });

    final userId = widget.user.id;
    // Diagnostik runtime (tanpa data sensitif): user id + status awal.
    debugPrint(
      '[MotoCare] Dashboard load start: userId=$userId, loading=$_isLoading',
    );

    // Muat setiap sumber data secara independen agar kegagalan satu sumber
    // tidak menghalangi tampilan Dashboard. Exception TIDAK disembunyikan:
    // dikumpulkan ke _loadError agar UI menampilkan pesan + tombol coba lagi.
    List<MaintenanceRecord> records = _records;
    MaintenanceRecord? lastOdometerRecord;
    List<ReminderModel> reminders = _reminders;
    final errors = <String>[];

    if (userId == null) {
      errors.add('User ID tidak valid (null).');
      debugPrint('[MotoCare] Dashboard load error: userId is null');
    } else {
      try {
        records = await _maintenanceRepo.getAll(userId);
        debugPrint(
          '[MotoCare] maintenance_records loaded: ${records.length} baris',
        );
      } catch (e, st) {
        errors.add('Gagal memuat riwayat servis: $e');
        debugPrint('[MotoCare] maintenance getAll EXCEPTION: $e\n$st');
      }

      try {
        lastOdometerRecord = await _maintenanceRepo.getLastWithOdometer(userId);
        debugPrint(
          '[MotoCare] last odometer: ${lastOdometerRecord?.odometer ?? 'null'}',
        );
      } catch (e, st) {
        errors.add('Gagal memuat odometer terakhir: $e');
        debugPrint('[MotoCare] getLastWithOdometer EXCEPTION: $e\n$st');
      }

      try {
        final rawReminders = await _reminderRepo.getAllReminders(userId);
        final odoValue = lastOdometerRecord?.odometer;
        reminders = rawReminders
            .map(
              (r) => r.copyWith(
                status: ReminderCalculator.calculateStatus(
                  r,
                  currentOdometer: odoValue,
                ),
              ),
            )
            .where((r) => r.status != 'Selesai')
            .toList();
        debugPrint('[MotoCare] reminders loaded: ${reminders.length} aktif');
      } catch (e, st) {
        errors.add('Gagal memuat pengingat: $e');
        debugPrint('[MotoCare] reminders getAll EXCEPTION: $e\n$st');
      }
    }

    if (!mounted) return;
    setState(() {
      _records = records;
      _reminders = reminders;
      _isLoading = false;
      _hasDataErrors = errors.isNotEmpty;
      _loadError = errors.isEmpty ? null : errors.join('\n');
      _currentOdometerValue = lastOdometerRecord?.odometer;
      _lastOdometer =
          (lastOdometerRecord != null && lastOdometerRecord.odometer > 0)
          ? lastOdometerRecord.odometer.toString()
          : (lastOdometerRecord == null ? "Belum ada" : _lastOdometer);
    });
    debugPrint(
      '[MotoCare] Dashboard load done: records=${_records.length}, reminders=${_reminders.length}, errors=$_hasDataErrors',
    );
  }

  ReminderIndicatorInfo _getReminderIndicatorInfo() {
    final overdueList = _reminders
        .where((r) => r.status == 'Terlewat')
        .toList();
    if (overdueList.isNotEmpty) {
      final first = overdueList.first;
      return ReminderIndicatorInfo(
        color: Colors.red,
        colorName: 'Merah',
        badgeText: '${overdueList.length} Terlewat',
        titleText: 'Servis Terlewat!',
        subtitleText: first.title,
        descriptionText: 'Segera periksa jadwal servis kamu',
        icon: Icons.notification_important,
        reminder: first,
      );
    }

    final todayList = _reminders.where((r) => r.status == 'Hari Ini').toList();
    if (todayList.isNotEmpty) {
      final first = todayList.first;
      return ReminderIndicatorInfo(
        color: Colors.orange,
        colorName: 'Oranye',
        badgeText: 'Hari Ini',
        titleText: 'Jadwal Hari Ini',
        subtitleText: first.title,
        descriptionText: 'Servis dijadwalkan hari ini',
        icon: Icons.calendar_today,
        reminder: first,
      );
    }

    final upcomingList = _reminders
        .where((r) => r.status == 'Akan Datang')
        .toList();
    if (upcomingList.isNotEmpty) {
      final sorted = upcomingList
        ..sort((a, b) {
          final da = DateTime.tryParse(a.targetDate ?? '');
          final db = DateTime.tryParse(b.targetDate ?? '');
          if (da != null && db != null) {
            return da.compareTo(db);
          }
          return 0;
        });
      final next = sorted.first;
      return ReminderIndicatorInfo(
        color: const Color(0xFF22C55E),
        colorName: 'Hijau',
        badgeText: 'Mendatang',
        titleText: 'Jadwal Berikutnya',
        subtitleText: next.title,
        descriptionText: 'Servis terjadwal mendatang',
        icon: Icons.event_available,
        reminder: next,
      );
    }

    return ReminderIndicatorInfo(
      color: Colors.grey,
      colorName: 'Abu-abu',
      badgeText: 'Kosong',
      titleText: 'Belum ada pengingat',
      subtitleText: 'Tambahkan jadwal servis motor',
      descriptionText: '',
      icon: Icons.check_circle_outline,
      reminder: null,
    );
  }

  void _navigateTo(Widget screen) {
    ScaffoldMessenger.of(context).clearSnackBars();
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  Future<void> _loadRecords() async {
    // Keep for RefreshIndicator compatibility or update it to _loadData
    await _loadData();
  }

  /// Konfirmasi & hapus satu catatan perawatan dari database.
  /// Hanya menghapus record terpilih (id + user_id), lalu reload data
  /// dashboard agar total catatan/biaya ikut ter-update.
  Widget _buildErrorCard(String message) {
    return Card(
      color: const Color(0xFFFEF2F2),
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFEF4444)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.error_outline, color: Color(0xFFB91C1C)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Gagal memuat data dashboard',
                    style: TextStyle(
                      color: Color(0xFFB91C1C),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: const TextStyle(color: Color(0xFF991B1B), fontSize: 13),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: _loadData,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Coba Lagi'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Dipicu ikon Logout di AppBar: dialog konfirmasi khusus logout.
  /// Batal = tetap di dashboard; Logout = clearSession + ke LoginScreen.
  void _logout() async {
    if (_isDialogOpen) return;
    _isDialogOpen = true;
    final confirmed = await ModeDialog.showLogoutConfirm(
      context,
      ModeDialog.userMode,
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
      widget.user,
      ModeDialog.userMode,
    );
    if (!mounted) return;
    _isDialogOpen = false;
    await ModeDialog.handleBackAction(
      context,
      result,
      widget.user,
      currentMode: ModeDialog.userMode,
    );
  }

  @override
  Widget build(BuildContext context) {
    int totalServices = _records.length;
    int totalExpenses = _records.fold(0, (sum, item) => sum + item.cost);
    final now = DateTime.now();
    final currentMonthRecords = _records.where((r) {
      final date = DateTime.tryParse(r.serviceDate) ?? now;
      return date.month == now.month && date.year == now.year;
    }).toList();
    int monthlyExpenses = currentMonthRecords.fold(
      0,
      (sum, item) => sum + item.cost,
    );
    final reminderInfo = _getReminderIndicatorInfo();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        // Back Android / swipe back: dialog pilihan, BUKAN logout langsung.
        _onBackPressed();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text("Halo, ${widget.user.fullName}"),
          actions: [
            IconButton(
              icon: const Icon(Icons.settings),
              onPressed: () {
                _navigateTo(ProfileScreen(user: widget.user));
              },
              tooltip: 'Profil & Pengaturan',
            ),
            IconButton(
              icon: const Icon(Icons.storage),
              onPressed: () {
                _navigateTo(BackupRestoreScreen(user: widget.user));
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
        body: Stack(
          children: [
            // Body utama — struktur asli yang sudah terbukti berfungsi.
            // TIDAK dibungkus Column/Expanded agar body selalu mendapat
            // tinggi & lebar penuh dari Scaffold (mencegah body putih kosong).
            _isLoading
                ? const Center(child: CircularProgressIndicator())
                : SafeArea(
                    child: RefreshIndicator(
                      onRefresh: _loadRecords,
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
                                'Temukan bengkel, konsultasikan kerusakan, dan pantau servis motor Anda dalam satu aplikasi.',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.black54,
                                ),
                              ),
                            ),
                            if (_hasDataErrors && _loadError != null)
                              _buildErrorCard(_loadError!),
                            // Summary Card
                            Container(
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFF1E3A8A),
                                    Color(0xFF3B82F6),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    "Ringkasan Perawatan",
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  LayoutBuilder(
                                    builder: (context, constraints) {
                                      final isNarrow =
                                          constraints.maxWidth < 360;
                                      final itemPadding = isNarrow ? 4.0 : 8.0;
                                      return Row(
                                        children: [
                                          Expanded(
                                            child: Padding(
                                              padding: EdgeInsets.symmetric(
                                                horizontal: itemPadding,
                                              ),
                                              child: _buildSummaryItem(
                                                "Total Catatan",
                                                "$totalServices",
                                              ),
                                            ),
                                          ),
                                          Expanded(
                                            child: Padding(
                                              padding: EdgeInsets.symmetric(
                                                horizontal: itemPadding,
                                              ),
                                              child: _buildSummaryItem(
                                                "Total Biaya",
                                                Formatters.formatCurrency(
                                                  totalExpenses,
                                                ),
                                              ),
                                            ),
                                          ),
                                          Expanded(
                                            child: Padding(
                                              padding: EdgeInsets.symmetric(
                                                horizontal: itemPadding,
                                              ),
                                              child: _buildSummaryItem(
                                                "Odometer Terakhir",
                                                _lastOdometer == "Belum ada"
                                                    ? _lastOdometer
                                                    : '${Formatters.formatNumber(int.tryParse(_lastOdometer) ?? 0)} KM',
                                              ),
                                            ),
                                          ),
                                        ],
                                      );
                                    },
                                  ),
                                  const SizedBox(height: 16),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Flexible(
                                        flex: 2,
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            const Text(
                                              "Biaya Bulan Ini",
                                              style: TextStyle(
                                                color: Colors.white70,
                                                fontSize: 14,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            InkWell(
                                              onTap: () {
                                                _navigateTo(
                                                  CostSummaryScreen(
                                                    user: widget.user,
                                                    records: _records,
                                                  ),
                                                );
                                              },
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Flexible(
                                                    child: Text(
                                                      Formatters.formatCurrency(
                                                        monthlyExpenses,
                                                      ),
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 22,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                      ),
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  const Icon(
                                                    Icons.arrow_forward_ios,
                                                    color: Colors.white,
                                                    size: 16,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Flexible(
                                        flex: 1,
                                        child: ElevatedButton.icon(
                                          onPressed: () {
                                            ScaffoldMessenger.of(context)
                                                .clearSnackBars();
                                            Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) => ReportsScreen(
                                                  user: widget.user,
                                                ),
                                              ),
                                            ).then((_) => _loadData());
                                          },
                                          icon: const Icon(
                                            Icons.description,
                                            size: 16,
                                          ),
                                          label: const Text('Laporan'),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: Colors.white,
                                            foregroundColor: const Color(
                                              0xFF1E3A8A,
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 8,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            textStyle: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 24),
                            // Reminder Card - Pengingat Servis
                            GestureDetector(
                              onTap: () async {
                                if (reminderInfo.reminder != null) {
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) =>
                                          ReminderDetailScreen(
                                            user: widget.user,
                                            reminder: reminderInfo.reminder!,
                                          ),
                                    ),
                                  );
                                } else {
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) =>
                                          ReminderListScreen(user: widget.user),
                                    ),
                                  );
                                }
                                _loadData();
                              },
                              child: _buildReminderCard(
                                reminderInfo,
                                onAddReminder: () async {
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => AddEditReminderScreen(
                                        user: widget.user,
                                      ),
                                    ),
                                  );
                                  _loadData();
                                },
                                onViewDetail: reminderInfo.reminder == null
                                    ? null
                                    : () async {
                                        await Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (context) =>
                                                ReminderDetailScreen(
                                                  user: widget.user,
                                                  reminder:
                                                      reminderInfo.reminder!,
                                                ),
                                          ),
                                        );
                                        _loadData();
                                      },
                              ),
                            ),
                            const SizedBox(height: 24),
                            // Cari Bengkel (peta OSM) — entry point fitur M4.
                            _buildFindWorkshopCard(context),
                            const SizedBox(height: 12),
                            // Booking Servis — daftar & buat booking online.
                            _buildBookingCard(context),
                            const SizedBox(height: 24),
                            // Kendaraan Saya — CRUD motor milik user (online).
                            _buildMotorcycleCard(context),
                            const SizedBox(height: 24),
                            // Lapor Kerusakan — bengkel aktif + form laporan.
                            _buildDamageReportCard(context),
                            const SizedBox(height: 24),
                            // Chat — percakapan User dengan bengkel yang dipilih.
                            _buildChatCard(context),
                            const SizedBox(height: 24),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Expanded(
                                  child: Text(
                                    "Riwayat Perawatan Terbaru",
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF1E3A8A),
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () {
                                    ScaffoldMessenger.of(context)
                                        .clearSnackBars();
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => ServiceHistoryScreen(
                                          user: widget.user,
                                        ),
                                      ),
                                    ).then((_) => _loadRecords());
                                  },
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: const [
                                      Text("Lihat Semua"),
                                      SizedBox(width: 4),
                                      Icon(Icons.chevron_right, size: 18),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            _records.isEmpty
                                ? Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 40,
                                    ),
                                    child: Center(
                                      child: Text(
                                        _hasDataErrors
                                            ? "Gagal memuat catatan perawatan dari database."
                                            : "Belum ada catatan perawatan. Tambahkan catatan pertama Anda!",
                                        style: const TextStyle(
                                          color: Colors.grey,
                                        ),
                                      ),
                                    ),
                                  )
                                : ListView.builder(
                                    shrinkWrap: true,
                                    physics:
                                        const NeverScrollableScrollPhysics(),
                                    itemCount: _records.length > 5
                                        ? 5
                                        : _records.length,
                                    itemBuilder: (context, index) {
                                      final record = _records[index];
                                      return Card(
                                        margin: const EdgeInsets.only(
                                          bottom: 12,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: ListTile(
                                          leading: const CircleAvatar(
                                            backgroundColor: Color(0xFFFEF3C7),
                                            child: Icon(
                                              Icons.build,
                                              color: Color(0xFFF97316),
                                            ),
                                          ),
                                          title: Text(
                                            ServiceTypes.canonical(
                                              record.serviceType,
                                            ),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          subtitle: Text(
                                            "Tanggal: ${Formatters.formatDate(record.serviceDate)} • Odometer: ${record.odometer} km",
                                          ),
                                          trailing: Text(
                                            Formatters.formatCurrency(
                                              record.cost,
                                            ),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              color: Color(0xFF1E3A8A),
                                              fontSize: 16,
                                            ),
                                          ),
                                          onTap: () {
                                            // Kartu hanya membuka detail
                                            // (read-only); edit/hapus dilakukan
                                            // dari halaman detail / riwayat.
                                            Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    ServiceDetailScreen(
                                                      user: widget.user,
                                                      record: record,
                                                    ),
                                              ),
                                            ).then((_) => _loadRecords());
                                          },
                                        ),
                                      );
                                    },
                                  ),
                            // Padding bawah agar kartu terakhir tidak
                            // tertutup oleh FloatingActionButton.
                            const SizedBox(height: 72),
                          ],
                        ),
                      ),
                    ),
                  ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => AddEditServiceScreen(user: widget.user),
              ),
            ).then((_) => _loadRecords());
          },
          backgroundColor: const Color(0xFFF97316),
          icon: const Icon(Icons.add, color: Colors.white),
          label: const Text(
            "Tambah Servis",
            style: TextStyle(color: Colors.white),
          ),
        ),
      ),
    );
  }

  Widget _buildReminderCard(
    ReminderIndicatorInfo info, {
    required VoidCallback onAddReminder,
    VoidCallback? onViewDetail,
  }) {
    final iconBgColor = info.color.withValues(alpha: 0.12);
    final badgeBgColor = info.color.withValues(alpha: 0.12);

    return Container(
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withValues(alpha: 0.1),
            spreadRadius: 2,
            blurRadius: 5,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Baris atas: ikon + teks + badge (responsif)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: iconBgColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(info.icon, color: info.color, size: 26),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      info.titleText,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1E3A8A),
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      info.subtitleText,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: info.color,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (info.descriptionText.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        info.descriptionText,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: badgeBgColor,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  info.badgeText,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: info.color,
                  ),
                  maxLines: 1,
                  softWrap: false,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Indikator visual: kartu dapat dibuka / aksi "Lihat Detail"
          if (onViewDetail != null)
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: onViewDetail,
              child: Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E3A8A).withValues(alpha: 0.08),
                  border: Border.all(
                    color: const Color(0xFF1E3A8A).withValues(alpha: 0.35),
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.visibility_outlined,
                      size: 20,
                      color: Color(0xFF1E3A8A),
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Lihat Detail Pengingat',
                        style: TextStyle(
                          color: Color(0xFF1E3A8A),
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right,
                      size: 20,
                      color: Color(0xFF1E3A8A),
                    ),
                  ],
                ),
              ),
            ),
          // Tombol aksi terpisah agar jelas dan tidak memaksa satu baris
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              onPressed: onAddReminder,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF1E3A8A)
                    .withValues(alpha: 0.12),
                foregroundColor: const Color(0xFF1E3A8A),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.calendar_month_outlined, size: 20),
              label: const Text(
                'Tambah Pengingat',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Kartu akses fitur Booking Servis.
  Widget _buildBookingCard(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final onlineUserId = await _resolveOnlineUserId();
        if (!context.mounted) return;
        if (onlineUserId == null || onlineUserId.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Login online terlebih dahulu untuk mengakses booking.'),
            ),
          );
          return;
        }
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => BookingListUserScreen(userId: onlineUserId),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: const Color(0xFF1E3A8A).withValues(alpha: 0.25),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withValues(alpha: 0.1),
              spreadRadius: 2,
              blurRadius: 5,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: const Color(0xFF1E3A8A).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.event_available_outlined,
                color: Color(0xFF1E3A8A),
                size: 26,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Booking Servis',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E3A8A),
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Jadwalkan, ubah, batalkan & pantau riwayat booking',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Color(0xFF1E3A8A)),
          ],
        ),
      ),
    );
  }

  /// Kartu akses fitur pencarian bengkel (peta OpenStreetMap).
  Widget _buildFindWorkshopCard(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => WorkshopMapScreen(user: widget.user),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: const Color(0xFF1E3A8A).withValues(alpha: 0.25),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withValues(alpha: 0.1),
              spreadRadius: 2,
              blurRadius: 5,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: const Color(0xFF1E3A8A).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.map_outlined,
                color: Color(0xFF1E3A8A),
                size: 26,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Cari Bengkel',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E3A8A),
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Temukan bengkel terdekat di peta',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Color(0xFF1E3A8A)),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryItem(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white70, fontSize: 12),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  /// Kartu "Lapor Kerusakan": pilih bengkel aktif + kirim laporan via
  /// [ServiceRequestFormScreen]. Setelah sukses, SnackBar muncul.
  Widget _buildDamageReportCard(BuildContext context) {
    return FutureBuilder<WorkshopPage>(
      future: _workshopsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Card(
            child: const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }
        if (snapshot.hasError) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Gagal memuat bengkel: ${snapshot.error}',
                style: const TextStyle(color: Colors.red),
              ),
            ),
          );
        }
        final workshops = snapshot.data?.workshops ?? const <WorkshopModel>[];
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Lapor Kerusakan',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                if (workshops.isEmpty)
                  const Text(
                    'Belum ada bengkel aktif. Coba pencarian di peta.',
                    style: TextStyle(fontSize: 14, color: Colors.grey),
                  )
                else
                  Column(
                    children: workshops.map((w) {
                      return ListTile(
                        leading: const Icon(Icons.build_circle),
                        title: Text(
                          w.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          w.address,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(0, 36),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () async {
                            final onlineUserId = await _resolveOnlineUserId();
                            if (!context.mounted) return;
                            if (onlineUserId == null) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Login untuk melapor kerusakan',
                                  ),
                                ),
                              );
                              return;
                            }
                            final requestNumber =
                                'REQ-${DateTime.now().millisecondsSinceEpoch}';
                            final sent = await Navigator.of(context).push<bool>(
                              MaterialPageRoute(
                                builder: (_) => ServiceRequestFormScreen(
                                  userId: onlineUserId,
                                  workshopId: w.id,
                                  requestNumber: requestNumber,
                                ),
                              ),
                            );
                            if (sent == true && context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Laporan terkirim'),
                                ),
                              );
                            }
                          },
                          child: const Text('Lapor'),
                        ),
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

  /// Kartu "Chat Bengkel": inisiasi percakapan (getOrCreate) dengan bengkel,
  /// lalu buka ChatScreen.
  Widget _buildChatCard(BuildContext context) {
    return FutureBuilder<WorkshopPage>(
      future: _workshopsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Card(
            child: const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }
        if (snapshot.hasError) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Gagal memuat bengkel: ${snapshot.error}',
                style: const TextStyle(color: Colors.red),
              ),
            ),
          );
        }
        final workshops = snapshot.data?.workshops ?? const <WorkshopModel>[];
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Chat Bengkel',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                if (workshops.isEmpty)
                  const Text(
                    'Belum ada bengkel aktif.',
                    style: TextStyle(fontSize: 14, color: Colors.grey),
                  )
                else
                  Column(
                    children: workshops.map((w) {
                      return ListTile(
                        leading: const Icon(Icons.chat_bubble_outline),
                        title: Text(
                          w.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          w.address,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(0, 36),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () async {
                            final onlineUserId = SupabaseService
                                    .instance?.client.auth.currentUser?.id ??
                                await ModeService.instance.getOnlineUserId();
                            if (!context.mounted) return;
                            if (onlineUserId == null) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Login untuk chat'),
                                ),
                              );
                              return;
                            }
                            if (w.ownerId == onlineUserId) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Anda adalah pemilik bengkel ini. Gunakan Mode Owner untuk membalas chat pelanggan.',
                                  ),
                                ),
                              );
                              return;
                            }
                            try {
                              final conv = await ConversationRepository()
                                  .getOrCreate(
                                    userId: onlineUserId,
                                    workshopId: w.id,
                                  );
                              if (!context.mounted) return;
                              await Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => ChatScreen(
                                    conversationId: conv.id,
                                    currentUserId: onlineUserId,
                                    title: 'Chat: ${w.name}',
                                    peerName: w.name,
                                    peerSubtitle: 'Bengkel',
                                  ),
                                ),
                              );
                            } catch (e) {
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Gagal memulai chat: $e'),
                                ),
                              );
                            }
                          },
                          child: const Text('Chat'),
                        ),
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

  /// Kartu "Kendaraan Saya": daftar kendaraan user (online via Supabase
  /// tabel `motorcycles`), tambah/edit via [MotorcycleFormScreen], hapus
  /// dengan konfirmasi.
  Widget _buildMotorcycleCard(BuildContext context) {
    final repo = MotorcycleRepository();
    if (!repo.isOnline) {      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const Icon(Icons.two_wheeler, color: Color(0xFF1E3A8A)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Kendaraan Saya',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Mode online: Supabase belum terkoneksi.',
                      style:
                          TextStyle(fontSize: 12, color: Colors.grey[600]),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return FutureBuilder<String?>(
      future: _onlineUserIdFuture,
      builder: (context, userSnapshot) {
        final onlineUserId = userSnapshot.data;
        if (onlineUserId == null) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: const Row(
                children: [
                  Icon(Icons.two_wheeler, color: Color(0xFF1E3A8A)),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Kendaraan Saya',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Login untuk mengelola kendaraan Anda.',
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return FutureBuilder<List<MotorcycleModel>>(
          future: _motorcyclesFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return Card(
                child: const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
              );
            }
            if (snapshot.hasError) {
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Gagal memuat kendaraan: ${snapshot.error}',
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              );
            }
            final vehicles = snapshot.data ?? const <MotorcycleModel>[];
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Kendaraan Saya',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        IconButton(
                          onPressed: () async {
                            final saved = await Navigator.of(context).push<bool>(
                              MaterialPageRoute(
                                builder: (_) => MotorcycleFormScreen(
                                  userId: onlineUserId,
                                ),
                              ),
                            );
                            if (saved == true) {
                              await _loadData();
                            }
                          },
                          icon: const Icon(Icons.add),
                          tooltip: 'Tambah kendaraan',
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (vehicles.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: const Text(
                          'Belum ada kendaraan. Tambahkan kendaraan Anda.',
                          style: TextStyle(fontSize: 14, color: Colors.grey),
                        ),
                      )
                    else
                      ...vehicles.map(
                        (v) => ListTile(
                          leading: const Icon(
                            Icons.two_wheeler,
                            color: Color(0xFF1E3A8A),
                          ),
                          title: Text(v.displayName,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              )),
                          subtitle: Text(
                            '${v.licensePlate}${v.year > 0 ? ' • ${v.year}' : ''}',
                            style:
                                const TextStyle(fontSize: 12, color: Colors.grey),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                onPressed: () async {
                                  final ok = await Navigator.of(context)
                                      .push<bool>(
                                        MaterialPageRoute(
                                          builder: (_) => MotorcycleFormScreen(
                                            userId: onlineUserId,
                                            existing: v,
                                          ),
                                        ),
                                      );
                                  if (ok == true) {
                                    await _loadData();
                                  }
                                },
                                icon: const Icon(Icons.edit, size: 20),
                                tooltip: 'Edit',
                              ),
                              IconButton(
                                onPressed: () async {
                                  final confirmed =
                                      await showDialog<bool>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: const Text('Hapus kendaraan?'),
                                      content: Text(
                                        'Hapus "${v.displayName}" dari daftar kendaraan Anda?',
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.pop(ctx,
                                              false),
                                          child: const Text('Batal'),
                                        ),
                                        TextButton(
                                          onPressed: () => Navigator.pop(ctx,
                                              true),
                                          child: const Text('Hapus'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirmed == true) {
                                    try {
                                      await repo.delete(v.id);
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Kendaraan dihapus',
                                            ),
                                          ),
                                        );
                                      }
                                      await _loadData();
                                    } catch (e) {
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'Gagal menghapus: $e',
                                            ),
                                          ),
                                        );
                                      }
                                    }
                                  }
                                },
                                icon: const Icon(Icons.delete, size: 20),
                                tooltip: 'Hapus',
                              ),
                            ],
                          ),
                        ),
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
}
