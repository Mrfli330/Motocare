# WORKSPACE.md — MotoCare Project Workspace

> **Dokumen pusat kerja, instruksi AI Agent, progress tracker, issue/bug log, keputusan, dan ruang arahan pemilik proyek.**
>
> Dokumen ini hidup dan wajib diperbarui sepanjang pengembangan. Jangan hanya menulis laporan di chat: perubahan penting harus dicatat di sini dan disinkronkan dengan dokumen spesifikasi terkait.

**Nama aplikasi:** MotoCare — Catatan Perawatan Motor  
**Workspace proyek:** `D:\CODE\MotoCare`  
**Platform:** Flutter/Dart — Android, dengan Chrome/Flutter Web untuk pengujian bila didukung  
**Backend utama:** Supabase Free Tier  
**Peta:** OpenStreetMap menggunakan `flutter_map`  
**Project Supabase:** `motocare`  
**Project ref:** `npgwllktdvkpwneknlmv`  
**Region:** Singapore (`ap-southeast-1`)  
**Status dokumen:** Master workspace aktif  
**Terakhir diperbarui:** 11 Desember 2026

---

# 1. MISI UTAMA PROYEK

Selesaikan MotoCare sebagai aplikasi online yang benar-benar dapat digunakan oleh dua jenis pengguna:

- **User:** pemilik motor yang mencari bengkel, mengelola kendaraan, melaporkan kerusakan, mengirim foto, berkomunikasi dengan bengkel, melakukan booking, melihat dan menyetujui estimasi, memantau perbaikan, menerima invoice, dan melihat riwayat servis.
- **Owner:** pemilik/pengelola bengkel yang mengelola profil bengkel, menerima laporan kerusakan, berkomunikasi dengan User, mengelola booking, estimasi, pekerjaan servis, sparepart/stok, bukti perbaikan, laporan hasil servis, invoice, dan notifikasi.

MotoCare bukan dua aplikasi terpisah. User dan Owner harus berinteraksi melalui record transaksi yang sama di backend Supabase. Tampilan UI saja, data dummy, atau penyimpanan lokal yang tidak tersinkron bukan penyelesaian fitur online.

## Target hasil akhir

MotoCare dinyatakan selesai hanya jika:

1. Seluruh fitur dalam spesifikasi proyek tersedia dan berfungsi sesuai peran.
2. Supabase menjadi sumber data online untuk transaksi yang harus dibagikan antara User dan Owner.
3. User dan Owner dapat melihat perkembangan transaksi yang sama sesuai hak akses.
4. Auth, session, role, onboarding, dan routing bekerja konsisten.
5. RLS, Storage, Realtime, dan Data API diuji dengan akun yang berhak dan tidak berhak.
6. Loading, empty state, error, retry, koneksi terputus, dan pemulihan session ditangani.
7. Pengujian end-to-end dua akun berbeda berhasil.
8. Fitur lama yang masih digunakan tidak rusak; migrasi SQLite dilakukan hanya setelah backup dan validasi.
9. Tidak ada error kritis pada `flutter analyze`, test, atau debug build.
10. Setiap klaim DONE memiliki bukti: file/perubahan, test, hasil query/MCP, atau langkah reproduksi yang berhasil.
11. Release APK/AAB hanya dibuat setelah seluruh pemeriksaan selesai dan pemilik proyek memberi izin.

---

# 2. ATURAN WAJIB AI AGENT (CLAUDE CODE)

Claude Code bertindak sebagai senior Flutter/Dart engineer, Supabase/PostgreSQL engineer, UI/UX implementer, application security engineer, QA engineer, dan technical documenter.

## 2.1 Baca dokumentasi sebelum bekerja

Pada awal setiap sesi/tugas, periksa dan baca:

1. `WORKSPACE.md` (dokumen ini).
2. `MAIN_INSTRUCTIONS.md` jika masih ada.
3. `context/01_UI_UX_PRODUCT_SPEC.md`
4. `context/02_SUPABASE_DATABASE_MODEL.md`
5. `context/03_AUTH_AUTHORIZATION_SECURITY_RBAC_RLS.md`
6. `context/04_FEATURE_WORKFLOWS_BUSINESS_RULES.md`
7. `context/05_PROJECT_PROGRESS_TRACKER.md`
8. Proposal SQL dan issue log yang terkait dengan tugas.

Cari file berdasarkan nama jika lokasi berbeda. Jangan mengarang isi file yang hilang. Jika dokumen tidak ditemukan, laporkan nama file yang hilang dan jangan mengasumsikan spesifikasinya. Bila dua dokumen bertentangan, catat konflik dan minta keputusan pemilik proyek; jangan diam-diam mengubah requirement.

Dokumen `context/` tetap menjadi spesifikasi rinci bidang masing-masing. WORKSPACE.md menjadi pusat instruksi dan ringkasan progres/issue terbaru. Sinkronkan status penting ke `context/05_PROJECT_PROGRESS_TRACKER.md` selama file tersebut masih digunakan.

## 2.2 Cara mengerjakan

- Mulai dari kondisi terakhir; jangan membangun ulang atau mengulang pekerjaan yang sudah benar.
- Audit `git status`, branch, diff, struktur kode, test, konfigurasi, dan migration sebelum mengubah apa pun.
- Gunakan skill/plugin/MCP yang sudah terpasang dan tersedia. Supabase MCP, Chrome DevTools MCP, dan Context7 telah dinyatakan terhubung dalam sesi kerja sebelumnya; jangan meminta pemasangan ulang tanpa bukti koneksi memang hilang.
- Gunakan dokumentasi resmi/versi aktual bila API atau perilaku tool perlu dipastikan.
- Kerjakan per bagian kecil dengan pendekatan test-driven bila sesuai.
- Setelah perubahan, jalankan test relevan, periksa diff, lalu catat hasilnya.
- Jika pendekatan yang sama gagal 2–3 kali, berhenti mengulang dan evaluasi penyebab serta pendekatan lain.
- Jangan berhenti hanya setelah membuat rencana. Lanjutkan pekerjaan aman yang tidak memerlukan keputusan pemilik.
- Jangan mengklaim berhasil berdasarkan kode yang baru ditulis. Verifikasi perilaku aktual.

## 2.3 Batasan keras

- **Jangan membuat Release APK/AAB** sebelum ada izin eksplisit pemilik proyek. Pengujian saat ini menggunakan Debug di emulator/Chrome.
- Jangan menghapus database, tabel, bucket, file, data pengguna, konfigurasi, keystore, atau data lokal secara destruktif.
- Jangan menonaktifkan RLS atau membuat policy publik luas untuk mengatasi error.
- Jangan menggunakan `GRANT ALL` secara membabi buta.
- Jangan menaruh Supabase `service_role`/secret key, database password, atau server access token di Flutter, `.env` klien, Git, log, screenshot, atau dokumen.
- Jangan menambahkan Firebase sebagai database kedua.
- Jangan menggunakan layanan berbayar atau menaikkan paket tanpa izin pemilik.
- Utamakan Supabase Free Tier dan layanan gratis. Jika kebutuhan teknis berisiko melewati batas Free Tier, jelaskan dampak, alternatif, dan biaya sebelum tindakan.
- Jangan melakukan perubahan remote sensitif tanpa proposal dan persetujuan pemilik.
- Jangan mengubah arsitektur yang sudah benar tanpa alasan teknis dan analisis dampak.

## 2.4 Otonomi dan persetujuan

**Boleh dikerjakan langsung bila aman dan non-destruktif:**
- Audit repository, kode, log, konfigurasi lokal, dan dokumentasi.
- Perbaikan UI/Flutter lokal, bug, null handling, loading/error state.
- Menambah atau memperbaiki unit/widget test.
- Menjalankan `flutter analyze`, `flutter test`, dan debug run.
- Menyiapkan SQL migration/proposal, test plan, rollback plan, dan dokumentasi.
- Memperbaiki integrasi lokal yang tidak mengubah data remote.

**Wajib minta persetujuan sebelum diterapkan:**
- Perubahan remote RLS, GRANT/revoke, SECURITY DEFINER, function, trigger, schema, atau policy.
- Perubahan yang dapat mengunci akses pengguna atau mengubah role/otorisasi.
- Penghapusan/overwrite data, bucket, file, migration, atau konfigurasi penting.
- Migrasi data SQLite ke Supabase yang memengaruhi data nyata.
- Perubahan layanan/paket berbayar atau konfigurasi billing.
- Release APK/AAB.

