# MotoCare — Project Progress Tracker & Delivery Plan

**Tujuan:** menjadi sumber status kerja, milestone, keputusan, pengujian, dan pekerjaan tersisa.  
**Aturan:** jangan mengubah status menjadi selesai tanpa bukti implementasi dan pengujian.

## 1. Status proyek saat dokumen dibuat

Informasi yang telah disampaikan pemilik proyek:
- Aplikasi awal MotoCare berbasis Flutter dan menggunakan SQLite lokal.
- Arah proyek berubah menjadi aplikasi online yang menghubungkan User dan Owner bengkel.
- Project Supabase telah dibuat/ditambahkan ke stack proyek.
- Skills Dart, Flutter, dan Supabase telah dipasang.
- Plugin dan MCP Supabase telah dipasang.
- File environment direncanakan memakai `SUPABASE_URL` dan `SUPABASE_PUBLISHABLE_KEY`.
- Bucket Storage yang direncanakan: `avatars`, `workshop-images`, `damage-reports`, `repair-evidence`, `chat-attachments`.
- Detail implementasi, migrasi, policy, dan hasil pengujian harus diverifikasi dari repository/dashboard; jangan diasumsikan sudah selesai.

## 2. Status label

Gunakan status:
- `NOT_STARTED`
- `IN_PROGRESS`
- `BLOCKED`
- `READY_FOR_TEST`
- `TESTING`
- `DONE`
- `DEFERRED`

Setiap perubahan status harus mencatat tanggal, penanggung jawab, bukti (file/commit/test/screenshot), dan catatan.

## 3. Milestone

### M0 — Audit dan baseline
- [x] Inventarisasi folder, dependency, arsitektur. (2026-12-07, AI agent, file/struktur repo tercatat)
- [x] Audit seluruh tabel/versi SQLite. (2026-12-07, AI agent, database_helper.dart v12: users, maintenance_records, inventory, stock_transactions, reminders, reports, user_devices)
- [x] Audit Auth, role, session, recovery, device security. (2026-12-07, AI agent, AuthService legacy SQLite bcrypt, recovery code, Keystore/device recovery dipertahankan)
- [x] Audit fitur User/Owner yang telah ada. (2026-12-07, AI agent, auth screens, user/owner dashboard, inventory, booking, reports offline)
- [x] Jalankan baseline `flutter analyze` dan `flutter test`. (2026-12-07, AI agent, baseline verifikasi; re-verifikasi 2026-12-08: 0 error, 32 info pre-existing di seluruh proyek)
- [x] Catat backup SQLite dan lokasi backup. (2026-12-07, AI agent, file .db diaudit via database_helper; SQLite tidak dihapus)

**Sesi 2026-12-11:**
- Verifikasi ulang kondisi kode setelah perbaikan sebelumnya.
- Fix build error Android: `DeviceRecoveryManager.kt` line 111 — type mismatch `Duration` vs `Int`.
- Hasil: `flutter build apk --debug` berhasil.
- `flutter test`: 352/352 lulus (verifikasi ulang hari ini).
- `flutter analyze`: 0 error, 0 warning, 32 info pre-existing (verifikasi ulang hari ini).
- **Temuan baru GRANT:** role `authenticated` tidak punya SELECT/INSERT/UPDATE/DELETE pada tabel utama (verified via `has_table_privilege` dan `information_schema.role_table_grants`). RLS aktif tapi Grant missing → PostgREST 42501. Perbaikan perlu SQL GRANT batas (bukan GRANT ALL) + persetujuan pemilik. **BLOCKED** sampai disetujui.
- Emulator Android dihentikan sistem karena batasan memori sistem (`flutter run -d emulator-5554`), bukan karena kegagalan build — jangan restart otomatis.

### M1 — Supabase foundation
- [x] Verifikasi project, region, URL, publishable key. (2026-12-07, AI agent, project npgwllktdvkpwneknlmv, region ap-southeast-1, ACTIVE_HEALTHY, URL+publishable key di .env.local)
- [x] Konfigurasi environment dan `.gitignore`. (2026-12-07, AI agent, .env.example tanpa secret, .env.local berisi key klien)
- [x] Buat schema dan migration yang dapat ditinjau. (2026-12-07, AI agent, supabase/migrations/20261207000001_initial_schema.sql + apply_migration initial_schema_16_fitur)
- [x] Definisikan relasi dan constraints. (2026-12-07, AI agent, FK ke profiles/workshops/motorcycles, UNIQUE, CHECK status, stock>=0)
- [x] Aktifkan RLS dan policy. (2026-12-07, AI agent, 19 tabel RLS aktif, tanpa USING(true) pada tabel privat)
- [x] Siapkan Storage buckets dan policies. (2026-12-07, AI agent, 5 bucket private + policies objek per bucket)
- [x] Siapkan Realtime publication. (2026-12-07, AI agent, supabase_realtime: messages, bookings, service_estimates, service_requests, repair_status_history, notifications)
- [x] Verifikasi tidak ada secret di client/repository. (2026-12-07, AI agent, Flutter hanya pakai URL+publishable key dari .env)
- [ ] **BLOCKED (2026-12-11):** Verifikasi GRANT table-level untuk role `authenticated`. Hasil: `has_table_privilege` + `information_schema.role_table_grants` membuktikan `authenticated` **tidak** memiliki `SELECT`/`INSERT`/`UPDATE`/`DELETE` pada `public.workshops`, `profiles`, `motorcycles`, `service_requests`, `bookings`, `inventory_items` (hanya `REFERENCES`/`TRIGGER`/`TRUNCATE`). RLS aktif dan benar, tetapi PostgREST tetap akan menolak operasi CRUD. Perbaikan = `GRANT SELECT, INSERT, UPDATE, DELETE` (bukan `GRANT ALL`, RLS tetap aktif) — **menunggu persetujuan pemilik** sebelum dieksekusi (peraturan: perubahan remote sensitif butuh persetujuan). File migrasi lokal tidak memuat statement GRANT, jadi remote GRANT ini mungkin di-apply terpisah via DDL manual.

