import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:motocare/data/models/booking_model.dart';
import 'package:motocare/data/models/motorcycle_model.dart';
import 'package:motocare/data/repositories/booking_repository.dart';
import 'package:motocare/data/repositories/motorcycle_repository.dart';
import 'package:motocare/features/workshops/routing_service.dart';
import 'package:motocare/features/workshops/workshop_map_service.dart';
import 'package:motocare/main.dart';
import 'package:motocare/services/mode_service.dart';
import 'package:motocare/services/notification_service.dart';
import 'package:motocare/services/supabase_service.dart';
import 'package:motocare/services/unified_auth_service.dart';

final GlobalKey _shotKey = GlobalKey();
final Map<String, String> _shots = <String, String>{};

Future<void> _saveShot(WidgetTester tester, String fileName) async {
  await tester.pump(const Duration(milliseconds: 400));
  final boundary =
      _shotKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
  if (boundary == null) {
    debugPrint('E2E SHOT SKIPPED (no boundary): $fileName');
    return;
  }
  final image = await boundary.toImage(pixelRatio: 1.0);
  final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
  if (byteData == null) return;
  _shots[fileName] = base64Encode(byteData.buffer.asUint8List());
  debugPrint('E2E SHOT CAPTURED: $fileName (${byteData.lengthInBytes} bytes)');
}

Future<bool> _waitForFinder(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 25),
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 250));
    if (finder.evaluate().isNotEmpty) {
      return true;
    }
  }
  return finder.evaluate().isNotEmpty;
}

Future<void> _scrollAndTap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump(const Duration(milliseconds: 200));
  await tester.tap(finder, warnIfMissed: false);
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _goBack(WidgetTester tester) async {
  final arrowBack = find.byIcon(Icons.arrow_back);
  if (arrowBack.evaluate().isNotEmpty) {
    await tester.tap(arrowBack.first);
    await tester.pump(const Duration(milliseconds: 300));
    return;
  }
  final backTooltip = find.byTooltip('Back');
  if (backTooltip.evaluate().isNotEmpty) {
    await tester.tap(backTooltip.first);
    await tester.pump(const Duration(milliseconds: 300));
    return;
  }
  await tester.pageBack();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _loginWith(
  WidgetTester tester, {
  required String email,
  required String password,
}) async {
  final hasMasuk = find.text('Masuk').evaluate().isNotEmpty;
  if (hasMasuk) {
    await tester.tap(find.text('Masuk'));
    await _waitForFinder(tester, find.text('Login'));
  }

  expect(find.byType(TextFormField).evaluate().length, greaterThanOrEqualTo(2));
  await tester.enterText(find.byType(TextFormField).at(0), email);
  await tester.enterText(find.byType(TextFormField).at(1), password);
  await tester.pump(const Duration(milliseconds: 200));

  await _scrollAndTap(tester, find.text('Login'));

  // Jika dialog Recovery Code Baru muncul (mis. akun login pertama kali di mirror SQLite baru),
  // pastikan isinya BUKAN hash BCrypt, lalu tutup dialog agar lanjut ke Pilih Mode Aplikasi.
  final end = DateTime.now().add(const Duration(seconds: 25));
  bool gotSplash = false;
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 250));
    if (find.text('Pilih Mode Aplikasi').evaluate().isNotEmpty) {
      gotSplash = true;
      break;
    }
    if (find.text('Recovery Code Baru').evaluate().isNotEmpty) {
      expect(find.textContaining(r'$2a$').evaluate(), isEmpty);
      expect(find.textContaining(r'$2b$').evaluate(), isEmpty);
      final okBtn = find.text('Saya Sudah Simpan');
      if (okBtn.evaluate().isNotEmpty) {
        await tester.tap(okBtn);
        await tester.pump(const Duration(milliseconds: 300));
      }
    }
  }
  expect(
    gotSplash,
    isTrue,
    reason: 'Harus masuk ke halaman Pilih Mode Aplikasi setelah login $email',
  );
  expect(find.textContaining(r'$2a$').evaluate(), isEmpty);
  expect(find.textContaining(r'$2b$').evaluate(), isEmpty);
}