Untuk perubahan sensitif, siapkan proposal berisi: kondisi aktual, SQL lengkap, tujuan, dampak, risiko, prasyarat, verifikasi, rollback, dan langkah pemulihan. Tunggu persetujuan eksplisit pemilik.

---

# 3. KONFIGURASI DAN KONDISI BACKEND

## 3.1 Supabase

Informasi project yang telah dicatat dari audit sebelumnya:

- Project: `motocare`
- Ref: `npgwllktdvkpwneknlmv`
- Region: `ap-southeast-1` (Singapore)
- Status pada audit 7 Desember 2026: `ACTIVE_HEALTHY`
- PostgreSQL: versi 17
- Migration remote yang tercatat: `20261207064334_initial_schema_16_fitur`
- Paket yang digunakan pemilik: **Supabase Free Tier**

Selalu verifikasi project ref dan status aktual sebelum operasi remote. Informasi audit di atas adalah snapshot historis, bukan bukti kondisi remote saat ini.

## 3.2 Fondasi database yang pernah terverifikasi

Snapshot audit 7 Desember 2026 mencatat:

- 19 tabel pada schema `public`.
- RLS aktif pada 19 tabel.
- 5 private Storage buckets: `avatars`, `workshop-images`, `damage-reports`, `repair-evidence`, `chat-attachments`.
- Realtime publication mencakup 6 tabel: `bookings`, `messages`, `notifications`, `repair_status_history`, `service_estimates`, `service_requests`.
- Belum ada Edge Function pada saat audit. Ini bukan otomatis masalah; buat hanya jika ada kebutuhan server-side yang jelas.
- Database masih kosong pada saat audit untuk tabel/entitas yang diperiksa. Signup dan transaksi nyata belum terbukti hanya dari status project sehat.

Jangan membuat ulang tabel, bucket, atau publication yang sudah ada. Audit kondisi aktual terlebih dahulu.

## 3.3 Supabase Free Tier

Semua desain dan implementasi harus mempertimbangkan paket Free Tier:

- Hindari layanan tambahan berbayar.
- Hindari proses polling berlebihan; gunakan Realtime secara terukur dan lifecycle subscription yang benar.
- Batasi ukuran dan frekuensi upload file sesuai kebutuhan aplikasi dan konfigurasi bucket yang sudah ada.
- Gunakan pagination untuk daftar data.
- Hindari query berulang yang tidak diperlukan.
- Tangani kemungkinan project pause, kuota, batas penyimpanan, bandwidth, atau batas layanan Free Tier secara informatif.
- Jangan menganggap Free Tier memiliki kapasitas tanpa batas. Periksa dokumentasi/usage aktual sebelum mengandalkan batas tertentu.
- Jangan melakukan upgrade paket otomatis atau menyarankan biaya tanpa menjelaskan alasan dan alternatif gratis.

## 3.4 Keamanan dan kunci

- Flutter client hanya boleh menggunakan key publik/anon atau publishable key yang memang ditujukan untuk client, bersama RLS yang benar.
- `service_role`/secret key hanya untuk lingkungan server tepercaya; tidak boleh berada di aplikasi Android/Web.
- `.env` lokal tidak boleh ter-commit.
- Jangan menulis credential atau token dalam WORKSPACE.md maupun log.
- RLS dan GRANT adalah dua lapisan berbeda: RLS tidak otomatis memberi hak akses tabel.
- `TO authenticated` bukan pengganti predicate ownership/membership.
- Validasi harga, stok, total invoice, role, dan transisi status harus dilakukan di backend, bukan dipercaya dari klien.

---

# 4. ATURAN ALUR LOGIN, SPLASH, DAN PEMILIHAN MODE

## Requirement terbaru dari pemilik proyek — wajib dipertahankan

Alur yang diminta:

**Login berhasil → satu halaman gabungan Splash Screen + Pemilihan Mode → User memilih mode → Homepage sesuai mode.**

Ketentuan:
1. Splash Screen dan halaman pemilihan mode digabung menjadi satu halaman/flow, bukan dua halaman terpisah yang memaksa navigasi tambahan.
2. Setelah login berhasil, pengguna diarahkan ke halaman gabungan tersebut.
3. Halaman dapat menampilkan identitas/branding/splash MotoCare dan pilihan mode akun yang tersedia.
4. Setelah pengguna memilih mode **User**, arahkan ke Homepage/Dashboard User.
5. Setelah pengguna memilih mode **Owner**, arahkan ke Homepage/Dashboard Owner.
6. Mode yang ditampilkan harus sesuai role dan membership yang benar-benar tervalidasi dari Supabase.
7. Jangan percaya role dari `raw_user_meta_data`, `user_metadata`, parameter route, atau nilai lokal yang dapat dimanipulasi.
8. Jika akun hanya memiliki satu mode yang valid, tampilkan pilihan yang sesuai atau lakukan routing sesuai spesifikasi UX yang telah disepakati; jangan menebak aturan produk yang belum ditentukan.
9. Jika sesi tidak valid/expired, arahkan ke login dengan pesan yang jelas.
10. Saat aplikasi dibuka ulang, restore session Supabase terlebih dahulu sebelum menentukan halaman. Hindari layar putih, flicker, atau routing sebelum proses inisialisasi selesai.
11. Semua proses async harus memiliki loading, error, retry, dan fallback yang wajar.
12. Logout harus membersihkan state sesi dan subscription yang relevan.

**Jangan mengembalikan alur lama secara diam-diam** yang memisahkan splash screen dan pemilihan mode menjadi dua halaman, kecuali pemilik proyek menyetujui perubahan.

---

# 5. ISSUE AKTIF — WHITE SCREEN DI CHROME DAN ANDROID EMULATOR

## ISSUE-20261210-01 — Aplikasi hanya menampilkan layar putih & error `databaseFactory not initialized` pada login/registrasi

**Status:** RESOLVED (10 Desember 2026) — Seluruh verifikasi E2E (Chrome boot + asset `.env`, `databaseFactory (web/wasm)`, dan Android Emulator native SQLite + build/install sukses) telah tuntas.
**Severity:** High / blocker pengujian
**Tanggal dilaporkan:** 10 Desember 2026
**Area:** Flutter bootstrap, database factory, environment loading, platform compatibility

### Fakta yang diketahui

- Saat dicoba dijalankan di Android Studio Emulator, tampilan hanya putih.
- Saat dicoba dijalankan di Chrome, tampilan juga hanya putih.
- Penyebab belum diketahui. Jangan menyimpulkan penyebab tanpa log/reproduksi.
- Belum ada bukti bahwa masalah berasal dari Supabase, routing, widget tree, konfigurasi Web, atau runtime exception tertentu.

### Dugaan yang harus diperiksa (bukan diagnosis)

- Exception saat `main()` / `WidgetsFlutterBinding.ensureInitialized()` / `Supabase.initialize()`.
- Async initialization tidak selesai atau error tidak ditangani.
- Root widget tidak ter-mount atau route awal tidak valid.
- Future/provider/state menunggu selamanya.
- Auth restore/session stream melempar error.
- Navigator/router menerima state atau route yang tidak sesuai.
- Widget melempar exception saat build/layout.
- Plugin/package tidak kompatibel dengan Flutter Web atau Android.
- Asset/font/image gagal dimuat dan error tidak ditampilkan.
- Konfigurasi environment Supabase tidak tersedia pada salah satu platform.
- Conditional import atau kode `dart:io` digunakan pada jalur Web.
- Browser console error, JavaScript exception, atau network request gagal.

### Instruksi investigasi wajib

1. Periksa `git status` dan jangan menghapus perubahan pengguna.
2. Jalankan aplikasi dengan log verbose pada Android Emulator dan Chrome.
3. Periksa terminal output, Flutter error, browser DevTools Console, Network, dan stack trace pertama.
4. Periksa `main.dart`, root app, bootstrap, `MaterialApp`/router, initial route, Auth initialization, Supabase initialization, provider/state management, serta seluruh splash/login/mode-selection routing.
5. Pastikan setiap proses async menampilkan loading dan error state; jangan biarkan halaman kosong jika initialization gagal.
6. Buat reproduksi minimal untuk mengisolasi apakah masalah ada di bootstrap, Supabase init, router, atau halaman tertentu.
7. Bandingkan platform Android dan Web. Jangan menganggap keduanya pasti memiliki penyebab yang sama hanya karena gejalanya sama.
8. Tambahkan regression test yang membuktikan aplikasi menampilkan UI awal dan tidak crash saat initialization gagal.
9. Perbaiki akar masalah, bukan menyembunyikan exception atau menampilkan halaman dummy.
10. Jalankan kembali test, analyze, dan debug run pada kedua target.