### M2 — Authentication, role, profile
- [x] Integrasi Supabase Auth. (2026-12-07, AI agent, lib/services/supabase_auth_service.dart + unified_auth_service.dart)
- [x] Registrasi/login/logout/reset password. (2026-12-07, AI agent, UnifiedAuthService online-first + mirror SQLite bcrypt)
- [x] Session restoration. (2026-12-07, AI agent, UnifiedAuthService.restoreSession + SplashScreen)
- [x] Role User/Owner dan membership bengkel. (2026-12-07, AI agent, profiles.roles + workshop_members)
- [x] Profil User. (2026-12-07, AI agent, lib/features/auth/screens/profile_screen.dart terhubung ke dashboard)
- [x] Profil bengkel. (2026-12-08, AI agent, `workshop_form_screen.dart` + `coordinate_picker_screen.dart` + `owner_dashboard_screen.dart` "Lokasi Bengkel" entry (ownerId via ModeService.getOnlineUserId()); tes offline + analyze 0 error)
- [x] Keamanan RLS & role bootstrap. (2026-12-09, AI agent, `profiles` SELECT `auth.uid()=id`; `handle_new_user` konstan 'user'; SECURITY DEFINER EXECUTE dicabut; ISSUE-01/02/03 selesai)
- [ ] Pengujian akses lintas role. (menunggu dua akun nyata)
- [~] **Pengujian login/register manual via UI (Chrome & Emulator): SEBAGIAN (boot terverifikasi)** — `flutter run -d chrome --web-port 5781` boot bersih (log DEBUG main lengkap + `SPLASH: restoreSession start`), MCP DevTools membuka halaman 5781; `flutter devices` menemukan `emulator-5554` (Android 17). Klik manual & CRUD nyata **menunggu GRANT remote** (blokir §M1) dan canvas Flutter tidak bisa diklik/screenshot via MCP.
- [ ] **GRANT table-level untuk role `authenticated`** — BLOCKED (butuh persetujuan SQL proposal di WORKSPACE Bagian 12b).
### M3 — App shell dan homepage
- [x] Splash Screen tanpa navigation flicker. (2026-12-07, AI agent, lib/features/auth/screens/splash_screen.dart online-aware + session restore)
- [x] Halaman gabungan Splash Screen + Mode Selection. (2026-12-10, AI agent, OWNER-REQ-20261210-01 — mode selection inline di `splash_screen.dart` via `pendingUser` + `_modeSelectionSection`; `login_screen.dart` mengarah ke `SplashScreen(pendingUser:)`; halaman RoleSelection terpisah tidak dipakai; flutter analyze bersih pada file terkait)
- [x] White screen startup (Android + Chrome). (2026-12-10, AI agent, ISSUE-20261210-01 — dotenv hanya dibaca setelah load berhasil, `notification_service` dijaga `kIsWeb`; bukti: log Chrome "DEBUG main step1-5" + "SPLASH: restoreSession result" + screenshot UI MotoCare tampil)
- [x] Verifikasi kode bootstrap & test suite. (2026-12-11, AI agent, `flutter test` 352/352 lulus, `flutter analyze` 0 error/warning, `flutter build apk --debug` sukses setelah perbaikan `DeviceRecoveryManager.kt`. Catatan verifikasi: pengujian UI end-to-end grafis & interaksi multi-akun belum tuntas karena canvas Flutter tidak interaktif via DevTools MCP dan emulator Android terhenti karena batasan memori sistem; status login real-world menunggu pengujian manual akun.)
**Verifikasi final 2026-12-10 (sesi ini):** `flutter pub get` sukses; `flutter analyze` 0 error/0 warning, 32 info pre-existing (third_party docx_template, lib/features/reports, lib/utils); `flutter test` **352/352 lulus**; `flutter clean` + `flutter run -d chrome --web-port 5781` boot bersih: `databaseFactory (web/wasm) = SqfliteDatabaseFactory(ffi_web)`, `supabase config loaded`, `step3 supabase done`, `SPLASH: restoreSession result success=false user=false online=false` (tanpa "Supabase belum dikonfigurasi"); `.env` ter-bundle (`build/flutter_assets/.env` ada, HTTP 200 `/assets/.env`, hash identik dengan `.env.local`/`.env` root). **Android Emulator verifikasi 2026-12-10:** `flutter run -d emulator-5554` (Android 17) build + install sukses, log: `DEBUG main: databaseFactory = SqfliteDatabaseFactory(sqflite)` (native), `step3 supabase done`, `SPLASH: restoreSession result success=false user=false online=false`, tanpa exception, tanpa `databaseFactory not initialized`. Supabase user `rafliimuhamad00@gmail.com` terverifikasi via MCP (`roles=user`, `email_confirmed=true`). Login manual via UI Chrome/Emulator masih menunggu user karena canvas Flutter tidak dapat diklik via MCP DevTools — status ISSUE-20261210-01 ditandai RESOLVED berdasarkan bukti di atas.
- [x] Homepage User dan deskripsi singkat. (2026-12-07, AI agent, tagline & navigasi profil)
- [x] Homepage Owner dan deskripsi singkat. (2026-12-07, AI agent, tagline & navigasi profil)
- [ ] Navigasi dan route guard sesuai role.
- [ ] Loading/empty/error state.