Future<void> _logoutFromDashboard(WidgetTester tester) async {
  final logoutIcon = find.byIcon(Icons.logout).first;
  await tester.tap(logoutIcon);
  await _waitForFinder(tester, find.text('Logout Akun'));
  await tester.tap(find.text('Logout'));
  final backToLogin = await _waitForFinder(
    tester,
    find.text('Login'),
    timeout: const Duration(seconds: 15),
  );
  expect(backToLogin, isTrue, reason: 'Harus kembali ke LoginScreen');
  expect(SupabaseService.instance?.auth.currentSession, isNull);
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.reportData = <String, dynamic>{'shots': _shots};

  const ownerEmail = 'owner@test.com';
  const ownerPassword = 'password';
  const userEmail = 'user@test.com';
  const userPassword = 'password';
  final bookingNote =
      'E2E Audit Booking ${DateTime.now().millisecondsSinceEpoch}';

  setUpAll(() async {
    try {
      await dotenv.load(fileName: '.env', isOptional: true);
    } catch (_) {}
    try {
      await SupabaseService.initialize();
    } catch (_) {}
    await NotificationService().init();
    await UnifiedAuthService.instance.logout();
    await ModeService.instance.clearSession();
  });

  testWidgets('E2E Audit Verification: User & Owner Flow dengan Supabase', (
    WidgetTester tester,
  ) async {
    expect(
      SupabaseService.instance,
      isNotNull,
      reason: 'Supabase harus terkonfigurasi di .env untuk E2E test ini',
    );

    final dirUrl = buildOsmDirectionsUrl(
      startLat: -6.2088,
      startLng: 106.8456,
      endLat: -6.2156,
      endLng: 106.8520,
    );
    expect(dirUrl, startsWith('https://www.openstreetmap.org/directions'));

    final geoUri = buildGeoNavigationUri(
      -6.2156,
      106.8520,
      label: 'Bengkel Test',
    );
    expect(geoUri.scheme, 'geo');
    expect(geoUri.path, '-6.2156,106.852');

    await tester.pumpWidget(
      RepaintBoundary(
        key: _shotKey,
        child: const MotoCareApp(),
      ),
    );
    await _waitForFinder(tester, find.text('Masuk'));

    // =========================================================================
    // SKENARIO 1: LOGIN USER & VALIDASI AKSES MODE
    // =========================================================================
    await _loginWith(tester, email: userEmail, password: userPassword);

    expect(find.text('Mode User'), findsOneWidget);
    expect(
      find.text('Mode Owner'),
      findsNothing,
      reason: 'Akun user biasa tidak boleh melihat Mode Owner',
    );
    await _saveShot(tester, '01_user_mode_selection.png');

    await _scrollAndTap(tester, find.text('Mode User'));
    final onUserDashboard = await _waitForFinder(
      tester,
      find.text('Ringkasan Perawatan'),
      timeout: const Duration(seconds: 20),
    );
    expect(onUserDashboard, isTrue);
    await tester.pump(const Duration(seconds: 3));

    expect(find.textContaining("Instance of 'MotorcycleModel'"), findsNothing);

    final motoRepo = MotorcycleRepository();
    var myMotors = await motoRepo.listMine();
    if (myMotors.isEmpty) {
      final uid = await ModeService.instance.getOnlineUserId();
      if (uid != null) {
        await motoRepo.add(
          MotorcycleModel(
            id: '',
            userId: uid,
            brand: 'Honda',
            model: 'Vario 160',
            year: 2024,
            licensePlate: 'B 1234 E2E',
            odometer: 5000,
          ),
        );
        myMotors = await motoRepo.listMine();
      }
    }
    expect(myMotors, isNotEmpty, reason: 'User harus punya minimal 1 motor');

    final wsPage = await WorkshopMapService(null)
        .searchWorkshops(const WorkshopSearchFilter(onlyActive: true));
    expect(
      wsPage.workshops,
      isNotEmpty,
      reason: 'Harus ada minimal 1 bengkel aktif di Supabase',
    );

    await tester.ensureVisible(find.text('Lapor Kerusakan'));
    await _saveShot(tester, '02_user_dashboard.png');

    // Verifikasi Buat & Hapus Pengingat (pastikan tidak ada PlatformException)
    final reminderTitle = 'E2E Pengingat ${DateTime.now().millisecondsSinceEpoch}';
    final reminderEntry = find.text('Servis Terlewat!').evaluate().isNotEmpty
        ? find.text('Servis Terlewat!')
        : find.text('Jadwal Hari Ini').evaluate().isNotEmpty
            ? find.text('Jadwal Hari Ini')
            : find.text('Jadwal Berikutnya').evaluate().isNotEmpty
                ? find.text('Jadwal Berikutnya')
                : find.text('Belum ada pengingat');
    if (reminderEntry.evaluate().isNotEmpty) {
      await _scrollAndTap(tester, reminderEntry.first);
      await tester.pump(const Duration(milliseconds: 500));
      if (find.text('Detail Pengingat').evaluate().isNotEmpty) {
        await _goBack(tester);
        await _waitForFinder(tester, find.text('Ringkasan Perawatan'));
      }
      if (await _waitForFinder(tester, find.text('Tambah'), timeout: const Duration(seconds: 5))) {
        await tester.tap(find.text('Tambah'));
        expect(
          await _waitForFinder(tester, find.text('Tambah Pengingat')),
          isTrue,
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Judul Pengingat'),
          reminderTitle,
        );
        await tester.tap(find.widgetWithText(TextFormField, 'Target Tanggal'));
        final okDateBtn = find.byWidgetPredicate(
          (w) => w is Text && (w.data == 'OK' || w.data == 'OKE'),
        );
        expect(await _waitForFinder(tester, okDateBtn), isTrue);
        await tester.tap(okDateBtn.last);
        await tester.pump(const Duration(milliseconds: 300));
        await _scrollAndTap(tester, find.text('Simpan Pengingat'));
        final reminderCards = find.ancestor(
          of: find.text(reminderTitle),
          matching: find.byType(Card),
        );
        expect(
          await _waitForFinder(tester, reminderCards),
          isTrue,
          reason: 'Pengingat baru harus muncul di daftar',
        );
        await _scrollAndTap(
          tester,
          find.descendant(
            of: reminderCards.first,
            matching: find.byIcon(Icons.delete),
          ),
        );
        expect(
          await _waitForFinder(tester, find.text('Hapus Pengingat')),
          isTrue,
        );
        await tester.tap(find.text('Hapus'));
        expect(
          await _waitForFinder(tester, find.text('Pengingat berhasil dihapus!')),
          isTrue,
          reason: 'Hapus pengingat tidak boleh memicu PlatformException',
        );
        await _goBack(tester);
        await _waitForFinder(tester, find.text('Ringkasan Perawatan'));
      }
    }

    // Verifikasi form Laporan Kerusakan menampilkan tombol Kamera & Galeri
    await _scrollAndTap(tester, find.text('Lapor').first);
    expect(
      await _waitForFinder(tester, find.text('Buat Laporan Kerusakan')),
      isTrue,
    );
    expect(await _waitForFinder(tester, find.text('Kamera')), isTrue);
    expect(await _waitForFinder(tester, find.text('Galeri')), isTrue);
    await _saveShot(tester, '02b_damage_report_camera_gallery.png');
    await _goBack(tester);
    await _waitForFinder(tester, find.text('Ringkasan Perawatan'));

    // Verifikasi Chat User: kirim pesan dan pastikan bubble rata kanan
    final ts = DateTime.now().millisecondsSinceEpoch;
    final userChatMsg = 'Halo bengkel, tes chat user $ts';
    final ownerReplyMsg = 'Siap kak, silakan datang $ts';

    await _scrollAndTap(tester, find.text('Chat').first);
    expect(
      await _waitForFinder(tester, find.text('Ketik pesan...')),
      isTrue,
    );
    final appBarTitleText = tester
        .widgetList<Text>(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.byType(Text),
          ),
        )
        .firstOrNull;
    final chattedWorkshopName = appBarTitleText?.data?.trim() ?? '';
    expect(chattedWorkshopName, isNotEmpty);
    await tester.enterText(find.byType(TextField), userChatMsg);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byIcon(Icons.send));
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(milliseconds: 400));
    final userBubbleFinder = find.descendant(
      of: find.byType(ListView),
      matching: find.text(userChatMsg),
    );
    expect(
      await _waitForFinder(tester, userBubbleFinder),
      isTrue,
      reason: 'Pesan User harus tampil di daftar pesan Chat',
    );
    final userSentAlign = tester.widget<Align>(
      find
          .ancestor(
            of: userBubbleFinder,
            matching: find.byType(Align),
          )
          .first,
    );
    expect(
      userSentAlign.alignment,
      Alignment.centerRight,
      reason: 'Pesan yang dikirim User harus berada di sebelah kanan',
    );
    await _saveShot(tester, '02c_user_chat_sent_right.png');
    await _goBack(tester);
    await _waitForFinder(tester, find.text('Ringkasan Perawatan'));

    // Bersihkan booking aktif lama dari test sebelumnya agar skenario baru bersih
    final uid = await ModeService.instance.getOnlineUserId();
    if (uid != null) {
      final bookingRepo = BookingRepository();
      final existingBookings = await bookingRepo.listForUser(uid);
      for (final b in existingBookings) {
        if (b.status.isActive) {
          await bookingRepo.updateStatus(
            bookingId: b.id,
            status: BookingStatus.cancelled,
          );
        }
      }
    }

    // Buka Booking Servis -> verifikasi tab Riwayat, Buat -> Edit -> Batalkan -> Buat lagi untuk Owner
    await _scrollAndTap(tester, find.text('Booking Servis'));
    expect(
      await _waitForFinder(tester, find.text('Booking & Riwayat Servis')),
      isTrue,
    );
    expect(find.text('Semua'), findsOneWidget);
    expect(find.text('Aktif'), findsOneWidget);
    expect(find.text('Riwayat'), findsOneWidget);

    await tester.tap(find.text('Buat Booking'));
    expect(
      await _waitForFinder(tester, find.text('Buat Booking Servis')),
      isTrue,
    );

    expect(
      await _waitForFinder(
        tester,
        find.text('Jadwal Servis'),
        timeout: const Duration(seconds: 20),
      ),
      isTrue,
      reason: 'Form Buat Booking Servis harus selesai loading',
    );

    await _scrollAndTap(tester, find.text('Jadwal Servis'));
    final okFinder = find.byWidgetPredicate(
      (w) => w is Text && (w.data == 'OK' || w.data == 'OKE'),
    );
    expect(
      await _waitForFinder(tester, okFinder),
      isTrue,
      reason: 'showDatePicker Locale(id, ID) harus terbuka tanpa crash',
    );
    await _saveShot(tester, '03_booking_form_datepicker.png');
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    final dayFinder = find.text('${tomorrow.day}');
    if (dayFinder.evaluate().isNotEmpty) {
      await tester.tap(dayFinder.last);
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.tap(okFinder.last);
    expect(await _waitForFinder(tester, okFinder), isTrue);
    await tester.tap(okFinder.last);
    await tester.pump(const Duration(milliseconds: 300));

    final tempDraftNote = 'Draft Booking $ts';
    final editedDraftNote = 'Edited Booking $ts';
    final noteField = find.widgetWithText(
      TextFormField,
      'Keluhan / Layanan / Catatan',
    );
    await tester.enterText(noteField, tempDraftNote);
    await tester.pump(const Duration(milliseconds: 200));

    await _scrollAndTap(tester, find.text('Kirim Booking'));
    expect(
      await _waitForFinder(tester, find.text('Booking & Riwayat Servis')),
      isTrue,
    );
    expect(
      await _waitForFinder(tester, find.textContaining(tempDraftNote)),
      isTrue,
    );

    // Uji fitur Edit booking oleh User
    await _scrollAndTap(tester, find.text('Edit').first);
    expect(
      await _waitForFinder(tester, find.text('Edit Booking Servis')),
      isTrue,
    );
    expect(
      await _waitForFinder(
        tester,
        find.text('Jadwal Servis'),
        timeout: const Duration(seconds: 20),
      ),
      isTrue,
      reason: 'Form Edit Booking Servis harus selesai loading',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Keluhan / Layanan / Catatan'),
      editedDraftNote,
    );
    await tester.pump(const Duration(milliseconds: 200));
    await _scrollAndTap(tester, find.text('Simpan Perubahan'));
    expect(
      await _waitForFinder(tester, find.text('Booking & Riwayat Servis')),
      isTrue,
    );
    expect(
      await _waitForFinder(tester, find.textContaining(editedDraftNote)),
      isTrue,
      reason: 'Catatan booking hasil edit harus tampil',
    );

    // Uji fitur Batalkan booking oleh User dan verifikasi masuk ke tab Riwayat
    await _scrollAndTap(tester, find.text('Batalkan').first);
    expect(
      await _waitForFinder(tester, find.text('Batalkan Booking?')),
      isTrue,
    );
    await tester.tap(find.text('Ya, Batalkan'));
    expect(
      await _waitForFinder(tester, find.text('Booking dibatalkan')),
      isTrue,
    );
    await tester.tap(find.text('Riwayat'));
    expect(
      await _waitForFinder(tester, find.textContaining(editedDraftNote)),
      isTrue,
      reason: 'Booking yang dibatalkan harus tetap tersimpan di tab Riwayat',
    );

    // Kembali ke tab Semua lalu buat booking baru untuk diproses oleh Owner
    await tester.tap(find.text('Semua'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Buat Booking'));
    expect(
      await _waitForFinder(tester, find.text('Buat Booking Servis')),
      isTrue,
    );
    expect(
      await _waitForFinder(tester, find.text('Jadwal Servis')),
      isTrue,
    );
    await _scrollAndTap(tester, find.text('Jadwal Servis'));
    expect(await _waitForFinder(tester, okFinder), isTrue);
    if (dayFinder.evaluate().isNotEmpty) {
      await tester.tap(dayFinder.last);
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.tap(okFinder.last);
    expect(await _waitForFinder(tester, okFinder), isTrue);
    await tester.tap(okFinder.last);
    await tester.pump(const Duration(milliseconds: 300));

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Keluhan / Layanan / Catatan'),
      bookingNote,
    );
    await tester.pump(const Duration(milliseconds: 200));
    await _scrollAndTap(tester, find.text('Kirim Booking'));
    expect(
      await _waitForFinder(tester, find.text('Booking & Riwayat Servis')),
      isTrue,
    );
    expect(
      await _waitForFinder(tester, find.textContaining(bookingNote)),
      isTrue,
      reason: 'Booking baru harus muncul di Booking & Riwayat Servis',
    );
    await _saveShot(tester, '04_user_booking_pending.png');

    await _goBack(tester);
    await _waitForFinder(tester, find.text('Ringkasan Perawatan'));
    await _logoutFromDashboard(tester);

    // =========================================================================
    // SKENARIO 2: LOGIN OWNER, CHAT MASUK, INVENTORY/LAPORAN, & PROSES BOOKING
    // =========================================================================
    await _loginWith(tester, email: ownerEmail, password: ownerPassword);

    expect(find.text('Mode User'), findsOneWidget);
    expect(
      find.text('Mode Owner'),
      findsOneWidget,
      reason: 'Akun owner harus melihat Mode User & Mode Owner',
    );
    await _saveShot(tester, '05_owner_mode_selection.png');

    await _scrollAndTap(tester, find.text('Mode Owner'));
    final onOwnerDashboard = await _waitForFinder(
      tester,
      find.text('Ringkasan Bengkel'),
      timeout: const Duration(seconds: 20),
    );
    expect(onOwnerDashboard, isTrue);
    await tester.pump(const Duration(seconds: 3));

    expect(find.text('Booking Baru'), findsOneWidget);
    expect(find.text('Booking Aktif'), findsOneWidget);
    expect(find.text('Tambah Lokasi Bengkel'), findsOneWidget);
    expect(find.textContaining('Percakapan '), findsNothing);
    await _saveShot(tester, '06_owner_dashboard.png');

    // Uji Tambah Lokasi Bengkel (multi-workshop Owner)
    final branchName = 'Bengkel Cabang E2E $ts';
    await _scrollAndTap(tester, find.text('Tambah Lokasi Bengkel'));
    expect(
      await _waitForFinder(tester, find.text('Tambah Bengkel')),
      isTrue,
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nama bengkel'),
      branchName,
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Alamat'),
      'Jl. Cabang E2E No. 2, Balikpapan',
    );
    await tester.pump(const Duration(milliseconds: 200));
    await _scrollAndTap(tester, find.text('Simpan Profil Bengkel'));
    expect(
      await _waitForFinder(
        tester,
        find.text('Lokasi bengkel baru berhasil ditambahkan.'),
      ),
      isTrue,
      reason: 'Owner harus dapat menambah lokasi bengkel baru',
    );
    expect(
      await _waitForFinder(tester, find.text(branchName)),
      isTrue,
      reason: 'Cabang bengkel baru harus tampil di dashboard Owner',
    );

    // Cek Chat Masuk di Owner Dashboard: harus ada email & preview pesan terakhir dari User
    await tester.ensureVisible(find.text('Chat Masuk'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      await _waitForFinder(tester, find.textContaining(userEmail)),
      isTrue,
      reason: 'Chat Masuk harus menampilkan akun pengirim (email/nama)',
    );
    expect(
      find.textContaining('Pelanggan: $userChatMsg'),
      findsOneWidget,
      reason: 'Chat Masuk harus menampilkan preview pesan terakhir dari pelanggan',
    );
    await _saveShot(tester, '06a_owner_incoming_chats.png');

    // Buka percakapan di sisi Owner -> pesan User di kiri, balasan Owner di kanan
    await _scrollAndTap(tester, find.textContaining(userEmail).first);
    final incomingBubbleFinder = find.descendant(
      of: find.byType(ListView),
      matching: find.text(userChatMsg),
    );
    expect(
      await _waitForFinder(tester, incomingBubbleFinder),
      isTrue,
      reason: 'Owner harus melihat pesan masuk dari User',
    );
    final incomingOnOwnerAlign = tester.widget<Align>(
      find
          .ancestor(
            of: incomingBubbleFinder,
            matching: find.byType(Align),
          )
          .first,
    );
    expect(
      incomingOnOwnerAlign.alignment,
      Alignment.centerLeft,
      reason: 'Pesan dari User di sisi Owner harus rata kiri',
    );

    await tester.enterText(find.byType(TextField), ownerReplyMsg);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byIcon(Icons.send));
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(milliseconds: 400));
    final ownerReplyFinder = find.descendant(
      of: find.byType(ListView),
      matching: find.text(ownerReplyMsg),
    );
    expect(
      await _waitForFinder(tester, ownerReplyFinder),
      isTrue,
      reason: 'Balasan Owner harus tampil di ListView Chat',
    );
    final ownerReplyAlign = tester.widget<Align>(
      find
          .ancestor(
            of: ownerReplyFinder,
            matching: find.byType(Align),
          )
          .first,
    );
    expect(
      ownerReplyAlign.alignment,
      Alignment.centerRight,
      reason: 'Balasan Owner harus rata kanan',
    );
    await _saveShot(tester, '06b_owner_chat_reply.png');
    await _goBack(tester);
    await _waitForFinder(tester, find.text('Ringkasan Bengkel'));

    // Buka Manajemen Inventaris
    await _scrollAndTap(tester, find.text('Manajemen Inventaris'));
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('Belum ada session online'), findsNothing);
    await _goBack(tester);
    await _waitForFinder(tester, find.text('Ringkasan Bengkel'));

    // Buka Transaksi Stok
    await _scrollAndTap(tester, find.text('Transaksi Stok'));
    expect(
      await _waitForFinder(tester, find.text('Riwayat Transaksi Stok')),
      isTrue,
    );
    await _goBack(tester);
    await _waitForFinder(tester, find.text('Ringkasan Bengkel'));

    // Buka Laporan Bengkel
    await _scrollAndTap(tester, find.text('Laporan Bengkel'));
    expect(
      await _waitForFinder(tester, find.textContaining('Laporan Bengkel')),
      isTrue,
    );
    await _goBack(tester);
    await _waitForFinder(tester, find.text('Ringkasan Bengkel'));

    // Buka Manajemen Booking & proses booking hingga Selesai
    await _scrollAndTap(tester, find.text('Manajemen Booking'));
    expect(
      await _waitForFinder(tester, find.text('Booking Masuk')),
      isTrue,
    );
    expect(
      await _waitForFinder(
        tester,
        find.textContaining(bookingNote),
        timeout: const Duration(seconds: 15),
      ),
      isTrue,
      reason: 'Booking dari User harus masuk ke Booking Masuk Owner',
    );
    await _saveShot(tester, '07_owner_booking_incoming.png');

    await _scrollAndTap(tester, find.text('Terima').first);
    expect(
      await _waitForFinder(
        tester,
        find.text('Mulai Kerjakan'),
        timeout: const Duration(seconds: 15),
      ),
      isTrue,
    );

    await _scrollAndTap(tester, find.text('Mulai Kerjakan').first);
    expect(
      await _waitForFinder(
        tester,
        find.text('Selesaikan Servis'),
        timeout: const Duration(seconds: 15),
      ),
      isTrue,
    );

    await _scrollAndTap(tester, find.text('Selesaikan Servis').first);
    expect(
      await _waitForFinder(
        tester,
        find.text('Selesai'),
        timeout: const Duration(seconds: 15),
      ),
      isTrue,
    );
    await _saveShot(tester, '08_owner_booking_completed.png');

    await _goBack(tester);
    await _waitForFinder(tester, find.text('Ringkasan Bengkel'));
    await _logoutFromDashboard(tester);

    // =========================================================================
    // SKENARIO 3: VERIFIKASI STATUS AKHIR & BALASAN CHAT DI SISI USER
    // =========================================================================
    await _loginWith(tester, email: userEmail, password: userPassword);
    await _scrollAndTap(tester, find.text('Mode User'));
    await _waitForFinder(tester, find.text('Ringkasan Perawatan'));

    await _scrollAndTap(tester, find.text('Booking Servis'));
    expect(
      await _waitForFinder(tester, find.text('Booking & Riwayat Servis')),
      isTrue,
    );
    await tester.tap(find.text('Riwayat'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      await _waitForFinder(tester, find.textContaining(bookingNote)),
      isTrue,
    );
    expect(
      await _waitForFinder(tester, find.text('Selesai')),
      isTrue,
      reason:
          'Status booking yang diselesaikan Owner harus terlihat Selesai di tab Riwayat User',
    );
    await _saveShot(tester, '09_user_booking_completed.png');

    await _goBack(tester);
    await _waitForFinder(tester, find.text('Ringkasan Perawatan'));

    // Buka kembali Chat di sisi User pada bengkel yang sama: pesan User di kanan dan balasan Owner di kiri
    await tester.ensureVisible(find.text('Chat Bengkel'));
    await tester.pump(const Duration(milliseconds: 300));
    final chatCard = find.ancestor(
      of: find.text('Chat Bengkel'),
      matching: find.byType(Card),
    );
    final targetTile = find.ancestor(
      of: find.descendant(
        of: chatCard,
        matching: find.text(chattedWorkshopName),
      ),
      matching: find.byType(ListTile),
    );
    expect(await _waitForFinder(tester, targetTile), isTrue);
    await _scrollAndTap(
      tester,
      find.descendant(of: targetTile.first, matching: find.text('Chat')),
    );
    final finalUserBubble = find.descendant(
      of: find.byType(ListView),
      matching: find.text(userChatMsg),
    );
    final finalOwnerBubble = find.descendant(
      of: find.byType(ListView),
      matching: find.text(ownerReplyMsg),
    );
    expect(
      await _waitForFinder(tester, finalOwnerBubble),
      isTrue,
      reason: 'Balasan dari Owner harus diterima User di ruang chat yang sama',
    );
    expect(await _waitForFinder(tester, finalUserBubble), isTrue);
    final finalUserAlign = tester.widget<Align>(
      find
          .ancestor(
            of: finalUserBubble,
            matching: find.byType(Align),
          )
          .first,
    );
    final finalOwnerAlign = tester.widget<Align>(
      find
          .ancestor(
            of: finalOwnerBubble,
            matching: find.byType(Align),
          )
          .first,
    );
    expect(finalUserAlign.alignment, Alignment.centerRight);
    expect(finalOwnerAlign.alignment, Alignment.centerLeft);
    await _saveShot(tester, '10_user_chat_with_owner_reply.png');

    await _goBack(tester);
    await _waitForFinder(tester, find.text('Ringkasan Perawatan'));

    // Verifikasi User menemukan lokasi cabang baru di Cari Bengkel & langsung terhubung ke Chat
    await _scrollAndTap(tester, find.text('Cari Bengkel'));
    expect(
      await _waitForFinder(tester, find.text('Cari Bengkel')),
      isTrue,
    );
    if (!await _waitForFinder(
      tester,
      find.text(branchName),
      timeout: const Duration(seconds: 10),
    )) {
      await tester.enterText(find.byType(TextField).first, branchName);
      await tester.pump(const Duration(milliseconds: 800));
    }
    expect(
      await _waitForFinder(
        tester,
        find.text(branchName),
        timeout: const Duration(seconds: 15),
      ),
      isTrue,
      reason: 'Lokasi bengkel baru dari Owner harus muncul di peta/pencarian User',
    );
    await _scrollAndTap(tester, find.text(branchName).first);
    expect(
      await _waitForFinder(tester, find.text('Chat')),
      isTrue,
      reason: 'Detail bengkel di peta harus punya tombol Chat langsung ke Owner',
    );
    await tester.tap(find.text('Chat').first);
    expect(
      await _waitForFinder(tester, find.text('Ketik pesan...')),
      isTrue,
      reason: 'User dari peta harus terhubung langsung ke room Chat cabang bengkel tersebut',
    );
    expect(find.textContaining(branchName), findsWidgets);
  });

  tearDownAll(() async {
    // Cleanup lokasi cabang E2E sementara di Supabase menggunakan sesi Owner
    try {
      await SupabaseService.instance?.client.auth.signInWithPassword(
        email: ownerEmail,
        password: ownerPassword,
      );
      final ownerUid = SupabaseService.instance?.client.auth.currentUser?.id;
      if (ownerUid != null) {
        final wsService = WorkshopMapService(null);
        final branches = await wsService.getOwnWorkshops(
          ownerUid,
          onlyActive: false,
        );
        for (final b in branches) {
          if (b.name.startsWith('Bengkel Cabang E2E ')) {
            await wsService.deleteWorkshop(b.id);
          }
        }
      }
    } catch (_) {}
  });
}