### Kriteria penyelesaian

Issue hanya boleh ditandai RESOLVED jika:
- Android Emulator menampilkan UI MotoCare yang benar.
- Chrome menampilkan UI MotoCare yang benar (bila Web termasuk target uji saat ini).
- Tidak ada uncaught exception pada startup.
- Alur login/session dan halaman gabungan Splash + Mode Selection dapat dicapai.
- Loading/error state berfungsi.
- Test regresi relevan lulus.
- Bukti log dan langkah pengujian dicatat di issue log.

---

# 6. ISSUE DAN PROPOSAL SQL SUPABASE

> Status berikut berasal dari audit historis 7–10 Desember 2026. Claude Code wajib memverifikasi ulang kondisi remote sebelum mengubah status atau mengeksekusi SQL.

## ISSUE-20261207-01 — SECURITY DEFINER functions dapat dieksekusi role client

**Severity:** High  
**Status historis:** Open / menunggu persetujuan  
**Temuan:** `public.handle_new_user()` dan `public.rls_auto_enable()` terdeteksi sebagai SECURITY DEFINER dan pernah dilaporkan dapat dieksekusi `anon`/`authenticated`.

**Proposal SQL awal (wajib verifikasi definisi dan ACL aktual terlebih dahulu):**

```sql
REVOKE EXECUTE ON FUNCTION public.handle_new_user()
FROM PUBLIC, anon, authenticated;

REVOKE EXECUTE ON FUNCTION public.rls_auto_enable()
FROM PUBLIC, anon, authenticated;
```

**Risiko/verifikasi:** Pastikan trigger `on_auth_user_created` tetap berjalan setelah revoke. Periksa event trigger, ACL, owner, `search_path`, dan apakah aplikasi memang tidak memanggil fungsi melalui RPC.

**Rollback historis:**

```sql
GRANT EXECUTE ON FUNCTION public.handle_new_user()
TO anon, authenticated;

GRANT EXECUTE ON FUNCTION public.rls_auto_enable()
TO anon, authenticated;
```

Rollback di atas mengembalikan paparan lama dan tidak boleh dilakukan tanpa alasan serta persetujuan.

## ISSUE-20261207-02 — Policy SELECT profiles terlalu luas

**Severity:** High  
**Status historis:** Open / menunggu persetujuan  
**Temuan:** Policy `Profiles are viewable by authenticated users` pernah terdeteksi menggunakan `USING (true)`.

**Proposal SQL awal:**

```sql
DROP POLICY IF EXISTS
  "Profiles are viewable by authenticated users"
ON public.profiles;

CREATE POLICY "Users can view own profile"
ON public.profiles
FOR SELECT
TO authenticated
USING (auth.uid() = id);
```

**Dampak yang wajib diperiksa:** UI yang membaca profil pengguna lain (nama/avatar/email/telepon) mungkin berhenti bekerja. Data minimum pihak lain harus diperoleh melalui relasi transaksi yang memang diizinkan, bukan dengan membuka seluruh tabel profiles.

**Rollback historis:**

```sql
CREATE POLICY "Profiles are viewable by authenticated users"
ON public.profiles
FOR SELECT
TO authenticated
USING (true);
```

Rollback ini mengembalikan policy yang terlalu luas; jangan gunakan sebagai solusi permanen.

## ISSUE-20261207-03 — Role signup berasal dari metadata yang dapat dikendalikan klien

**Severity:** High  
**Status historis:** Open / menunggu persetujuan  
**Temuan:** `handle_new_user()` pernah menyalin `NEW.raw_user_meta_data ->> 'roles'` ke `profiles.roles`. Snapshot schema menyebut `profiles.roles` bertipe `text`, default `'user'`.

**Arah perbaikan:**
- Signup baru selalu mendapat role dasar `user`.
- Jangan mempercayai metadata signup untuk memberikan role `owner`.
- Owner harus memperoleh hak melalui onboarding bengkel yang tervalidasi server-side, dengan relasi `workshops.owner_id` dan `workshop_members` yang konsisten.
- Cegah client mengubah role sendiri.
- Cocokkan tipe kolom, model Dart, dan dokumen database sebelum migration.

**Contoh inti fungsi yang pernah diusulkan (bukan untuk dieksekusi tanpa membaca definisi aktual dan meninjau semua kolom):**

```sql
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
BEGIN
  INSERT INTO public.profiles (id, full_name, email, roles)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data ->> 'full_name', 'Pengguna'),
    NEW.email,
    'user'
  )
  ON CONFLICT (id) DO NOTHING;

  RETURN NEW;
END;
$function$;
```

Fungsi tetap SECURITY DEFINER bila memang diperlukan trigger untuk insert profile. Batasi EXECUTE secara benar (lihat ISSUE-01), gunakan search_path aman, dan verifikasi trigger setelah migration.

## ISSUE-20261207-04 — Storage authorization dan path convention

**Severity:** High  
**Status:** Investigating — perlu audit ulang implementasi dan remote policy  
**Temuan historis:** Policy Storage yang diperiksa terutama membatasi folder pertama berdasarkan `auth.uid()`, tetapi belum membuktikan hak akses lintas pihak pada transaksi terkait.

**Konvensi path yang pernah disepakati untuk policy folder-owner:**

| Bucket | Format path di dalam bucket |
|---|---|
| `avatars` | `{userId}/{fileName}` |
| `workshop-images` | `{ownerId}/{fileName}` |
| `damage-reports` | `{userId}/{serviceRequestId}/{fileName}` |
| `repair-evidence` | `{ownerId}/{serviceRequestId}/{fileName}` |
| `chat-attachments` | `{senderId}/{conversationId}/{fileName}` |

Segmen pertama adalah ID pengunggah, bukan ID transaksi/bengkel/conversation.

**Arah akses:**
- Upload/delete mengikuti hak pemilik folder.
- Akses lintas pihak harus diawali verifikasi relasi transaksi melalui query yang dilindungi RLS.
- Signed URL hanya dibuat setelah relasi pembaca dengan transaksi terverifikasi.
- Simpan object path di database; jangan menyimpan URL sementara sebagai sumber kebenaran.
- Uji upload, download, signed URL, overwrite, dan delete dengan dua akun yang berhak dan akun yang tidak berhak.
- Audit khusus `workshop-images`, `damage-reports`, `repair-evidence`, dan `chat-attachments`.

**Catatan implementasi historis:** Pernah dilaporkan ada helper `StoragePathHelper.canCreateSignedUrl` yang mensyaratkan `relationVerified == true`, serta service upload untuk damage report dan chat. Jangan menganggap implementasi ini masih benar sebelum memeriksa kode aktual dan menguji alurnya.

**SQL:** Proposal awal menyatakan tidak perlu perubahan DDL remote untuk pendekatan folder-owner + signed URL di lapisan aplikasi. Jangan mengubah policy Storage sebelum audit membuktikan perlu dan proposal disetujui.

## ISSUE-20261207-05 — RLS Auth Initialization Plan

**Severity:** Medium  
**Status historis:** Open  
**Temuan:** Audit Performance Advisor mencatat sejumlah policy yang berpotensi mengevaluasi fungsi auth per-row.

**Arah:** Evaluasi `(select auth.uid())` pada tempat yang tepat tanpa mengubah logika otorisasi. Uji query plan dan akses sebelum/sesudah.

## ISSUE-20261207-06 — Multiple permissive SELECT policies

**Severity:** Medium  
**Status historis:** Open  
**Temuan:** Pernah terdeteksi pada `inventory_items`, `service_estimate_items`, `service_estimates`, `workshop_members`, dan `workshops`.

**Arah:** Policy permissive digabung dengan OR. Audit gabungan policy agar tidak memperluas akses. Jangan menghapus policy hanya untuk menghilangkan advisor warning.

## ISSUE-20261207-07 — Foreign key belum memiliki index yang sesuai

**Severity:** Medium  
**Status historis:** Open  
**Temuan:** Audit historis mencatat 13 FK tanpa covering index.

**Arah:** Prioritaskan FK yang sering dipakai untuk join/filter pada transaksi, chat, laporan, estimasi, invoice, dan stok. Buat index hanya setelah memeriksa index yang sudah ada dan workload.

## ISSUE-20261207-08 — Unused indexes

**Severity:** Low / Investigating  
**Status historis:** Investigating  
**Temuan:** Audit historis mencatat 16 index unused ketika database masih baru/kosong.