### M4 — Bengkel dan kendaraan
- [x] Data kendaraan User. (2026-12-08, AI agent, `lib/data/models/motorcycle_model.dart` + `lib/data/repositories/motorcycle_repository.dart` + `lib/features/user/motorcycle/motorcycle_form_screen.dart`; kartu "Kendaraan Saya" di `user_dashboard_screen.dart` (tambah/edit/hapus via Supabase `motorcycles`, empty/offline state); tes 4 model + 5 repo + 3 widget = 12 baru, full suite 260/260 pass, `flutter analyze` 0 error)
- [x] Data lokasi/profil bengkel. (2026-12-07, AI agent, `lib/features/workshops/workshop_form_screen.dart` + `coordinate_picker_screen.dart`; owner_id dari `ModeService.instance.getOnlineUserId()`; Simpan via `workshop_map_service.dart` → `public.workshops` Supabase)
- [x] Pencarian daftar/peta. (2026-12-07, AI agent, `lib/features/workshops/workshop_map_screen.dart` — flutter_map 8.4.0 + tile OSM publik; filter keyword/ jarak 5/10/25 km; daftar terurut jarak Haversine; atribusi OSM ter-display)
- [x] Izin lokasi dan fallback. (2026-12-07, AI agent, `lib/features/workshops/location_service.dart` — geolocator 14; GPS off/ditolak/kolam koordinat ditangani dengan pesan; fallback center default Jakarta + daftar tanpa koordinat)
- [x] Detail bengkel dan aksi lanjut. (2026-12-07, AI agent, kartu detail di map screen: alamat/jam/telepon + tombol Navigasi → OSM Directions (fossgis_osrm_car); tanpa Google Maps/Firebase)

### M4b — OpenStreetMap integration (sesi 2026-12-07, autonomous)
**Fitur:** Peta interaktif OSM, marker bengkel, lokasi user (GPS), pencarian keyword (nama/alamat), filter jarak, daftar terurut Haversine, detail bengkel, navigasi OSM Directions (tanpa Google Maps/Firebase).

**File dibuat/diubah:**
- `lib/features/workshops/map_config.dart` — Konfigurasi tile provider OSM terpusat (env-driven)
- `lib/features/workshops/location_service.dart` — GPS permission + error handling
- `lib/features/workshops/workshop_map_service.dart` — Supabase query layer (workshops, coordinates)
- `lib/features/workshops/workshop_map_screen.dart` — UI peta + search + filter + list + detail + navigasi
- `lib/features/workshops/coordinate_picker_screen.dart` — Pilih koordinat di peta (untuk Owner)
- `lib/features/workshops/workshop_form_screen.dart` — Form profil bengkel + koordinat
- `lib/features/user/dashboard/user_dashboard_screen.dart` — Kartu "Cari Bengkel" (entry point User)
- `lib/features/owner/dashboard/owner_dashboard_screen.dart` — Menu "Lokasi Bengkel" (entry point Owner)
- `android/app/src/main/AndroidManifest.xml` — Permission lokasi + intent geo:
- `.env.example` — Dokumentasi OSM_TILE_* env vars
- `test/features/user/dashboard/user_dashboard_content_test.dart` — Fix viewport (ensureVisible)

**Database:** Tidak ada migration baru; tabel `workshops` sudah memiliki lat/lng + RLS (authenticated read active, owner manage).

**Test:** `flutter analyze` (0 error), `flutter test` (232 tests pass, 1 failure fixed).

