# MotoCare — Audit dan Perbaikan Master

> **Dokumen pedoman utama penyelesaian MotoCare.** Berisi analisis kondisi aplikasi, temuan masalah (autentikasi Supabase, Offline Lokal, error 42501, fitur Owner/User, pengujian), serta rencana perbaikan terstruktur.

---

## 1. Tujuan dan Kondisi Aplikasi
- **Tujuan:** Menyelesaikan MotoCare sebagai aplikasi online berbasis Supabase PostgreSQL yang menghubungkan *User* (pemilik motor) dan *Owner* (pengelola bengkel) melalui data transaksi online real-time.
- **Kondisi Saat Ini:**
  - Lapisan database online Supabase (migrasi, RLS, storage, realtime) telah dirancang dan diuji pada level repositori (`flutter test` 352/352 lulus).
  - Logging inisialisasi Supabase di `main.dart` ditambahkan agar kegagalan inisialisasi (mode offline) dapat terdeteksi dari log.
  - Perbaikan `WorkshopMapService.searchWorkshops`: kalkulasi `hasMore` yang sebelumnya hard-coded `false` (dead code) kini mengikuti jumlah baris hasil query.
  - Autentikasi Supabase diperbaiki: penanganan error login kini membedakan `invalid_credentials` dari masalah lain (email belum terkonfirmasi, rate limit, dll.) — tidak lagi memaksa pesan "password salah" untuk semua kegagalan.
  - Status online/offline di Profil diperbaiki: bila sesi Supabase valid, status tetap **Online (Supabase)** meskipun pengambilan profil gagal (mis. permission 42501 belum di-apply di remote); data lokal ditampilkan sebagai fallback.
  - Kendala remote yang masih terbuka: permission `42501` pada tabel utama (GRANT table-level untuk role `authenticated` belum di-apply — menunggu persetujuan pemilik); remote RLS/trigger/migrasi tambahan belum dieksekusi.

---

## 2. Temuan Masalah Terbaru
1. **Integrasi Supabase:** Sebagian fitur masih fallback ke SQLite lokal atau belum terhubung penuh ke Supabase. **Status: SEDANG DIKERJAKAN.**
2. **Autentikasi & Password Salah:** Login email terdaftar di Supabase kadang gagal / memicu pesan password salah akibat penanganan error auth/state. **Status: SELESAI (perbaikan penanganan AuthException di `unified_auth_service.dart`).**
3. **Status Offline (Lokal):** Halaman Profil menampilkan status `Offline (Lokal)`. **Status: SELESAI (perbaikan `_loadProfile` di `profile_screen.dart` — sesi valid = Online meskipun profil gagal diambil).**
4. **Error Supabase 42501:** Dashboard dan Cari Bengkel memunculkan `PostgrestException 42501: permission denied for table workshops` karena role `authenticated` belum memiliki GRANT SELECT/INSERT/UPDATE/DELETE pada tabel utama. **Status: TERKENDALA (menunggu persetujuan GRANT; RLS tetap aktif, tidak GRANT ALL).**
5. **Dashboard, Cari Bengkel, Peta & GPS:** Memerlukan pemisahan tegas antara error query database dan data kosong, serta penanganan izin lokasi GPS dan default koordinat. **Status: SEDANG DIKERJAKAN** — perbaikan `hasMore` pada `WorkshopMapService.searchWorkshops` (halaman tetap bisa memuat data walau hasil jatuh tepat di batas limit), sedangkan pemisahan error-query vs data kosong dan penanganan GPS masih perlu verifikasi fungsional.

6. **Seluruh Fitur (Owner & User):** Perlu audit menyeluruh dari UI hingga backend untuk Registrasi, Login, Profil, Kendaraan Saya, Riwayat, Lokasi Bengkel, Cari Bengkel, Inventory, Booking, Chat, dan Laporan. **Status: SEDANG DIKERJAKAN** — audit per fitur masih berjalan (lihat §4).
7. **Pengujian:** Test suite 352 test lulus setelah perbaikan inisialisasi FFI (`databaseFactory`), `flutter analyze` 0 error/0 warning. **Status: SELESAI (352/352 lulus; perlu uji fungsional nyata Chrome & Android Emulator).**
8. **Keamanan:** Memastikan tidak ada kredensial, secret key, atau password tersimpan di dokumen atau kode klien (hanya URL dan publishable key di `.env`). **Status: SELESAI (audit `.env`/`.gitignore`; tidak ada service_role key di aplikasi).**

---