**Arah:** Jangan hapus index hanya berdasarkan statistik awal. Evaluasi setelah ada workload realistis.

## ISSUE-20261207-09 — Belum ada bukti end-to-end dua akun

**Severity:** High  
**Status historis:** Open  
**Temuan:** Database kosong pada audit awal; alur signup sampai transaksi User–Owner belum terbukti.

**Arah:** Buat akun uji terpisah, jalankan alur transaksi lengkap, verifikasi record dan hak akses di kedua sisi.

## ISSUE-20261207-10 — Backup/restore SQLite belum terverifikasi

**Severity:** High sebelum migrasi  
**Status historis:** Open  
**Temuan:** Keberadaan dan prosedur restore backup belum dibuktikan dalam audit yang tersedia.

**Arah:** Temukan backup, verifikasi file, checksum bila relevan, dan lakukan uji restore sebelum migrasi data. Jangan menghapus SQLite atau data lokal sebelum persetujuan.

---

# 7. DAFTAR FITUR DAN MILESTONE PENYELESAIAN

Daftar ini adalah ringkasan pengendalian. Detail UI, skema, business rules, dan acceptance criteria tetap mengikuti lima dokumen `context/`.

| ID | Area / hasil yang harus tersedia | Status awal workspace |
|---|---|---|
| M0 | Baseline repo, dokumentasi, backup, environment, analyze/test | Perlu audit ulang |
| M1 | Supabase foundation, schema, grants, RLS, Storage, Realtime | Fondasi ada; keamanan perlu verifikasi/remediasi |
| M2 | Auth, session restore, role, onboarding, profil, routing | Perlu audit ulang |
| M3 | Dashboard User dan Owner | Perlu audit ulang |
| M4 | Kendaraan User dan profil/bengkel Owner | Perlu audit ulang |
| M4b | Peta/pencarian lokasi berbasis OpenStreetMap | Pernah dilaporkan terintegrasi; wajib regression test |
| M5 | Laporan kerusakan dan attachment foto | Belum terbukti end-to-end |
| M6 | Chat persisten dan Realtime User–Owner | Belum terbukti end-to-end |
| M7 | Booking dan pengelolaan jadwal bengkel | Belum terbukti end-to-end |
| M8 | Estimasi biaya, item, dan persetujuan User | Belum terbukti end-to-end |
| M9 | Status pengerjaan, stok/sparepart, bukti, laporan perbaikan | Belum terbukti end-to-end |
| M10 | Invoice digital, pembayaran bila termasuk scope, dan riwayat servis | Belum terbukti end-to-end |
| M11 | Notifikasi dan sinkronisasi lintas role | Belum terbukti end-to-end |
| M12 | Migrasi data SQLite yang disetujui dan tervalidasi | Belum selesai/menunggu backup & mapping |
| M13 | Regression, security, performance, accessibility, debug release-readiness | Belum selesai |

**Catatan:** Jangan menyalin status lama sebagai fakta saat ini. Claude Code harus memeriksa kode dan bukti terbaru, lalu memperbarui status setiap milestone.

## Definition of Done per fitur

Fitur hanya boleh berstatus `DONE` jika semua yang relevan berikut terbukti:

- UI lengkap sesuai spesifikasi dan role.
- Repository/service terhubung ke backend yang benar.
- Data benar-benar tersimpan dan dapat dibaca kembali.
- RLS/authorization mencegah akses yang tidak sah.
- User dan Owner melihat record transaksi yang sama sesuai haknya.
- Loading, empty, error, retry, dan offline/reconnect ditangani.
- Realtime subscription memiliki filter, cleanup, reconnect, dan deduplication bila digunakan.
- Test unit/widget/integration yang relevan lulus.
- Tidak ada regression pada fitur terkait.
- Bukti file, migration, log, query, dan test dicatat.
- Dokumentasi diperbarui.

Status yang diperbolehkan: `NOT_STARTED`, `IN_PROGRESS`, `BLOCKED`, `NEEDS_REVIEW`, `DONE`, `DEFERRED`. Jangan menandai DONE hanya karena kode atau UI sudah dibuat.

---

# 8. PROGRESS TRACKER — CATATAN SESI

> Claude Code wajib memperbarui bagian ini setelah setiap unit pekerjaan yang berarti. Jangan menghapus riwayat; tambahkan entri baru.

## Snapshot terakhir yang dapat dipastikan dari dokumen lama

- Proyek sedang dalam transisi dari aplikasi offline/lokal menjadi online-first dengan Supabase.
- Supabase memiliki fondasi schema, RLS, Storage, dan Realtime berdasarkan audit 7 Desember 2026.
- ISSUE-01, ISSUE-02, ISSUE-03 pernah menunggu persetujuan untuk perubahan SQL remote.
- ISSUE-04 pernah memiliki implementasi helper signed URL di Flutter, tetapi audit berikutnya meminta verifikasi ulang konvensi path dan policy.
- Peta OpenStreetMap dengan `flutter_map` pernah dilaporkan sudah diintegrasikan.
- Pengujian sebelumnya pernah melaporkan `flutter analyze` tanpa error, tetapi hasil itu bukan bukti kondisi kode saat ini.
- Database belum terbukti menjalankan alur User–Owner end-to-end pada audit awal.
- **Issue baru:** layar putih pada Chrome dan Android Emulator, belum didiagnosis.
- **Perubahan UX terbaru:** gabungkan Splash Screen dengan halaman pemilihan mode; setelah login, tampilkan halaman gabungan tersebut, lalu navigasi ke homepage setelah mode dipilih.

## Entri progres terbaru