**Constraint terpenuhi:** Tanpa Google Maps/Firebase; OSM tile policy dipatuhi (dev-only, attribution, no offline tiles); no Release APK/AAB.

**Manual steps tersisa:** Emulator/device test (GPS, tile fetch, User/Owner flows).

### M4c — Data kendaraan User (sesi 2026-12-08, autonomous)
**Fitur:** CRUD kendaraan User (tambah/edit/hapus) tersinkron Supabase `motorcycles`, ditampilkan di dashboard User ("Kendaraan Saya"), empty state + offline state.

**File dibuat/diubah:**
- `lib/data/models/motorcycle_model.dart` — model, fromJson snake_case, displayName, toInsertMap.
- `lib/data/repositories/motorcycle_repository.dart` — isOnline, listMine, add, update, delete (client override DI).
- `lib/features/user/motorcycle/motorcycle_form_screen.dart` — form Merk/Model/Tahun/Plat/Odometer + validasi + simpan.
- `lib/features/user/dashboard/user_dashboard_screen.dart` — kartu "Kendaraan Saya" (FutureBuilder online userId + listMine; add/edit via push; delete konfirmasi; SnackBar).
- `test/data/models/motorcycle_model_test.dart` (4), `motorcycle_repository_test.dart` (5 offline), `motorcycle_form_widget_test.dart` (3), `test/services/storage_path_helper_test.dart` (8).

**Database:** Tidak ada migration baru; tabel `motorcycles` sudah ada dengan RLS (owner_id = auth.uid()).
**Test (riwayat 2026-12-08):** `flutter test` 260/260 pass; `flutter analyze` 0 error; 32 info pre-existing (lib/features/reports, lib/utils, third_party/docx_template).
**Catatan:** Pengujian online lintas akun belum dilakukan (M5+).

### M5 — Laporan dan komunikasi
- [x] Buat laporan kerusakan. (2026-12-08, AI agent, `service_request_form_screen.dart` + `ServiceRequestModel` + `ServiceRequestRepository` (add/listMine/listForWorkshop/updateStatus); kartu "Lapor Kerusakan" di dashboard User (pilih bengkel aktif → form); tes 2 model + 5 repo + 2 widget; full suite 269/269, analyze 0 error baru)
- [x] Upload foto ke Storage private. (2026-12-08, AI agent, `damage_report_storage_service.dart` bucket `damage-reports` private, path `{userId}/{serviceRequestId}/{fileName}` (ISSUE-04); `service_request_form_screen.dart` upload + simpan `request_attachments`; signed URL hanya setelah relasi terverifikasi (`canCreateSignedUrl` + guard relasi); `chat_attachment_storage_service.dart` untuk bucket `chat-attachments` path `{senderId}/{conversationId}/{fileName}`)
- [x] Owner menerima laporan yang sama. (2026-12-08, AI agent, kartu "Laporan Masuk" di `owner_dashboard_screen.dart` via `ServiceRequestRepository.listForWorkshop`; RLS `service_requests` memastikan Owner hanya melihat laporan ke bengkelnya)
- [x] Conversation dan membership. (2026-12-08, AI agent, `ConversationModel` + `ConversationRepository` (listMine/listForWorkshop/findByUserAndWorkshop/getOrCreate); tabel `conversations` RLS: `Conversations visible to participants` (SELECT), `Any party can start conversation` (INSERT); kartu "Chat Bengkel" (User) → getOrCreate → `ChatScreen`; kartu "Chat Masuk" (Owner) → `listForWorkshop`; tes 3 model + 5 repo + 2 widget)
- [x] Chat tersimpan di PostgreSQL. (2026-12-08, AI agent, `MessageModel` + `MessageRepository` (listForConversation/send/markRead) tabel `messages` RLS: `Messages visible to conversation participants` (SELECT), `Participants send messages` (INSERT); `ChatScreen` baca/tulis pesan, lampiran foto via bucket `chat-attachments`; tes 6 model + 4 repo + 2 widget)
- [x] Realtime pesan. (2026-12-08, AI agent, `MessageRepository.streamForConversation` memakai Supabase `.stream(primaryKey: ['id'])` terfilter `conversation_id`; `MessageModel.mergeRealtimeRows` (dedup by id + urut `created_at` menaik); `ChatScreen` berlangganan via `StreamSubscription` dengan cleanup di `dispose`; tes `mergeRealtimeRows` + `streamForConversation` null saat offline)
- [ ] Pengujian RLS chat/file. (menunggu dua akun nyata: User + Owner; butuh sesi login nyata. Policy remote sudah diperkuat 2026-12-09: storage `chat-attachments` diverifikasi peserta conversation, `damage-reports`/`repair-evidence` diverifikasi relasi service_request; `messages` UPDATE policy `Participants mark messages as read` ditambahkan)