## 3. Urutan Prioritas Perbaikan
1. **Prioritas 1 (Kritis):** Autentikasi Supabase, penanganan error login, dan status online/offline di Profil. **Status: SELESAI.**
2. **Prioritas 2 (Akses Data):** Klarifikasi permission `authenticated` pada tabel utama (Grant/RLS proposal untuk mengatasi error 42501 tanpa mematikan RLS). **Status: TERKENDALA (menunggu persetujuan).**
3. **Prioritas 3 (Fitur Utama):** Sinkronisasi Dashboard User & Owner, Cari Bengkel, Peta, Booking, Inventory, dan Chat. **Status: SEDANG DIKERJAKAN** (perbaikan error swallow owner dashboard/laporan + paginasi `hasMore`; seluruh tampilan masih menunggu GRANT remote + uji nyata).
4. **Prioritas 4 (Verifikasi):** Pengujian menyeluruh dengan `flutter test`, `flutter analyze`, serta uji fungsional. **Status: SELESAI (test/analyze); uji fungsional nyata BELUM DIKERJAKAN.**

---

## 4. Status Pekerjaan
- [x] Audit awal & perbaikan FFI test (`WORKSPACE.md`, `05_PROJECT_PROGRESS_TRACKER.md`).
- [x] Perbaikan Autentikasi Supabase & Status Online/Offline Profil (termasuk logging inisialisasi).
- [x] Perbaikan paginasi `hasMore` pada `WorkshopMapService.searchWorkshops`.
- [x] Perbaikan swallow exception pada `OwnerDashboardScreen._loadData` dan `WorkshopReportsScreen._loadData` (tambah `_loadError` + error UI + retry + log).
- [x] Perbaikan `WorkshopPdfPreviewScreen._setOrientation` silent catch → SnackBar error.
- [x] Perbaikan swallow exception `ReportsScreen._loadData` dan `ServiceHistoryScreen._loadRecords` (error UI + log).
- [x] Verifikasi browser live: Chrome menampilkan shell Flutter lengkap (log `flutter run -d chrome --web-port 5781`: bootstrap bersih, `SPLASH: restoreSession start`, tanpa crash) dan emulator Android 17 terdeteksi (`flutter devices` → `emulator-5554`, Android 17). Catatan: interaksi klik manual & CRUD nyata masih menunggu GRANT remote (§5).
- [~] **Android Emulator ADB timeout tapi APK sukses di-build — install gagal**: `flutter run -d emulator-5554` (debug) → `√ Built build\app\outputs\flutter-apk\app-debug.apk` (`assembleDebug` 16.7s). Namun `adb shell am force-stop com.muhamadrafli.motocare` → `ProcessException: Process timed out`, lalu install (~850s) dibatalkan (`Error: ADB exited with exit code 1`, `Error launching application on sdk gphone64 x86 64`). Diagnostik: banyak zombie `adb.exe` di host; `adb kill-server` berhasil dan `emulator-5554` tetap `device`. Kemudian `adb uninstall` (Success) + `adb install -r` langsung → output pending (timeout 120s, di-background). Status: APK ter-build; instalasi **belum diverifikasi** (output install belum terbaca). Perlu: tunggu proses install lalu cek `pm list packages | grep motocare`; jika tetap gagal → reboot emulator lalu ulang. **Jangan** anggap emulator sukses tanpa bukti.
- [ ] Penanganan izin akses database / GRANT table-level (menunggu persetujuan).
- [ ] Pengujian fungsional fitur User dan Owner (belum dilakukan).

### Status fitur per area (hasil audit kode)
| Area | Status | Catatan |
|---|---|---|
| Registrasi | SEDANG DIKERJAKAN | Role publik selalu `user`, tidak ada `roles` dari klien (ISSUE-03) |
| Login | SELESAI (kode) | `invalid_credentials` dibedakan dari error lain |
| Profil | SELESAI (kode) | Sesi valid tetap Online meski `getProfile` gagal |
| Role Owner/User | SEDANG DIKERJAKAN | Role dari profil Supabase + workshop ownership; perlu uji dua akun setelah GRANT |
| Kendaraan Saya | SEDANG DIKERJAKAN | Online Supabase (tabel `motorcycles`) |
| Riwayat & Pengingat | SEDANG DIKERJAKAN | SQLite lokal; sync online belum terintegrasi penuh |
| Profil & Lokasi Bengkel | SEDANG DIKERJAKAN | Worker: `getOwnWorkshop` + `WorkshopFormScreen` |
| Cari Bengkel | SEDANG DIKERJAKAN | `searchWorkshops` + paginasi `hasMore` diperbaiki |
| Peta & GPS | SEDANG DIKERJAKAN | Default Jakarta (−6.2088, 106.8456); pesan GPS/gagal lokasi sudah informatif |
| Inventory Owner | SEDANG DIKERJAKAN | Error swallow diperbaiki di dashboard/laporan; listing online butuh GRANT |
| Booking | SEDANG DIKERJAKAN | `BookingRepository` (listForUser/listForWorkshop/updateStatus) siap |
| Chat | SEDANG DIKERJAKAN | `ChatScreen` + Realtime `messages`; perlu GRANT `conversations/messages` |
| Laporan Bengkel | SEDANG DIKERJAKAN | `_loadData` swallow diperbaiki; export PDF/Excel/Word belum terverifikasi runtime |