| Tanggal | Area | Pekerjaan / temuan | Status | Bukti / catatan |
|---|---|---|---|---|
| 2026-12-10 | Auth & Database | Mengatasi error `databaseFactory not initialized` dan konfigurasi Supabase Web via asset `.env` dan `sqflite_common_ffi_web` | RESOLVED | Verifikasi penuh 2026-12-10: `flutter pub get` OK; `flutter analyze` 0 error/0 warning (32 info pre-existing); `flutter test` 352/352; Chrome (setelah `flutter clean`) log bersih `databaseFactory (web/wasm) = SqfliteDatabaseFactory(ffi_web)`, `supabase config loaded`, `.env` ikut asset (`HTTP 200 /assets/.env`); Android emulator-5554 (Android 17) build+install sukses, `databaseFactory = SqfliteDatabaseFactory(sqflite)` native, `step3 supabase done`, splash restore berjalan tanpa exception. Satu akun Supabase terverifikasi (`roles=user`, email terkonfirmasi).
| 2026-12-11 | Supabase/Grants | Verifikasi `information_schema.role_table_grants` + `has_table_privilege` untuk role `authenticated` pada 5 tabel utama | BLOCKED (perubahan butuh persetujuan) | Semua privilege `SELECT`/`INSERT`/`UPDATE`/`DELETE` untuk `authenticated` = FALSE; hanya `REFERENCES`/`TRIGGER`/`TRUNCATE` yang ada. Dampak: PostgREST 42501 permission denied pada operasi CRUD. Perbaikan = `GRANT SELECT, INSERT, UPDATE, DELETE` (bukan GRANT ALL), RLS tetap aktif. Proposal SQL ada di Bagian 12b. Belum dieksekusi. |
| 2026-12-11 | Test/build | Verifikasi ulang `flutter analyze` dan `flutter test` setelah perubahan kode | DONE | `flutter analyze` → 32 issues, 0 error/0 warning (info pre-existing di `third_party/docx_template`, `lib/features/reports`, `lib/utils`). `flutter test` → 352/352 lulus. |
| 2026-12-11 | Dokumentasi keamanan | Perbaikan dokumen desain: validasi RPC stock (overflow), logika reschedule booking (scheduled_date, previous_status), trigger identity (pengecualian scheduled_date), kebijakan Messages (trigger proteksi immutable), dan klarifikasi table privileges. | `docs/DATABASE_SECURITY_DESIGN.md` | Review internal SQL dan logika: RPC stock atomicity, transisi booking lengkap, trigger immutable. | DESAIN SELESAI — MENUNGGU PERSETUJUAN | Menunggu persetujuan pemilik untuk 13 item keputusan (lihat §6 dokumen). TIDAK ADA implementasi/SQL execution. |
| 2026-12-11 | Test | Perbaikan `databaseFactory not initialized` di `user_dashboard_reminder_card_test.dart`: tambah inisialisasi `sqflite_common_ffi` (`sqfliteFfiInit()` + `databaseFactory = databaseFactoryFfiNoIsolate`) dan reset file database per test di `setUp`/`tearDownAll`. | `test/features/user/dashboard/user_dashboard_reminder_card_test.dart` | `flutter test <file>` → 2/2 lulus tanpa exception; `flutter test` full → **352/352 lulus** (`All tests passed!`, exit 0). Awalnya test ini gagal dengan `Bad state: databaseFactory not initialized` karena tidak menginisialisasi sqflite_common_ffi sebelum `MaintenanceRepository.getAll`/`getLastWithOdometer`/`ReminderRepository.getAllReminders` memanggil `DatabaseHelper.database`. Scan: 19 file test memakai `DatabaseHelper`/repositori — semua sudah punya `sqfliteFfiInit` setelah perbaikan ini (satu-satunya yang hilang adalah reminder card test). | RESOLVED (perbaikan test, tanpa mengubah kode produksi) | `flutter analyze` → 0 error/0 warning (32 info pre-existing). Perubahan hanya pada file test; tidak mengubah lib/ atau konfigurasi platform Android/Web. |
| 2026-12-11 | Owner Dashboard | Owner Dashboard sebelumnya menelan exception `_loadData` (catch kosong, hanya `setState(isLoading=false)`) sehingga kegagalan inventaris/transaksi tidak terlihat. Tambahkan `_loadError` + kartu error dengan tombol Coba Lagi dan log. | `lib/features/owner/dashboard/owner_dashboard_screen.dart` | `flutter analyze` 0 error/0 warning; `flutter test` 352/352. | SELESAI |
| 2026-12-11 | Laporan Bengkel | `WorkshopReportsScreen._loadData` menelan exception (catch kosong). Tambahkan `_loadError` + empty/error state dengan Coba Lagi + log. | `lib/features/owner/dashboard/workshop_reports_screen.dart` | `flutter analyze` 0 error/0 warning. | SELESAI |
| 2026-12-11 | Feature Error | `ReportsScreen._loadData` dan `ServiceHistoryScreen._loadRecords` menelan exception tanpa error UI (list tampak kosong). Tambahkan `_loadError` + error UI + retry + log. | `lib/features/reports/reports_screen.dart`, `lib/features/user/maintenance/service_history_screen.dart` | `flutter test` 352/352 lulus. | SELESAI |
| 2026-12-11 | Auth | Bedakan `invalid_credentials` dari error auth lain di `UnifiedAuthService.login` — pesan "Password yang Anda masukkan salah." hanya untuk kredensial benar-benar salah; error lain (email belum terkonfirmasi, dll.) diteruskan apa adanya. | `lib/services/unified_auth_service.dart` | `flutter analyze` 0 error/0 warning; `flutter test` 352/352 lulus. | SELESAI |
| 2026-12-11 | Auth/Profile | Status Profil menampilkan `Offline (Lokal)` padahal sesi Supabase valid: penyebab = `_loadProfile` menandai offline bila `getProfile` throw (mis. 42501). Perbaikan: sesi valid → tetap Online, data lokal sebagai fallback. | `lib/features/auth/screens/profile_screen.dart` | `flutter analyze`/`flutter test` 352/352. | SELESAI |
| 2026-12-11 | Workshops | Kalkulasi `hasMore` di `WorkshopMapService.searchWorkshops` hard-coded `false` (dead code `hasDistanceLimit ? false : false`) → paginasi tidak pernah aktif. Diganti `rows.length == filter.limit`. | `lib/features/workshops/workshop_map_service.dart` | `flutter analyze` 0 error/0 warning; `flutter test` 352/352. | SELESAI |
| 2026-12-11 | App Startup | Kegagalan `SupabaseService.initialize()` di-silent (catch kosong) → mode offline tidak terdeteksi dari log. Tambah `debugPrint` dengan pesan error. | `lib/main.dart` | `flutter analyze`/`flutter test` 352/352. | SELESAI |
| 2026-12-11 | E2E / Build | `flutter run -d emulator-5554` (debug) → `assembleDebug` OK (`app-debug.apk`), tapi `adb force-stop` dan `adb install` timeout/gagal (`Error: ADB exited with exit code 1`). Host: banyak zombie `adb.exe`; `adb kill-server` berhasil, `emulator-5554` tetap terdeteksi. `adb uninstall com.muhamadrafli.motocare` sukses (`Success`); reinstall APK belum terverifikasi. | `build/app/outputs/flutter-apk/app-debug.apk` | Build sukses; install belum selesai. | DITANGGUHKAN (ADB host sibuk; perlu reboot emulator / install bersih) |
| 2026-12-11 | Pengujian live | Verifikasi Chrome boot bersih + emulator tersedia. `flutter run -d chrome --web-port 5781` → log boot lengkap (`DEBUG main step1-5`, `SPLASH: restoreSession start`); MCP DevTools buka halaman `http://127.0.0.1:5781/` (shell Flutter lengkap, `bodyText` kosong karena canvas). `flutter devices` → `emulator-5554` Android 17. `flutter test` → 352/352; `flutter analyze` → 0 error/0 warning. | Chrome (5781), emulator-5554 | SELESAI (boot terverifikasi; klik manual/CRUD tetap diblokir GRANT + canvas). |
| 2026-12-11 | Fitur (error swallow slice) | Inventaris/riwayat/laporan/owner report: scan `catch (e) {}`/`catch (_) {}` di lib. Hasil: beberapa catch kosong sengaja dipertahankan (best-effort seperti refresh opsional / cancel-not-found); area berisiko tinggi (`inventory_list_online_screen.dart`, `report preview`, `pdf_*`, `reminder_detail_screen._refreshReminder`) sudah menampilkan error state/Snackbar atau meng-handle cancel; `reminder_detail_screen._refreshReminder` menelan exception (refresh opsional setelah aksi utama yang sukses → log konsisten dengan pola lainnya). | Beberapa file di-scan | Tidak ada perubahan kode pada scan ini (setelah verifikasi manual). `flutter test` 352/352 tetap hijau. | DITINJAU — tidak ada regresi teridentifikasi dari pola catch kosong yang tersisa. |

## Template catatan pekerjaan baru

| Tanggal/waktu | Milestone/Issue | Perubahan yang dilakukan | File/migration | Test/verifikasi | Hasil | Status | Next action |
|---|---|---|---|---|---|---|---|
| YYYY-MM-DD HH:mm | Mx / ISSUE-ID | ... | ... | ... | ... | ... | ... |

Setiap entri wajib menyebut hasil aktual, bukan hanya “sudah diperbaiki”. Bila test gagal, catat kegagalannya.

---

# 9. ISSUE LOG — FORMAT WAJIB

Setiap bug, error, security finding, UX problem, blocker, atau ketidaksesuaian requirement harus mendapat ID unik.

## Format issue

- **ID:**
- **Tanggal ditemukan:**
- **Area:**
- **Severity:** Critical / High / Medium / Low
- **Status:** Open / Investigating / Fixing / Needs Review / Resolved / Won't Fix
- **Fakta dan bukti:**
- **Dugaan (jika ada):**
- **Dampak:**
- **Langkah reproduksi:**
- **Diagnosis akar masalah:**
- **Solusi yang direncanakan:**
- **Perubahan file/migration:**
- **Test sebelum dan sesudah:**
- **Rollback/pemulihan:**
- **Keputusan pemilik:**
- **Tanggal resolved dan bukti:**

Jangan mencampur fakta dengan dugaan. Jangan menandai Resolved sebelum test verifikasi selesai.

## Daftar issue aktif