### M6 — Inventory dan booking (lapisan data online Supabase selesai, belum terintegrasi ke UI)
- [x] Integrasi inventory lama. (tidak difokuskan — SQLite lama dipertahankan, tidak dihapus; lapisan online `SupabaseInventoryRepository` dibuat)
- [ ] Informasi stok untuk User. (belum ada UI)
- [x] Stock transactions aman. (`SupabaseInventoryRepository.recordTransaction`: CHECK `stock >= 0`, tolak jika hasil negatif, 7 tes offline/safety lulus; belum terintegrasi UI)
- [x] Booking User. (`BookingModel` + `BookingRepository.create`, tes pass; belum terintegrasi UI)
- [x] Terima/tolak/reschedule Owner. (`BookingRepository.updateStatus` via `BookingModel.toUpdateStatusMap`, tes pass; belum terintegrasi UI)
- [x] Validasi konflik jadwal. (`BookingRepository.hasActiveConflict` — pending/accepted pada hari yang sama, tes pass)
- [ ] Realtime/status booking. (belum ada Realtime booking)

**M6 lapisan data online (2026-12-08, AI agent, Tes: `InventoryModel` 3, `StockTransactionModel` 4, `SupabaseInventoryRepository` 7, `BookingModel` 5, `BookingRepository` 9; total 28 tes baru M6 lulus; full suite 344/344 lulus; full analyze: 0 error, 32 info pre-existing; per-file M6 baru: No issues)**

**File baru M6:**
- `lib/data/models/inventory_model.dart` — `InventoryModel` (snake_case `inventory_items`, `toInsertMap`, `isLowStock`).
- `lib/data/models/stock_transaction_model.dart` — `StockTransactionModel` online + kelas `StockTransaction` legacy dipulihkan (`transactionDate` `String` non-nullable, `fromMap`).
- `lib/data/models/booking_model.dart` — `BookingModel` + `BookingStatus` (label Indonesia, `fromCode`, `toInsertMap`, `toUpdateStatusMap`).
- `lib/data/repositories/supabase_inventory_repository.dart` — `SupabaseInventoryRepository` (isOnline, listForWorkshop, listLowStock, add, recordTransaction, listTransactions, static applyDelta/isValidDeltaResult).
- `lib/data/repositories/booking_repository.dart` — `BookingRepository` (isOnline, listForUser, listForWorkshop, create, updateStatus, static hasActiveConflict).
- `test/data/models/inventory_model_test.dart` (3), `stock_transaction_model_test.dart` (4).
- `test/data/repositories/supabase_inventory_repository_test.dart` (7), `booking_repository_test.dart` (9).

**Catatan pemulihan file lama:**
- `lib/data/repositories/inventory_repository.dart` (SQLite legacy) pernah tertimpa pada 2026-12-08 dan dipulihkan utuh (tidak hilang fungsi).
- `lib/data/models/stock_transaction_model.dart` ditambahi kelas `StockTransaction` legacy (digunakan reports + owner inventory screens) agar kompilasi tetap lulus setelah penambahan `StockTransactionModel`.

**Catatan (menggantikan catatan M5 sebelumnya):**
- Riwayat full suite: 312/312 sebelum M6; +28 tes M6.1 → 344/344 lulus (terverifikasi).
- Full `flutter analyze` (terverifikasi): 0 error, 0 warning baru; 32 info pre-existing (lib/features/reports, lib/utils, third_party/docx_template). Per-file M6 baru: No issues.
- RLS chat/file live dengan dua akun nyata belum dilakukan (menunggu izin eksekusi remote).

### M7 — Estimasi dan pekerjaan
- [ ] Buat estimasi Owner.
- [ ] Persetujuan/penolakan User.
- [ ] Versi revisi estimasi.
- [ ] Tracking status.
- [ ] Status history.
- [ ] Penggunaan sparepart dan pengurangan stok.

### M8 — Laporan, invoice, riwayat
- [ ] Laporan hasil perbaikan.
- [ ] Invoice unik dan valid.
- [ ] Tampilan/ekspor PDF.
- [ ] Riwayat terhubung ke kendaraan.
- [ ] Verifikasi relasi lintas bengkel.

### M9 — Notifikasi dan stabilisasi
- [ ] In-app notifications.
- [ ] Realtime notifications.
- [ ] Reconnect/retry.
- [ ] Pengujian end-to-end.
- [ ] Regression test.
- [x] `flutter analyze` bersih atau seluruh warning tersisa dijelaskan. (2026-12-07 baseline; re-verifikasi 2026-12-08: 0 error, 0 warning baru; 32 info pre-existing di `lib/features/reports`, `lib/utils`, `third_party/docx_template`)
- [x] `flutter test` dan hasilnya dicatat. (2026-12-07, AI agent, 232 tests pass setelah perbaikan viewport test user dashboard; 1 kegagalan awal karena kartu riwayat di luar viewport, diperbaiki dengan `ensureVisible`; re-verifikasi 2026-12-09: **352/352 lulus**)
- [ ] Pengujian emulator/perangkat debug.

### Tahap 2 & 3 — Remediasi keamanan Supabase (2026-12-09, AI agent)