---

## 5. Bloker yang Membutuhkan Persetujuan
- **GRANT table-level** untuk role `authenticated` pada tabel utama (`workshops`, `profiles`, `motorcycles`, `service_requests`, `bookings`, `inventory_items`) — proposal SQL di `WORKSPACE.md` §12b (GRANT SELECT/INSERT/UPDATE/DELETE, bukan GRANT ALL, RLS tetap aktif). **Belum dieksekusi.**
- **Migrasi tambahan** (bookings proposed_date/previous_status, inventory_items CHECK stock/UNIQUE, stock_transactions composite FK, conversations service_request_id/booking_id, RPC record_stock_transaction & update_booking_status, trigger proteksi, RLS policy baru) — menunggu persetujuan.
- **Remote RLS/Trigger state** belum terverifikasi (MCP `execute_sql` diblokir).

---

## 6. Aturan Pengerjaan Claude Code
- Jangan menghapus database, migration, backup, atau data pengguna.
- Jangan menonaktifkan RLS atau menghapus test.
- Jangan menjalankan SQL, migration, GRANT, REVOKE, atau mengubah Supabase remote tanpa persetujuan.
- Jangan memasukkan secret atau password ke kode maupun dokumentasi.
- Jangan membuat release APK sebelum disetujui.
- Bedakan temuan yang sudah terbukti, dugaan, dan yang belum diperiksa.
- Jangan mengklaim fitur berhasil tanpa bukti pengujian.

---

## 7. Hasil Pengujian Terbaru
- `flutter test` → **352/352 lulus**, `All tests passed!`, exit 0. (Diperbarui setelah perubahan owner dashboard/laporan/pdf preview.)
- `flutter analyze` → 0 error, 0 warning (32 info pre-existing di `third_party/docx_template`, `lib/features/reports`, `lib/utils`).
- **Verifikasi browser live (Chrome)**: `flutter run -d chrome --web-port 5781` boot bersih — log `DEBUG main: databaseFactory (web/wasm)`, `supabase config loaded`, `step3 supabase done`, `step5 runApp done`, `SPLASH: restoreSession start` (tanpa session). MCP Chrome DevTools dapat membuka halaman `http://127.0.0.1:5781/` (shell Flutter lengkap, `bodyText` kosong karena canvas). Console errors hanya devtools-WS noise (`$dwdsSseHandler` ERR_CONNECTION_REFUSED). Screenshot MCP `Page.captureScreenshot` timeout — canvas tidak ter-render snapshot-able; perlu klik manual di Chrome untuk verifikasi UI visual.
- **Android Emulator**: `flutter devices` menemukan `emulator-5554` (Android 17, API 37, sdk gphone64 x86_64) — device tersedia. Interaksi UI + CRUD nyata menunggu GRANT remote (§5) dan klik manual.
- **ADB timeout Sandbox**: `flutter run -d emulator-5554` (debug) → APK sukses ter-build (`√ Built build\app\outputs\flutter-apk\app-debug.apk`, `assembleDebug` 16.7s), tapi `adb shell am force-stop com.muhamadrafli.motocare` → `ProcessException: Process timed out`, lalu install ~850s berakhir `Error: ADB exited with exit code 1` + `Error launching application on sdk gphone64 x86 64`. `adb install -r` langsung juga gagal dengan output kosong (`Error launching...` exit 1). Diagnostik host: banyak zombie `adb.exe`; `adb kill-server` + `adb start-server` berhasil membersihkan, tapi device tetap `emulator-5554` = device. Akhirnya `adb uninstall com.muhamadrafli.motocare` (`Success`) + `adb install -r app-debug.apk` → timeout 120s dan berjalan di background (output `Success` dari uninstall saja). Status: instalasi **belum terkonfirmasi selesai**; jangan klaim sukses sampai `pm list packages` menunjukkan `com.muhamadrafli.motocare`. Perlu reboot emulator bila install macet berulang.