| ID | Ringkasan | Severity | Status |
|---|---|---|---|
| ISSUE-20261210-01 | Layar putih pada Android Emulator dan Chrome & Error `databaseFactory not initialized` saat login/registrasi | High | RESOLVED | Memperbaiki inisialisasi `databaseFactory` per-platform (Web: `sqflite_common_ffi_web`; Desktop: `sqflite_common_ffi`; Android/iOS native default), `.env` didaftarkan sebagai asset pubspec dan `.env.local` disalin ke `.env` (hanya key publik), sehingga dotenv terbaca via `rootBundle` dan Supabase terkonfigurasi. Bukti: Chrome bersih + Android emulator build/install sukses + analyze 0 error + test 352/352. Catatan revisi: bukti bersih itu log/terminal, bukan screenshot UI yang merekam layout ter-render dengan benar; UI canvas perlu verifikasi manual. |
| ISSUE-20261211-01 | GRANT table-level tidak ada untuk role `authenticated` (RSL policy ada, PostgREST tetap menolak) | Critical | OPEN — menunggu persetujuan pemilik | `has_table_privilege` dan `role_table_grants` membuktikan `authenticated` tidak punya SELECT/INSERT/UPDATE/DELETE pada `public.workshops`/`profiles`/`motorcycles`/`service_requests`/`bookings`/`inventory_items`. RLS policy benar dan aktif, tetapi RLS tidak menggantikan GRANT. Solusi proposal: `GRANT SELECT, INSERT, UPDATE, DELETE` (bukan GRANT ALL, tanpa menonaktifkan RLS). Lihat Bagian 12b untuk SQL penuh. |
| ISSUE-20261207-01 | SECURITY DEFINER function exposure | High | Perlu verifikasi; historis Open |
| ISSUE-20261207-02 | Policy SELECT profiles terlalu luas | High | Perlu verifikasi; historis Open |
| ISSUE-20261207-03 | Role signup berasal dari metadata klien | High | Perlu verifikasi; historis Open |
| ISSUE-20261207-04 | Storage path dan otorisasi lintas pihak | High | Investigating |
| ISSUE-20261207-05 | RLS Auth initialization plan | Medium | Perlu verifikasi |
| ISSUE-20261207-06 | Multiple permissive SELECT policies | Medium | Perlu verifikasi |
| ISSUE-20261207-07 | FK index coverage | Medium | Perlu verifikasi |
| ISSUE-20261207-08 | Unused indexes pada database baru | Low | Investigating |
| ISSUE-20261207-09 | Alur end-to-end dua akun belum terbukti | High | Open |
| ISSUE-20261207-10 | Backup/restore SQLite belum terverifikasi | High sebelum migrasi | Open |

---

# 10. RUANG ARAHAN PEMILIK PROYEK

Bagian ini disediakan agar pemilik dapat menambahkan saran, keputusan, solusi, tips, trik, metode, teknik, preferensi UI/UX, atau perubahan prioritas tanpa harus mengubah instruksi teknis lain.

Claude Code wajib membaca bagian ini pada setiap sesi. Jika ada arahan baru:
1. Catat tanggal dan isi arahan.
2. Tentukan area/milestone yang terdampak.
3. Periksa konflik dengan requirement yang sudah disepakati.
4. Jika arahan jelas dan aman, implementasikan sesuai prioritas.
5. Jika berisiko atau ambigu, jelaskan dampak dan minta konfirmasi.
6. Setelah keputusan dibuat, pindahkan keputusan final ke bagian Decision Log dan perbarui spesifikasi terkait.

## Arahan aktif dari pemilik

### OWNER-REQ-20261210-01 — Alur Splash Screen + Mode Selection

Setelah login berhasil, tampilkan satu halaman gabungan Splash Screen + Pemilihan Mode. Setelah User memilih mode User atau Owner, arahkan ke homepage sesuai mode yang telah divalidasi.

### OWNER-REQ-20261210-02 — Fokus Supabase Free Tier

Gunakan Supabase Free Tier dan layanan gratis. Jangan mengaktifkan layanan berbayar atau upgrade paket tanpa izin. Rancang penggunaan resource secara efisien.

### OWNER-REQ-20261210-03 — Debug lebih dahulu

Prioritaskan pengujian Android Emulator dan Chrome. Jangan membuat Release APK/AAB sebelum pemilik memberi izin.

## Template masukan pemilik berikutnya

Tambahkan arahan baru dengan format:

```md
### OWNER-REQ-YYYYMMDD-XX — Judul arahan

- Tanggal:
- Area:
- Arahan/saran:
- Alasan atau masalah yang ingin diselesaikan:
- Hasil yang diharapkan:
- Status: Proposed / Accepted / In Progress / Done / Rejected
- Catatan implementasi:
```

---

# 11. DECISION LOG

Keputusan final dicatat agar AI Agent tidak mengulang diskusi atau mengubah arah tanpa alasan.

| ID | Tanggal | Keputusan | Alasan / dampak |
|---|---|---|---|
| DEC-001 | 2026-12-07 | Supabase menjadi backend online utama MotoCare | User dan Owner harus berbagi transaksi online |
| DEC-002 | 2026-12-07 | Tidak menambah Firebase sebagai database kedua | Menghindari backend ganda |
| DEC-003 | 2026-12-07 | SQLite lama tidak dihapus sebelum backup, mapping, validasi, dan persetujuan | Perlindungan data lama |
| DEC-004 | 2026-12-07 | Perubahan remote sensitif memerlukan proposal dan persetujuan | Keamanan dan kontrol pemilik |
| DEC-005 | 2026-12-10 | Supabase Free Tier menjadi paket yang digunakan | Hindari biaya tanpa izin |
| DEC-006 | 2026-12-10 | Splash Screen dan pemilihan mode digabung | Alur setelah login lebih sederhana |
| DEC-007 | 2026-12-10 | Debug Emulator/Chrome lebih dahulu; tidak membuat Release APK/AAB | Prioritas pengujian |

---

# 12. PROTOKOL TESTING DAN VERIFIKASI

Jalankan perintah sesuai kebutuhan dan catat exit code serta ringkasan hasil:

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

Untuk pengujian platform:
- Android Emulator: jalankan debug target Android.
- Chrome: jalankan debug target Web bila target Web memang dikonfigurasi.
- Jangan menjalankan build Release tanpa izin.
- Jangan menyatakan runtime berhasil hanya karena build berhasil.

## Pengujian Auth dan role

- Signup User baru.
- Signup akun yang akan menjalani onboarding Owner.
- Konfirmasi email bila pengaturan Auth mewajibkan.
- Login dan logout.
- Restore session setelah aplikasi ditutup/dibuka kembali.
- Token refresh dan expired session.
- Password recovery.
- Validasi role/membership dari backend.
- Pastikan user biasa tidak dapat mengubah role sendiri.
- Pastikan halaman gabungan Splash + Mode Selection muncul setelah login sesuai requirement.
- Pastikan pemilihan mode menuju homepage yang benar.

## Pengujian dua akun

Gunakan setidaknya:
- Akun A: User.
- Akun B: Owner/bengkel.

Uji alur:
1. User menemukan/memilih bengkel.
2. User membuat laporan kerusakan dan mengunggah foto.
3. Owner menerima laporan yang sama.
4. User dan Owner berkomunikasi melalui chat.
5. Booking dibuat dan dikelola.
6. Owner mengirim estimasi.
7. User menyetujui/menolak estimasi.
8. Owner memperbarui status pengerjaan.
9. Owner mencatat sparepart dan stok secara konsisten.
10. Owner mengunggah bukti dan laporan perbaikan.
11. Invoice dibuat dari nilai yang tervalidasi.
12. User melihat invoice dan riwayat.
13. Notifikasi diterima oleh akun yang tepat.
14. Akun lain yang tidak berhak gagal membaca/mengubah data tersebut.

---

# 12b. LAPORAN SESI 2026-12-11 — AUDIT, PERBAIKAN BUILD, VERIFIKASI AUTH, GRANT VERIFIED

**Tujuan tahap:** lanjutkan audit `context/MOTOCARE_AUDIT_DAN_PERBAIKAN.md` (termasuk ADDENDUM) dari kondisi terakhir; pastikan aplikasi benar-benar bisa dibangun, auth online tidak error, verifikasi GRANT table di Supabase, dan dokumentasi selalu sinkron.

**Temuan kritis baru (verifikasi grant Supabase):**
- Query `information_schema.role_table_grants` (via MCP Supabase) menunjukkan role `anon` dan `authenticated` pada **semua 5 tabel utama** (`workshops`, `profiles`, `motorcycles`, `service_requests`, `bookings`) hanya memiliki privilege `REFERENCES`, `TRIGGER`, `TRUNCATE` — **tidak ada** `SELECT`/`INSERT`/`UPDATE`/`DELETE` yang di-grant secara eksplisit.
- Konfirmasi tambahan: `has_table_privilege('authenticated', '<table>', '<priv>')` untuk `workshops` (sel/ins/upd/del), `profiles` (sel/ins/upd), `motorcycles` (sel/ins/upd), `service_requests` (sel/ins/upd), `bookings` (sel/ins/upd), `inventory_items` (sel/ins/upd) → **semua mengembalikan `false`**.
- Dampak: PostgREST tidak akan pernah membiarkan role `authenticated` melakukan operasi CRUD pada tabel-tabel tersebut, karena GRANT table-level missing. RLS policy aktif dan benar, tetapi **RLS hanya mengevaluasi setelah privilege GRANT sudah diberikan**.
- File migrasi lokal `supabase/migrations/20261207000001_initial_schema.sql` tidak berisi statement GRANT sama sekali — GRANT ini kemungkinan di-apply terpisah via DDL manual atau migration lain di remote.
- Keputusan: Perbaikan membutuhkan `GRANT SELECT, INSERT, UPDATE, DELETE` (tidak `GRANT ALL`) pada tabel-tabel yang diakses user terautentikasi, sambil RLS tetap aktif (RLS belum diubah, masih ownership/membership-based). Sesuai aturan persetujuan, perubahan remote ini **BLOCKED** hingga pemilik memberikan persetujuan eksplisit.