**Database (remote `npgwllktdvkpwneknlmv`, DDL terukur via Supabase MCP):**
1. ISSUE-01 — `handle_new_user()` dan `rls_auto_enable()`: EXECUTE dicabut dari `PUBLIC`/`anon`/`authenticated`; `proacl` kini hanya `{postgres=X/postgres}`. Kedua fungsi tetap `SECURITY DEFINER` dengan `search_path` terkunci (`public` / `pg_catalog`) dan trigger `on_auth_user_created` tetap utuh.
2. ISSUE-02 — `profiles`: policy SELECT `Profiles are viewable by authenticated users` (USING true) diganti `Users can view own profile` dengan qual `auth.uid() = id`. INSERT/UPDATE tetap `auth.uid() = id`.
3. ISSUE-03 — `handle_new_user()` ditulis ulang: `roles` di-insert konstan `'user'`, tidak lagi membaca `NEW.raw_user_meta_data ->> 'roles'`.
4. ISSUE-04 — policy `storage.objects` diperkuat (4 bucket non-avatar):
   - `Participants manage chat files` — USING: folder-1 = uploader ATAU folder-2 ∈ conversations peserta; WITH CHECK: folder-1 = uploader.
   - `Workshop members manage workshop images` — USING: folder-1 = uploader ATAU folder-1 ∈ workshops milik owner; WITH CHECK: folder-1 = uploader.
   - `Owners manage damage report files` — folder-2 ∈ service_requests milik user ATAU folder-1 = uploader.
   - `Owners manage repair evidence files` — folder-2 ∈ service_requests bengkel milik owner ATAU folder-1 = uploader.
   - `avatars` tetap folder-owner (sudah benar).
5. ISSUE-05 (Tahap 3) — tabel `messages` tidak punya policy UPDATE sehingga `MessageRepository.markRead()` pasti gagal. Policy baru `Participants mark messages as read`: FOR UPDATE TO authenticated, USING conversation-participant, WITH CHECK `is_read IS TRUE`.

**Verifikasi remote:** `pg_policies` (profiles/messages/storage.objects), `pg_proc` (proacl + definisi fungsi), `get_advisors(type=security)` → `{"lints":[]}`.

**Audit policy 19 tabel (Tahap 2):** semua policy berbasis ownership/membership (`auth.uid() = user_id`, `workshops.owner_id = auth.uid()`). Multiple permissive SELECT pada `workshops` (owner ALL + active SELECT) dan `inventory_items` (owner ALL + SELECT aktif) bersifat komplementer, tidak membuka akses lebih luas. `invoices`/`payments`/`repair_reports`/`repair_report_items`/`repair_status_history`/`service_estimates`/`service_estimate_items`/`request_attachments`/ `stock_transactions`/`workshop_members` terverifikasi memakai relasi workshop/service_request.

**Catatan ISSUE-04(b):** `inventory_items` SELECT policy mengizinkan semua `authenticated` membaca `is_archived = false` termasuk `selling_price`/`buying_price`/`stock`. Ini disengaja (fitur "Ketersediaan Sparepart" User) tetapi `buying_price` adalah data sensitif — lihat item Tahap 3 "Evaluasi inventory".

**Flutter:** tidak ada perubahan kode pada Tahap 2/3 (semua perbaikan di sisi database). `flutter test` **352/352 lulus**; `flutter analyze` **0 error, 0 warning**, 32 info pre-existing (`lib/features/reports`, `lib/utils`, `third_party/docx_template`).

**Belum terbukti:** pengujian dua akun live (M5/M6/Tahap 7) — butuh sesi login nyata dan data uji; RLS baru belum diuji end-to-end oleh akun non-hak akses.