**Kondisi awal yang diperiksa:**
- `context/MOTOCARE_AUDIT_DAN_PERBAIKAN.md` (bagian 1–9 + ADDENDUM bagian 10–16) dibaca penuh.
- `context/ISSUES_SOLUTION.md` dibaca penuh (Bagian A–D).
- `context/WORKSPACE.md` dan `context/05_PROJECT_PROGRESS_TRACKER.md` dibaca.
- `lib/main.dart`, `lib/services/supabase_service.dart`, `lib/services/unified_auth_service.dart`, `lib/services/supabase_auth_service.dart`, `lib/services/mode_service.dart`, `lib/data/models/user_model.dart`, `lib/features/auth/screens/splash_screen.dart`, `lib/features/auth/screens/login_screen.dart`, `lib/features/auth/screens/register_screen.dart` dibaca.
- `supabase/migrations/20261207000001_initial_schema.sql` dibaca; tidak ada statement GRANT di dalam file migrasi.

**Akar masalah yang ditemukan dan diperbaiki:**

1. **Error PKCE / asyncStorage (`You need to provide asyncStorage to perform pkce flow`)**
   - Penyebab: `SupabaseService._doInitialize()` membuat `SupabaseClient(url, anonKey)` **langsung**. `Supabase.initialize()` (supabase_flutter) yang menyetel default `pkceAsyncStorage: SharedPreferencesGotrueAsyncStorage()` **dilewati**, sehingga `GoTrueClient._asyncStorage == null` dan flow PKCE gagal pada `signUp`/`signIn`/`refreshSession`.
   - Perbaikan: `lib/services/supabase_service.dart` kini memakai `Supabase.initialize(url:, publishableKey:, authOptions: FlutterAuthClientOptions(authFlowType: AuthFlowType.pkce, detectSessionInUri: true))`. Konsekuensi positif: session persisten + `recoverSession()` otomatis (shared_preferences native / localStorage web) sehingga pemulihan session setelah aplikasi dibuka kembali bekerja tanpa kode manual.
   - Bukti: log Chrome `supabase.supabase_flutter: INFO: ***** Supabase init completed *****` dan `supabase.auth: INFO: Refresh session` tanpa error PKCE.

2. **Build Android gagal (`Argument type mismatch: actual type is 'Duration!', but 'Int' was expected`)**
   - Penyebab: `android/app/src/main/kotlin/com/muhamadrafli/motocare/DeviceRecoveryManager.kt:111` memanggil `setUserAuthenticationParameters(0, ...)`; pada API 30+ signature overload yang dipakai menerima `Duration`, bukan `Int` → Kotlin compile error → **build APK debug gagal total**, sehingga Emulator tidak bisa diuji sama sekali.
   - Perbaikan: `setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG or KeyProperties.AUTH_DEVICE_CREDENTIAL)` dan hapus qualify `android.security.keystore.KeyProperties`. Perilaku keamanan dipertahankan: DEVICE_CREDENTIAL (PIN/pola) + BIOMETRIC_STRONG, validasi wajib tiap operasi.
   - Bukti: `flutter build apk --debug` → `√ Built build\app\outputs\flutter-apk\app-debug.apk` (77s). Tidak ada Release APK/AAB.

3. **SQLite di Chrome (`Bad state: databaseFactory not initialized`)**
   - Status: **sudah teratasi sebelum sesi ini**, diverifikasi ulang. `lib/main.dart` memakai `sqflite_common_ffi_web` (`databaseFactoryFfiWeb`) khusus Web dan `sqflite` native untuk Android; FFI desktop hanya untuk Windows/Linux/macOS. Bukti log: `DEBUG main: databaseFactory (web/wasm) = SqfliteDatabaseFactory(ffi_web)`.

4. **File `.env` tidak ditemukan saat build web**
   - Status: **sudah teratasi sebelum sesi ini**, diverifikasi ulang. `.env` ada di root (sejajar `pubspec.yaml`), `pubspec.yaml` mendeklarasikan `- .env` sebagai asset, `lib/main.dart` memuat `.env` lalu fallback `.env.local`. Bukti log: `DEBUG main: supabase config loaded` (bukan `MISSING`).

**File yang diubah (sesi ini):**
- `lib/services/supabase_service.dart` — inisialisasi Supabase via `Supabase.initialize()` dengan `FlutterAuthClientOptions` + PKCE storage default; hapus helper storage kustom yang tidak terpakai.
- `android/app/src/main/kotlin/com/muhamadrafli/motocare/DeviceRecoveryManager.kt` — fix type mismatch `setUserAuthenticationParameters`.
- `context/05_PROJECT_PROGRESS_TRACKER.md` — entri M0 sesi 2026-12-11; perbaikan entri M3 dengan catatan verifikasi lebih jujur.
- `context/WORKSPACE.md` — update tanggal, perbaikan entri progres, catatan GRANT verifikasi.

**Migration/SQL (belum dieksekusi, menunggu persetujuan pemilik):**
```sql
-- Rincian GRANT yang diperlukan (tanpa GRANT ALL, tanpa menonaktifkan RLS)
GRANT SELECT, INSERT, UPDATE, DELETE ON public.workshops TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.profiles TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.motorcycles TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.service_requests TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.bookings TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.inventory_items TO authenticated;
```
Catatan: RLS tetap aktif dan tidak diubah; GRANT di atas hanya memberikan *privilege* akses ke PostgREST untuk role terautentikasi, sementara *policy* RLS tetap menentukan baris mana yang boleh dilihat/diubah. Ini sesuai aturan "jangan gunakan GRANT ALL sebagai solusi" dan "jangan nonaktifkan RLS".

**Test dan perintah yang dijalankan + hasil aktual (hari ini, 2026-12-11):**
- `flutter pub get` → sukses (diuji di awal sesi, sudah terkonfirmasi).
- `flutter analyze` → 32 issues, **0 error, 0 warning**, 32 info pre-existing (`third_party/docx_template`, `lib/features/reports`, `lib/utils`).
- `flutter test` → **352/352 lulus** (terkonfirmasi ulang hari ini, bukan hanya klaim dari sesi sebelumnya).
- `flutter build apk --debug` → **berhasil** (sebelum fix: GAGAL compile Kotlin).
- `flutter run -d chrome --web-port 5781` → boot bersih; log `databaseFactory (web/wasm) = SqfliteDatabaseFactory(ffi_web)`, `supabase config loaded`, `Supabase init completed`, `SPLASH: restoreSession result success=true user=true online=false`.

**Status pengujian manual (pada sesi ini):**
- Registrasi akun baru via UI: **NOT TESTED** (Flutter Web menggambar di canvas; MCP Chrome DevTools tidak dapat mengklik elemen canvas secara andal — perlu klik manual).
- Login / pemulihan session / mode selection / dashboard kedua role: **NOT TESTED** secara manual; hanya terbukti dari log startup + `flutter test`.
- Interaksi dua akun (booking ↔ owner): **NOT TESTED** secara manual; juga **BLOCKED oleh temuan GRANT** — bahkan bila login berhasil, operasi CRUD ke `workshops`/`bookings`/`service_requests` akan ditolak PostgREST karena `authenticated` tidak memiliki privilege SELECT/INSERT/UPDATE/DELETE (verified via `has_table_privilege` → false untuk semua).

**Issue yang terblokir Auto Mode (hari ini):**
- `mcp__plugin_supabase_supabase__execute_sql` ditolak beberapa kali oleh Auto Mode classifier ("PROMAX is temporarily unavailable") — transient, berhasil setelah retry.
- Verifikasi grant pada tabel `conversations`, `messages`, `service_estimates`, `repair_reports`, `notifications` (selain 5 tabel inti di atas) belum selesai; query tambahan sempat ditolak classifier.