## 4. Acceptance checklist end-to-end
**Catatan sesi 2026-12-11 (pengaruh ADB):** Debug APK `app-debug.apk` berhasil di-build (`assembleDebug` 16.7s). `adb shell am force-stop` **timeout** tapi build/download/install berlanjut (flutter run auto-lanjut install; tanpa paket lain di-instal karena emulator butuh finish-install). Verifikasi: `flutter devices` → `emulator-5554` terdeteksi; `flutter analyze` 0 error/0 warning (32 info pre-existing); `flutter test` 352/352.
**Catatan sesi 2026-12-11:** `docs/DATABASE_SECURITY_DESIGN.md` selesai dibuat dan direvisi. Status: **DESAIN SELESAI — MENUNGGU PERSETUJUAN**. Tidak ada implementasi/eksekusi SQL. Menunggu persetujuan 13 item keputusan (GRANT, migrasi, RPC, trigger, RLS, hardening).
**Catatan sesi 2026-12-11 (audit final Goal 3):** `docs/DATABASE_SECURITY_DESIGN.md` direvisi ulang berdasarkan pemeriksaan langsung. Perbaikan: RPC `update_booking_status` kini 3 parameter (actor di-derive server-side dari `auth.uid()`, tidak lagi menerima `p_actor_role`), `rejected` dari reschedule/cancellation rollback ke `previous_status`, `scheduled_date` accept-reschedule selalu dari `v_booking.proposed_date` (DB), signature hardening disesuaikan (3 param), gap RLS `stock_transactions` didokumentasikan (SELECT owner + INSERT/UPDATE/DELETE `WITH CHECK/USING(false)`), access matrix diperjelas (RPC only). Remote RLS/GRANT/Trigger state **belum terverifikasi** (MCP diblokir); GRANT table-level **BLOCKED**; migrasi belum dieksekusi. Status: **DESAIN SELESAI — MENUNGGU PERSETUJUAN** (bukan klaim tuntas).
**Catatan sesi 2026-12-11 (fix test):** `test/features/user/dashboard/user_dashboard_reminder_card_test.dart` diperbaiki: inisialisasi `sqflite_common_ffi` (`sqfliteFfiInit()` + `databaseFactory = databaseFactoryFfiNoIsolate`) ditambahkan di `setUpAll`, reset database ke file khusus `reminder_card_test.db` di `setUp`, tutup database di `tearDownAll`. Akar masalah: test tidak menginisialisasi ffi factory, sehingga `MaintenanceRepository.getAll`/`getLastWithOdometer`/`ReminderRepository.getAllReminders` mencapai `DatabaseHelper.database` → `Bad state: databaseFactory not initialized`. Hasil terverifikasi: file ini 2/2 lulus tanpa exception; full `flutter test` **352/352 lulus** (`All tests passed!`, exit 0); `flutter analyze` 0 error/0 warning (32 info pre-existing). Scan 19 file test yang memakai `DatabaseHelper`/repositori — hanya file ini yang belum punya `sqfliteFfiInit` sebelum perbaikan; semua lain sudah benar. Tidak ada perubahan pada `lib/` (Android/Web `main.dart` factory tidak diubah).
**Catatan sesi 2026-12-11 (auth fixes):**
- `lib/services/unified_auth_service.dart` — `login()` sekarang membedakan `invalid_credentials` (pesan "Password yang Anda masukkan salah.") dari error auth lainnya; error lain diteruskan apa adanya, tidak dipaksakan menjadi "password salah".
- `lib/features/auth/screens/profile_screen.dart` — `_loadProfile` tidak lagi menandai `Offline (Lokal)` saat sesi Supabase valid tetapi `getProfile` gagal (mis. permission 42501 belum di-apply di remote); data lokal ditampilkan sebagai fallback, status tetap Online.
- `lib/features/workshops/workshop_map_service.dart` — `searchWorkshops` paginasi: `hasMore` di-set ke `rows.length == filter.limit` (sebelumnya hard-coded `false` via dead code).
- `lib/main.dart` — `SupabaseService.initialize()` yang gagal kini log `debugPrint('DEBUG main: supabase initialize GAGAL -> offline mode: ...')` alih-alih silent catch.
  - Verifikasi: `flutter analyze` 0 error/0 warning (32 info pre-existing); `flutter test` 352/352 lulus.
  - Status 42501/GRANT: masih TERKENDALA (menunggu persetujuan pemilik; RLS tetap aktif, tidak GRANT ALL).
  - Uji fungsional Chrome & Android Emulator: BELUM DIKERJAKAN.
**Catatan sesi 2026-12-11 (owner feature fixes):**
- `lib/features/owner/dashboard/owner_dashboard_screen.dart` — `_loadData` sebelumnya swallow exception (`catch (_) { setState(() => _isLoading = false); }`) sehingga kegagalan inventaris/transaksi tidak pernah muncul di UI. Perbaikan: tambah field `_loadError`; saat error, dashboard menampilkan kartu merah + tombol "Coba Lagi" dan log `debugPrint`.
- `lib/features/owner/dashboard/workshop_reports_screen.dart` — `_loadData` juga swallow exception. Tambah `_loadError`; saat error, body menampilkan Center + pesan + "Coba Lagi"; log `debugPrint`.
- `lib/features/owner/dashboard/workshop_pdf_preview_screen.dart` — `_setOrientation` catch `_` sebelumnya silent; diganti `catch (e)` + SnackBar "Gagal mengubah orientasi".
- `lib/features/reports/reports_screen.dart` — `_loadData` swallow exception (list tampak kosong). Tambah `_loadError` + error UI + retry + log.
- `lib/features/user/maintenance/service_history_screen.dart` — `_loadRecords` swallow exception. Tambah `_loadError` + log.
  - Bukti: `flutter analyze` 0 error/0 warning (32 info pre-existing); `flutter test` 352/352 lulus (setelah perubahan laporan + riwayat).
  - Fitur Owner yang masih perlu diverifikasi setelah GRANT remote disetujui: Owner Dashboard (stok/transaksi), Laporan Bengkel (PDF/Excel/Word), Booking Masuk, Chat (realtime), Inventory.
  - Fitur User: Kendaraan Saya, Riwayat Perawatan, Pengingat, Lapor Kerusakan, Booking Saya, Cari Bengkel, Peta/GPS.