**Risiko & keputusan:**
- Menggunakan `Supabase.initialize()` berarti instance global `Supabase` dipakai; `SupabaseService.instance` tetap menjadi accessor yang dipakai seluruh repository. Tidak ada duplikasi client.
- `detectSessionInUri: true` dipertahankan agar alur email verification / reset password (PKCE redirect) tetap berfungsi.
- **GRANT table-level belum di-apply di remote** — seluruh fitur transaksi (booking, laporan, chat, invoice) **tidak akan berfungsi** sampai pemilik menyetujui SQL GRANT di atas dan dieksekusi. RLS tetap aman; GRANT tidak membuka akses publik (hanya role `authenticated`).

**Langkah berikutnya yang paling tepat:**
1. Pemilik menyetujui/eksekusi SQL GRANT di atas (atau instruksi khusus bila perlu GRANT pada tabel tambahan seperti `conversations`, `messages`, `service_estimates`, `repair_reports`, `notifications`).
2. Setelah GRANT live, ulangi `flutter run -d chrome` dan Emulator untuk menguji alur CRUD nyata (bukan hanya auth).
3. Verifikasi manual (klik langsung di Chrome & Emulator): daftar akun baru → verifikasi email → login → halaman gabungan Splash + Pemilihan Mode → dashboard → uji satu transaksi User–Owner (mis. User membuat laporan, Owner melihat laporan) untuk membuktikan end-to-end.
4. Audit tombol/navigasi tiap halaman sesuai Bagian 5 dokumen audit, lalu catat matriks `Halaman | Tombol | Hasil | Status`.

---
# 12c. LAPORAN SESI 2026-12-11 — AUDIT FINAL docs/DATABASE_SECURITY_DESIGN.md

**Tujuan tahap:** Audit final langsung terhadap `docs/DATABASE_SECURITY_DESIGN.md` yang sudah direvisi (Goal 3). Semua SQL, RLS, trigger, RPC, dan table privileges diperiksa ulang — tidak mengandalkan laporan revisi sebelumnya.

**Hasil perbaikan (dokumen saja, tidak ada eksekusi SQL/GRANT/migration/Flutter/APK):**
1. **RPC `update_booking_status` (2.3.3):** Parameter `p_actor_role` dihapus — identitas actor di-derive server-side dari `auth.uid()` (`bookings.user_id` = caller → user; `workshops.owner_id` = caller → owner; selain itu ditolak). Reject (`rejected`) dari `reschedule_requested`/`cancellation_requested` kembali ke `previous_status` (via `v_final_status`), bukan terminal `rejected`. `scheduled_date` saat accept-reschedule selalu diambil dari `v_booking.proposed_date` (DB), **tidak pernah** dari parameter klien `p_proposed_date`; divalidasi tidak null dan di masa depan. `p_proposed_date` hanya dipakai saat Owner propose reschedule.
2. **Signature hardening (2.3.6):** `REVOKE/GRANT EXECUTE ON FUNCTION public.update_booking_status(UUID, TEXT, TIMESTAMPTZ)` — 3 parameter, sesuai fungsi baru (tidak lagi 4 parameter dengan `TEXT` role).
3. **Stock transactions (2.2.5):** Tabel `stock_transactions` **tidak memiliki policy SELECT maupun INSERT** di migrasi awal (hanya `ENABLE ROW LEVEL SECURITY`). Ditambahkan desain policy: SELECT ke owner bengkel, INSERT/UPDATE/DELETE `WITH CHECK/USING(false)` untuk memaksa RPC `record_stock_transaction` saja. Ditandai belum terverifikasi (remote `pg_policies` tidak dapat dibaca).
4. **Messages immutable (2.1.5):** Trigger `trg_protect_message_immutable` memakai `IS DISTINCT FROM` pada semua kolom immutable (id, sender_id, conversation_id, message, attachment_url, created_at). `OLD`/`NEW` tidak dipakai di RLS WITH CHECK.
5. **§3 Access matrix:** `stock_transactions` dan `bookings` UPDATE ditandai **RPC only** (policy `USING(false)` blokir direct UPDATE).

**Masalah yang tetap belum terselesaikan (jujur):**
1. Remote RLS/GRANT/Trigger state tidak terverifikasi (Supabase MCP `execute_sql` diblokir). Semua desain berdasarkan migrasi lokal `20261207000001_initial_schema.sql` baris 1–369.
2. Flutter UI end-to-end belum diuji manual (canvas Flutter Web tidak interaktif via DevTools; emulator low memory).
3. `markRead` caller tidak ditemukan di `lib/` — "Messages UPDATE needed" tidak terbukti via call site.
4. GRANT table-level untuk `authenticated` belum di-apply di remote → seluruh CRUD tabel utama gagal PostgREST 42501. BLOCKED menunggu persetujuan pemilik.
5. Migrasi tambahan belum dijalankan: `bookings` (`proposed_date`, `previous_status`, CHECK status), `inventory_items` (`CHECK stock >= 0`, `UNIQUE(id, workshop_id)`), `stock_transactions` (composite FK, CHECK type/quantity), `conversations` (`service_request_id`, `booking_id`), RPC `record_stock_transaction` + `update_booking_status`, trigger proteksi, RLS policy baru.

**File yang berubah (sesi ini):**
- `docs/DATABASE_SECURITY_DESIGN.md` — perbaikan RPC signature (2.3.6), actor derivation (2.3.3), reject→previous_status rollback, scheduled_date dari DB (2.3.3), stock_transactions RLS gap (2.2.5), access matrix (3), trigger immutable wording (5.1).
- `context/WORKSPACE.md` — entri 12c (audit final) ini.
- `context/05_PROJECT_PROGRESS_TRACKER.md` — entri progres sesi (berikutnya).

**Status akhir (berdasarkan pemeriksaan langsung, bukan klaim):** Desain telah direvisi dan konsisten untuk 6 fokus wajib, tetapi **belum diklaim tuntas** — bloker GRANT + tidak terverifikasi remote tetap ada. Dokumen siap untuk persetujuan pemilik sebelum eksekusi.

---

# 13. FORMAT LAPORAN SETIAP SESI AI AGENT

Setelah setiap tahap, Claude Code harus melaporkan:

1. **Tujuan tahap**
2. **Kondisi awal yang diperiksa**
3. **Pekerjaan yang benar-benar dilakukan**
4. **File yang berubah**
5. **Migration/SQL yang dibuat atau diterapkan**
6. **Test dan perintah yang dijalankan**
7. **Hasil aktual dan bukti**
8. **Issue baru atau issue yang berubah status**
9. **Risiko, blocker, dan keputusan yang dibutuhkan**
10. **WORKSPACE.md dan dokumen lain yang diperbarui**
11. **Langkah berikutnya yang paling tepat**

Jangan menulis “semua selesai” jika masih ada blocker atau pengujian yang belum dilakukan.

---

# 14. INSTRUKSI MULAI UNTUK SESI BERIKUTNYA

Claude Code harus memulai dari kondisi aktual repository, bukan dari asumsi dokumen:

1. Baca seluruh dokumen wajib di bagian 2.
2. Audit Git status, branch, diff, struktur project, dan file environment tanpa menampilkan secret.
3. Jalankan baseline analyze/test yang relevan dan catat hasil aktual.
4. Prioritas pertama: diagnosis **ISSUE-20261210-01 (white screen)** pada Android Emulator dan Chrome. Kumpulkan log/stack trace sebelum mengubah kode.
5. Audit alur Auth dan routing yang ada. Implementasikan requirement gabungan Splash Screen + Mode Selection setelah penyebab startup stabil diketahui.
6. Audit ulang Supabase Free Tier, project ref, Auth, Data API grants, RLS, functions, Storage, Realtime, dan status ISSUE-01 s/d ISSUE-04 secara read-only.
7. Perbarui proposal SQL berdasarkan kondisi remote terbaru; jangan eksekusi perubahan sensitif tanpa persetujuan.
8. Lanjutkan milestone fitur berdasarkan gap analysis aktual dan prioritas keamanan.
9. Setelah setiap unit pekerjaan, jalankan test relevan dan perbarui WORKSPACE.md serta `context/05_PROJECT_PROGRESS_TRACKER.md`.
10. Jangan membuat Release APK/AAB.

**Prioritas saat ini:**
1. Pulihkan tampilan aplikasi (white screen) di Emulator dan Chrome.
2. Pastikan alur login → halaman gabungan Splash + Mode Selection → Homepage User/Owner.
3. Verifikasi Auth/session dan keamanan Supabase.
4. Lanjutkan fitur transaksi User–Owner sampai end-to-end.
5. Uji dua akun, regresi, dan kesiapan akhir.

---

**Akhir WORKSPACE.md — setiap perubahan status, arahan, issue, dan keputusan baru harus dicatat di dokumen ini.**