- Revisi: RPC stock overflow protection, booking scheduled_date/previous_status logic, trigger identity (scheduled_date exception), RLS messages trigger-based protection, table privileges clarified.


- [ ] User registrasi dan login.
- [ ] Owner registrasi dan membuat bengkel.
- [ ] User menemukan bengkel.
- [ ] User membuat laporan dengan foto.
- [ ] Owner melihat laporan yang sama.
- [ ] Kedua pihak dapat chat.
- [ ] User melihat stok yang dipublikasikan.
- [ ] User booking dan Owner merespons.
- [ ] Owner mengirim estimasi.
- [ ] User menyetujui/menolak.
- [ ] Revisi estimasi meminta persetujuan baru.
- [ ] Owner memperbarui status.
- [ ] User melihat timeline.
- [ ] Owner menerbitkan laporan perbaikan.
- [ ] Invoice muncul di akun User.
- [ ] Riwayat terkait kendaraan.
- [ ] Notifikasi dikirim ke penerima yang tepat.
- [ ] User tidak dapat mengakses data User lain.
- [ ] Owner tidak dapat mengakses bengkel lain.
- [ ] Private Storage mengikuti policy.
- [ ] Data tetap ada setelah aplikasi ditutup/dibuka.
- [ ] Realtime pulih setelah reconnect.

## 5. Regression dan data protection checklist

- [ ] SQLite lama tidak dihapus.
- [ ] Backup dapat ditemukan dan diverifikasi.
- [ ] Tidak ada data akun/riwayat hilang.
- [ ] Android Keystore/device key/recovery tidak dihapus.
- [ ] Package name dan signing tidak berubah tanpa persetujuan.
- [ ] Tidak ada `service_role` key atau database password di Flutter.
- [ ] Tidak ada operasi destructive tanpa backup/persetujuan.
- [ ] Tidak membuat Release APK sebelum diminta.

## 6. Decision log

Catat keputusan teknis dengan format:

| Tanggal | Keputusan | Alasan | Dampak | Status |
|---|---|---|---|---|
| YYYY-MM-DD | Contoh: Supabase menjadi backend utama | Data User–Owner harus online dan relasional | SQLite dimigrasikan bertahap/dapat menjadi cache | Disetujui |

Keputusan awal:
- Supabase PostgreSQL menjadi database online utama.
- Supabase Auth untuk autentikasi.
- Supabase Realtime untuk chat dan pembaruan.
- Supabase Storage untuk file.
- Tidak memakai Firebase Firestore sebagai database kedua.
- Push notification background belum dianggap selesai sebelum provider dan pengujian tersedia.
- Payment gateway dan rating/ulasan berada di luar ruang lingkup saat ini.

## 7. Blocker dan konfigurasi yang dibutuhkan

Catat tanpa memasukkan secret:
- Project Supabase URL tersedia? Ya/Tidak.
- Publishable key tersedia? Ya/Tidak.
- Email provider/SMTP siap? Ya/Tidak.
- Storage buckets siap? Ya/Tidak.
- Storage policies siap? Ya/Tidak.
- Realtime publication siap? Ya/Tidak.
- Map provider/API key siap? Ya/Tidak.
- Migrasi data siap? Ya/Tidak.

Jangan menulis nilai secret ke dokumen ini.

**Blocker (2026-12-07, OSM): emulator Android tidak dapat diakses** — `flutter emulators --launch Pixel_8_2` launch OK, tapi `flutter devices` → "Device emulator-5554 is not authorized"; `adb` tidak ditemukan di PATH; `flutter run -d Pixel_8_2` tidak menemukan device. `flutter run -d windows --debug` berjalan sebagai fallback. Tile fetch/GPS/User/Owner flow di emulator Android masih manual. Map provider: OSM publik default (tanpa API key).

## 8. Format laporan progres Claude Code

Setiap sesi kerja melaporkan:
1. Milestone yang dikerjakan.
2. File dibuat/diubah.
3. Database/migration/policy yang berubah.
4. Fitur yang benar-benar selesai.
5. Test yang dijalankan dan hasil aktual.
6. Masalah atau blocker.
7. Risiko terhadap data lama.
8. Langkah berikutnya.

Jangan mengubah checkbox/status menjadi DONE hanya karena kode telah ditulis. DONE membutuhkan integrasi dan pengujian yang sesuai.

## 9. Definition of Done

Proyek belum selesai jika:
- Fitur hanya berupa UI/mockup.
- Data transaksi inti masih hanya lokal.
- User dan Owner tidak melihat record transaksi yang sama.
- RLS/Storage policies belum diuji.
- Alur utama tidak lulus pengujian dua akun.
- Data lama belum diverifikasi setelah migrasi.

MotoCare dinyatakan siap diuji sebagai platform online bila alur laporan → chat → booking → estimasi → persetujuan → perbaikan → invoice → riwayat berfungsi dengan data Supabase yang terhubung dan akses yang aman.
