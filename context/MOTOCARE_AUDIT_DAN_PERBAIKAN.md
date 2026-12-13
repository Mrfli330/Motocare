# MotoCare — AUDIT UTAMA, DAFTAR MASALAH, DAN RENCANA PERBAIKAN

**Nama proyek:** MotoCare — Catatan Perawatan Motor  
**Lokasi proyek:** `D:\CODE\MotoCare`  
**Teknologi:** Flutter / Dart  
**Platform pengujian:** Android Emulator dan Chrome  
**Backend utama:** Supabase Free Tier  
**Peta:** OpenStreetMap  
**Dokumen ini:** Dokumen utama audit, issue log, instruksi perbaikan, dan catatan penyelesaian MotoCare.

---

# 1. TUJUAN DOKUMEN

Dokumen ini menjadi pusat pencatatan seluruh masalah, bug, kesalahan konfigurasi, kekurangan fitur, hasil pengujian, dan pekerjaan yang harus diselesaikan dalam proyek MotoCare.

Dokumen ini bukan hanya laporan audit. Claude Code wajib menjadikannya sebagai **instruksi kerja utama** selama proses perbaikan dan pengembangan MotoCare.

Setiap masalah baru yang ditemukan harus dicatat di sini. Setiap masalah yang diperbaiki harus diperbarui statusnya beserta bukti pengujian.

## Aturan pembaruan dokumentasi

Setiap sesi kerja Claude Code wajib memperbarui dan menyinkronkan ketiga dokumen berikut:

1. `MotoCare_Audit_dan_Perbaikan.md` — sumber utama seluruh masalah, instruksi kerja, prioritas, dan status perbaikan.
2. `WORKSPACE.md` — pusat instruksi proyek, aturan kerja, keputusan, dan ringkasan kondisi terbaru.
3. `context/05_PROJECT_PROGRESS_TRACKER.md` — catatan milestone, progres, hasil pengujian, dan pekerjaan tersisa.

Jangan hanya memperbarui dokumentasi setelah seluruh pekerjaan selesai. Perbarui setiap kali ada perubahan penting, hasil pengujian baru, masalah baru, blocker, atau keputusan teknis.

Jangan membuat file Markdown baru untuk menggantikan ketiga dokumen tersebut.

---

# 2. KONDISI TERBARU PROYEK

## 2.1 Kondisi yang sudah pernah diverifikasi

Berdasarkan catatan pekerjaan sebelumnya:

- Flutter project dapat dikompilasi untuk Android Debug.
- `flutter test` pernah berhasil dengan hasil 352/352 test lulus.
- `flutter analyze` pernah menunjukkan 0 error dan 0 warning, dengan 32 info yang sudah tercatat sebagai temuan sebelumnya.
- Chrome pernah berhasil menjalankan aplikasi dan menampilkan UI MotoCare.
- Android Emulator pernah berhasil menjalankan build dan proses instalasi pada pengujian sebelumnya.
- Supabase Auth dan sejumlah repository online sudah diintegrasikan.
- Dashboard User dan Owner sudah memiliki sejumlah fitur yang menggunakan Supabase.
- Beberapa fitur masih belum terintegrasi penuh dengan UI atau belum diuji menggunakan dua akun nyata.
- Hak akses tabel Supabase masih memiliki blocker yang berkaitan dengan privilege role `authenticated`.

**Catatan penting:** Hasil pengujian sebelumnya bukan bukti bahwa kondisi terbaru masih sama. Selalu jalankan pengujian ulang sebelum menyatakan suatu fitur selesai.

## 2.2 Masalah terbaru dari pengujian pemilik proyek

Tanggal laporan: 11 Desember 2026.

Pemilik proyek menjalankan:

```powershell
PS D:\CODE\MotoCare> flutter run
```

Hasil yang terlihat:

```text
WARNING: A restricted method in java.lang.System has been called
WARNING: java.lang.System::load has been called by
net.rubygrapefruit.platform.internal.NativeLibraryLoader

WARNING: Your app uses the following plugins that apply Kotlin Gradle Plugin (KGP):
package_info_plus, share_plus

Future versions of Flutter will fail to build if your app uses plugins
that apply KGP.

Running Gradle task 'assembleDebug'... 6.8s
√ Built build\app\outputs\flutter-apk\app-debug.apk

adb shell am force-stop failed: ProcessException: Process timed out:

Command:
C:\Users\ASUS\AppData\Local\Android\sdk\platform-tools\adb.exe
-s emulator-5554 shell am force-stop com.muhamadrafli.motocare

Installing build\app\outputs\flutter-apk\app-debug.apk...
```

### Kesimpulan sementara dari output

1. Gradle berhasil menyelesaikan proses `assembleDebug`.
2. File APK Debug berhasil dibuat.
3. Perintah ADB `am force-stop` mengalami timeout.
4. Output berhenti pada tahap instalasi APK.
5. Belum ada bukti dari output tersebut bahwa APK berhasil terpasang dan aplikasi berhasil dibuka.
6. Akar masalah ADB timeout dan instalasi belum diketahui. Harus diperiksa menggunakan log dan pengujian terpisah.

Jangan menyimpulkan bahwa masalah pasti berasal dari RAM, Gradle, Flutter, atau kode aplikasi sebelum ditemukan bukti.

## 2.3 Peringatan Java dan Kotlin Gradle

Terdapat dua kelompok peringatan:

- Java memperingatkan penggunaan restricted native method melalui Gradle.
- Plugin `package_info_plus` dan `share_plus` menggunakan Kotlin Gradle Plugin (KGP) dan Flutter memberikan peringatan kompatibilitas untuk masa mendatang.

Peringatan tersebut harus dievaluasi, tetapi jangan langsung dianggap sebagai penyebab ADB timeout.

Periksa:
- Versi Flutter dan Dart.
- Versi Gradle Wrapper.
- Android Gradle Plugin.
- Kotlin Gradle Plugin.
- Versi `package_info_plus`.
- Versi `share_plus`.
- Kompatibilitas dependency lain.

Jangan melakukan upgrade dependency secara membabi buta. Periksa changelog dan kompatibilitas versi terlebih dahulu. Hindari perubahan yang dapat merusak build Android atau fitur yang sudah berjalan.

---

# 3. ISSUE-20261211-01 — ANDROID EMULATOR GAGAL MENYELESAIKAN PROSES RUN

**Status:** IN_PROGRESS — diagnosis belum selesai  
**Prioritas:** CRITICAL  
**Platform:** Android Emulator  
**Tanggal laporan:** 11 Desember 2026

## 3.1 Gejala

Saat menjalankan `flutter run`, APK berhasil dibuat, tetapi setelah proses ADB timeout, instalasi tidak menunjukkan hasil selesai.

Gejala yang perlu diperiksa:

- Emulator tidak merespons perintah ADB.
- Perintah `force-stop` mengalami timeout.
- Instalasi APK tidak selesai atau tidak memberikan konfirmasi.
- Aplikasi tidak terbuka secara normal setelah `flutter run`.
- Kemungkinan proses emulator atau ADB mengalami hang.
- Kemungkinan aplikasi crash setelah instalasi harus diperiksa menggunakan logcat.

Semua poin tersebut adalah kemungkinan investigasi, bukan diagnosis final.

## 3.2 Pemeriksaan wajib

Lakukan pemeriksaan secara bertahap.

### A. Periksa koneksi ADB

Jalankan:

```powershell
adb devices -l
adb get-state
flutter devices
```

Periksa apakah emulator:
- Terdaftar sebagai `device`.
- Berstatus `offline`.
- Berstatus `unauthorized`.
- Tidak muncul sama sekali.

Jika ADB tidak dikenali, periksa lokasi Android SDK dan PATH. Jangan menganggap ADB tidak terpasang hanya karena satu terminal tidak mengenal perintahnya.

Gunakan lokasi ADB yang sudah terlihat pada output pengguna:

```powershell
C:\Users\ASUS\AppData\Local\Android\sdk\platform-tools\adb.exe
```

### B. Periksa kondisi emulator

Periksa:
- Apakah emulator sudah selesai boot.
- Apakah Android System UI merespons.
- Apakah penyimpanan emulator masih cukup.
- Apakah RAM dan CPU host mencukupi.
- Apakah ada proses emulator yang tidak merespons.
- Apakah perangkat virtual benar-benar tersambung ke ADB.

Jangan melakukan factory reset emulator sebagai langkah pertama.

### C. Periksa instalasi APK secara terpisah

Pastikan APK Debug memang tersedia:

```powershell
Test-Path .\build\app\outputs\flutter-apk\app-debug.apk
```

Jika emulator sudah siap, lakukan pemeriksaan instalasi secara terpisah menggunakan ADB.

Periksa package name aktual dari konfigurasi proyek. Jangan mengasumsikan package name tanpa verifikasi.

Gunakan perintah instalasi yang sesuai setelah emulator dinyatakan siap. Periksa kode keluar dan pesan ADB.

### D. Periksa apakah aplikasi berhasil dibuka

Setelah instalasi terkonfirmasi:
- Periksa daftar package.
- Jalankan aplikasi menggunakan package dan activity yang benar.
- Periksa apakah splash screen muncul.
- Periksa apakah aplikasi crash.
- Periksa logcat pada saat aplikasi dijalankan.

Gunakan:

```powershell
adb logcat
```

Saring log berdasarkan package atau tag Flutter bila diperlukan agar penyebab pertama mudah ditemukan.

### E. Bandingkan dengan Chrome

Jalankan Chrome secara terpisah untuk memastikan masalah hanya terjadi di Android atau juga di Web.

Jangan mengubah kode aplikasi jika bukti menunjukkan masalah hanya berada pada koneksi emulator atau ADB.

## 3.3 Kriteria selesai

Issue ini hanya dapat ditandai DONE jika:
- Emulator terdeteksi dengan benar oleh Flutter dan ADB.
- APK Debug berhasil dipasang.
- Aplikasi berhasil dibuka.
- UI MotoCare tampil.
- Tidak ada crash yang belum ditangani.
- Login dan session dapat diuji.
- Log pengujian disimpan dalam catatan progres.
- Pengujian Chrome tetap berhasil.

---

# 4. ISSUE-20261211-02 — SUPABASE PERMISSION DENIED PADA TABEL WORKSHOPS

**Status:** BLOCKED pada perubahan remote; investigasi kode tetap berjalan  
**Prioritas:** CRITICAL  
**Kode error:** `42501`  
**Tanggal laporan:** 11 Desember 2026

## 4.1 Bukti dari screenshot dashboard User

Dashboard menampilkan pesan:

```text
Gagal memuat bengkel:
PostgrestException(
  message: permission denied for table workshops,
  code: 42501,
  hint: Grant the required privileges to the current role:
  GRANT SELECT ON public.workshops TO authenticated;
)
```

Pesan tersebut muncul dua kali pada dashboard.

### Kesimpulan yang didukung bukti

- Aplikasi menampilkan UI MotoCare.
- Aplikasi telah mencapai tahap permintaan data bengkel ke Supabase/PostgREST.
- Permintaan terhadap tabel `public.workshops` ditolak karena masalah permission.
- Masalah ini bukan sekadar tampilan kosong.
- Tampilan error ganda perlu diperiksa dari sisi pemanggilan service dan widget.

## 4.2 Temuan audit sebelumnya

Catatan audit sebelumnya menyebut hasil pemeriksaan `has_table_privilege` dan `information_schema.role_table_grants` menunjukkan role `authenticated` tidak memiliki hak CRUD yang diperlukan pada beberapa tabel utama.

Tabel yang pernah dilaporkan bermasalah mencakup:
- `public.workshops`
- `public.profiles`
- `public.motorcycles`
- `public.service_requests`
- `public.bookings`
- `public.inventory_items`

Namun, Claude wajib memeriksa ulang keadaan remote sebelum membuat kesimpulan terbaru.

## 4.3 Pemeriksaan yang harus dilakukan

Periksa:
1. Table-level privileges untuk `authenticated`.
2. Hak SELECT pada `public.workshops`.
3. Hak akses tabel lain yang dipakai aplikasi.
4. RLS status pada setiap tabel.
5. Seluruh policy SELECT, INSERT, UPDATE, dan DELETE.
6. Apakah policy saling memperluas akses melalui OR.
7. Apakah query aplikasi menggunakan tabel dan kolom yang benar.
8. Apakah user memiliki sesi Supabase yang valid.
9. Apakah query mengirim filter dan relasi yang sesuai.

Jangan mengubah RLS hanya untuk menghilangkan error.

## 4.4 Aturan perubahan remote

Perubahan berikut wajib menunggu persetujuan pemilik proyek:
- GRANT.
- REVOKE.
- RLS policy.
- Migration remote.
- Function dan trigger.
- SECURITY DEFINER.
- Perubahan role atau authorization.

Sebelum meminta persetujuan, siapkan proposal yang memuat:
- Hasil pemeriksaan terbaru.
- Tabel dan operasi yang benar-benar diperlukan.
- SQL lengkap.
- Alasan setiap privilege.
- Dampak terhadap fitur.
- Risiko keamanan.
- Cara verifikasi.
- Rencana rollback.

Jangan memakai `GRANT ALL` secara membabi buta. Jangan menonaktifkan RLS. Jangan membuka tabel privat untuk seluruh pengguna.

## 4.5 Perbaikan sisi Flutter yang dapat dilakukan tanpa perubahan remote

- Pastikan error ditangani dengan benar.
- Jangan menampilkan pesan yang sama berulang.
- Tambahkan tombol Coba Lagi jika sesuai.
- Pastikan kegagalan query tidak disamarkan sebagai data kosong.
- Pastikan loading selesai ketika query gagal.
- Tampilkan pesan yang mudah dipahami pengguna.
- Catat detail teknis melalui debug log tanpa menampilkan credential.

---

# 5. ISSUE-20261211-03 — DASHBOARD USER MENAMPILKAN DATA KOSONG ATAU TIDAK BERHASIL DIMUAT

**Status:** IN_PROGRESS  
**Prioritas:** HIGH  
**Sumber:** Screenshot dashboard User tanggal 11 Desember 2026

## 5.1 Kondisi yang terlihat

Dashboard menampilkan:

### Ringkasan Perawatan
- Total Catatan: 0.
- Total Biaya: Rp0.
- Odometer Terakhir: Belum ada.
- Biaya Bulan Ini: Rp0.

### Pengingat
- Belum ada pengingat.
- Tombol Tambah Pengingat tersedia.

### Cari Bengkel
- Permintaan data gagal.
- Error `permission denied for table workshops`.
- Pesan error terlihat dua kali.

### Kendaraan Saya
- Muncul keterangan login untuk mengelola kendaraan.

### Riwayat Perawatan Terbaru
- Belum ada catatan perawatan.

## 5.2 Hal yang wajib diperiksa

Jangan langsung menganggap semua nilai 0 adalah kesalahan. Bedakan:

1. Pengguna memang belum memiliki data.
2. Query berhasil tetapi hasilnya kosong.
3. Query gagal karena permission.
4. Session pengguna belum tersedia.
5. User ID yang dipakai tidak sesuai.
6. Filter query salah.
7. Relasi tabel tidak sesuai.
8. Data masih berada di SQLite dan belum tersinkron ke Supabase.
9. Repository masih memakai sumber data lama.

Periksa sumber data setiap bagian dashboard secara terpisah.

## 5.3 Ringkasan perawatan

Periksa:
- Repository catatan perawatan.
- Relasi catatan dengan User.
- Perhitungan total catatan.
- Perhitungan biaya keseluruhan.
- Perhitungan biaya bulan berjalan.
- Pengambilan odometer terbaru.
- Penanganan ketika data kosong.
- Penanganan ketika query gagal.

Jangan menampilkan Rp0 sebagai hasil sukses apabila query sebenarnya gagal.

## 5.4 Pengingat

Periksa:
- Pengambilan data pengingat.
- Relasi pengingat dengan pengguna.
- Filter status pengingat.
- Tanggal dan zona waktu.
- Penambahan, pengeditan, penghapusan pengingat.
- Penyimpanan data.
- Pemulihan data setelah aplikasi dibuka kembali.

## 5.5 Kendaraan Saya

Periksa:
- Session Supabase.
- User ID yang digunakan.
- Query `motorcycles`.
- RLS dan table privileges.
- Tambah, edit, hapus kendaraan.
- Empty state dan error state.

Pastikan pesan login tidak muncul ketika pengguna sebenarnya sudah memiliki sesi valid.

## 5.6 Riwayat Perawatan

Periksa:
- Pengambilan data dari backend.
- Relasi kendaraan dan catatan servis.
- Filter berdasarkan pemilik.
- Urutan tanggal.
- Pagination.
- Total biaya dan odometer.
- Penanganan error dan retry.

## 5.7 Kriteria selesai

Dashboard dinyatakan berfungsi jika:
- Setiap bagian mengambil data dari sumber yang benar.
- Data nyata ditampilkan setelah berhasil disimpan.
- Data kosong memiliki empty state yang tepat.
- Kegagalan query menampilkan error, bukan nilai kosong palsu.
- Data tidak tertukar antara akun User.
- Setelah aplikasi ditutup dan dibuka lagi, data tetap tersedia.

---

# 6. ISSUE-20261211-04 — STATUS ONLINE/OFFLINE DAN SESSION

**Status:** IN_PROGRESS  
**Prioritas:** HIGH

Audit sebelumnya mencatat perbaikan pada `profile_screen.dart` agar kegagalan membaca profil tidak otomatis mengubah status menjadi `Offline (Lokal)` jika sesi Supabase masih valid.

Periksa ulang:
- Status autentikasi Supabase.
- Session restoration.
- Validitas access token.
- Refresh token.
- Koneksi internet.
- Kegagalan query profil.
- Fallback SQLite.
- Status online/offline pada dashboard dan profil.

Status koneksi dan status autentikasi harus dibedakan.

Jangan menganggap query gagal berarti pengguna offline. Jangan menganggap session tersimpan berarti server dapat diakses.

Tampilkan kondisi yang akurat:
- Online dan session valid.
- Offline tetapi memiliki session lokal.
- Belum login.
- Session kedaluwarsa.
- Server tidak dapat dijangkau.
- Query ditolak karena permission.

Pastikan tidak ada fallback lokal yang diam-diam membuat transaksi seolah-olah berhasil tersimpan online.

---

# 7. ISSUE-20261211-05 — LOKASI DAN PENCARIAN BENGKEL

**Status:** IN_PROGRESS  
**Prioritas:** HIGH

Audit sebelumnya mencatat OpenStreetMap dan Geolocator telah diintegrasikan. Dashboard dan peta harus diverifikasi ulang.

Periksa:
- Izin lokasi Android.
- Izin lokasi Chrome.
- Status GPS.
- Koordinat aktual pengguna.
- Koordinat bengkel dari Supabase.
- Fallback jika izin ditolak.
- Fallback jika GPS tidak tersedia.
- Lokasi default yang saat ini digunakan.
- Filter radius.
- Pencarian nama dan alamat.
- Pagination.
- Marker dan detail bengkel.
- Navigasi menggunakan OpenStreetMap Directions.

Screenshot terbaru belum membuktikan penyebab lokasi yang ditampilkan. Jangan menganggap lokasi default Jakarta pasti salah sebelum memeriksa kode dan kondisi GPS.

Jika GPS tidak tersedia, tampilkan pesan bahwa lokasi belum diperoleh dan berikan pilihan yang jelas. Jangan diam-diam menganggap lokasi default sebagai lokasi aktual pengguna.

---

# 8. ISSUE-20261211-06 — ERROR HANDLING DAN PESAN ERROR GANDA

**Status:** IN_PROGRESS  
**Prioritas:** HIGH

Screenshot menunjukkan error `workshops` tampil dua kali.

Audit:
- Berapa kali `searchWorkshops` dipanggil.
- Apakah dashboard dan widget anak memanggil service yang sama.
- Apakah FutureBuilder dibuat ulang karena rebuild.
- Apakah retry atau listener menyebabkan pemanggilan ganda.
- Apakah dua widget menampilkan error dari sumber yang sama.
- Apakah ada subscription yang tidak dibersihkan.

Periksa pula seluruh `catch` yang mengabaikan exception.

Audit sebelumnya sudah melaporkan penambahan error state pada:
- `owner_dashboard_screen.dart`
- `workshop_reports_screen.dart`
- `workshop_pdf_preview_screen.dart`
- `reports_screen.dart`
- `service_history_screen.dart`

Pastikan perbaikan tersebut masih ada dan berfungsi.

Standar error handling:
- Loading state.
- Empty state.
- Error state.
- Retry.
- Logging teknis.
- Pesan yang mudah dimengerti.
- Tidak ada exception yang ditelan diam-diam.
- Tidak ada error ganda untuk satu kegagalan yang sama.

---

# 9. ISSUE-20261211-07 — KOMPATIBILITAS GRADLE DAN PLUGIN KOTLIN

**Status:** INVESTIGATING  
**Prioritas:** MEDIUM

Peringatan dari `flutter run` menyebut:
- `package_info_plus`
- `share_plus`
- Kotlin Gradle Plugin (KGP)
- Restricted Java native method.

Tugas:
1. Audit versi dependency.
2. Periksa kompatibilitas Flutter SDK, Gradle, AGP, dan Kotlin.
3. Periksa changelog plugin.
4. Tentukan apakah ada versi stabil yang mendukung pendekatan Built-in Kotlin.
5. Buat perubahan hanya jika ada alasan dan bukti kompatibilitas.
6. Jalankan ulang build Android Debug dan seluruh test terkait.

Jangan menaikkan semua dependency sekaligus. Jangan mengubah versi Gradle/Kotlin hanya untuk menghilangkan warning tanpa memeriksa dampaknya.

Peringatan ini bukan diagnosis utama untuk masalah ADB timeout.

---

# 10. PEMERIKSAAN SELURUH FITUR USER DAN OWNER

Setelah masalah kritis di atas ditangani, lanjutkan audit dan implementasi seluruh fitur.

## 10.1 Fitur User

- [ ] Registrasi dan login Supabase.
- [ ] Session restoration.
- [ ] Pemilihan mode User.
- [ ] Profil pengguna.
- [ ] Kendaraan Saya.
- [ ] Tambah, edit, dan hapus kendaraan.
- [ ] Ringkasan perawatan.
- [ ] Riwayat perawatan.
- [ ] Pengingat servis.
- [ ] Cari Bengkel.
- [ ] Peta dan GPS.
- [ ] Detail bengkel.
- [ ] Laporan kerusakan.
- [ ] Upload foto kerusakan.
- [ ] Chat dengan Owner.
- [ ] Melihat stok sparepart yang dipublikasikan.
- [ ] Booking bengkel.
- [ ] Melihat dan menyetujui estimasi.
- [ ] Memantau status perbaikan.
- [ ] Melihat laporan hasil perbaikan.
- [ ] Melihat invoice.
- [ ] Melihat riwayat servis.
- [ ] Menerima notifikasi.

## 10.2 Fitur Owner

- [ ] Registrasi dan login.
- [ ] Pemilihan mode Owner yang tervalidasi.
- [ ] Profil bengkel.
- [ ] Lokasi bengkel.
- [ ] Menerima laporan kerusakan.
- [ ] Melihat foto laporan.
- [ ] Chat dengan User.
- [ ] Mengelola booking.
- [ ] Menerima atau menolak booking.
- [ ] Mengajukan reschedule.
- [ ] Membuat estimasi biaya.
- [ ] Menambahkan item estimasi.
- [ ] Mengelola revisi estimasi.
- [ ] Mengelola status pengerjaan.
- [ ] Mengelola sparepart dan inventaris.
- [ ] Transaksi stok masuk dan keluar.
- [ ] Mengelola penggunaan sparepart.
- [ ] Mengunggah bukti perbaikan.
- [ ] Membuat laporan hasil perbaikan.
- [ ] Membuat invoice.
- [ ] Laporan bengkel.
- [ ] Export laporan jika sudah sesuai spesifikasi.
- [ ] Notifikasi.

## 10.3 Integrasi User–Owner

Fitur tidak dianggap selesai hanya karena UI masing-masing role sudah tersedia.

Pastikan kedua role menggunakan record transaksi yang sama.

Alur utama yang wajib diuji:

1. User mendaftar dan login.
2. Owner mendaftar dan membuat profil bengkel.
3. User mencari bengkel.
4. User membuat laporan kerusakan.
5. Owner menerima laporan yang sama.
6. User dan Owner dapat berkomunikasi.
7. User membuat booking.
8. Owner merespons booking.
9. Owner mengirim estimasi.
10. User menyetujui atau menolak estimasi.
11. Owner mengelola pengerjaan.
12. User melihat status perbaikan.
13. Owner menerbitkan laporan hasil perbaikan.
14. Invoice dapat dilihat User.
15. Riwayat servis terhubung dengan kendaraan User.

Gunakan dua akun nyata yang berbeda untuk membuktikan akses dan sinkronisasi.

---

# 11. KEAMANAN DAN PERLINDUNGAN DATA

Aturan berikut tidak boleh dilanggar:

- Jangan menonaktifkan RLS.
- Jangan menggunakan `GRANT ALL` tanpa analisis.
- Jangan membuka tabel privat secara luas.
- Jangan mempercayai role dari metadata klien.
- Jangan mempercayai user_id yang dikirim klien tanpa validasi.
- Jangan menyimpan service_role key pada Flutter.
- Jangan mencatat password, token, atau secret di log/dokumentasi.
- Jangan menghapus SQLite lama.
- Jangan menghapus database, migration, bucket, backup, atau data pengguna.
- Jangan mengubah struktur database remote tanpa persetujuan.
- Jangan memigrasikan data nyata tanpa backup dan persetujuan.
- Jangan membuat Release APK/AAB sebelum pemilik memberi izin.

SQLite lama harus dipertahankan sampai migrasi dan validasi data benar-benar disetujui dan terbukti aman.

---

# 12. URUTAN PRIORITAS PEKERJAAN

Urutan kerja wajib:

| Prioritas | Pekerjaan | Status awal |
|---|---|---|
| P0 | Diagnosis ADB dan Android Emulator | IN_PROGRESS |
| P0 | Instalasi dan pembukaan APK Debug | IN_PROGRESS |
| P0 | Supabase `workshops` error 42501 | BLOCKED pada perubahan remote |
| P0 | Verifikasi privilege tabel `authenticated` | BLOCKED menunggu persetujuan perubahan |
| P1 | Dashboard User dan data kosong/error | IN_PROGRESS |
| P1 | Session dan status Online/Offline | IN_PROGRESS |
| P1 | Error handling dan error ganda | IN_PROGRESS |
| P1 | GPS dan Cari Bengkel | IN_PROGRESS |
| P2 | Fitur User dan Owner | BELUM DIVERIFIKASI seluruhnya |
| P2 | Booking, estimasi, stok, dan invoice | BELUM DIVERIFIKASI seluruhnya |
| P2 | Realtime, Storage, dan notifikasi | BELUM DIVERIFIKASI seluruhnya |
| P3 | Kompatibilitas Gradle dan plugin Kotlin | INVESTIGATING |
| P3 | Pengujian end-to-end dua akun | BELUM SELESAI |
| P3 | Regression test Android dan Chrome | BELUM SELESAI |

Status harus berubah mengikuti bukti aktual, bukan asumsi.

---

# 13. STANDAR PENGUJIAN

Setelah setiap perbaikan, jalankan pengujian yang relevan.

## 13.1 Pemeriksaan Flutter

```powershell
flutter pub get
flutter analyze
flutter test
```

Catat:
- Jumlah test yang lulus.
- Jumlah test yang gagal.
- Error analyze.
- Warning.
- Info lint yang memang sudah ada.
- File yang berubah.

## 13.2 Pemeriksaan Android

```powershell
flutter devices
adb devices -l
flutter run -d emulator-5554
```

Gunakan device ID aktual jika berubah.

Pastikan:
- APK berhasil dibuat.
- APK berhasil di-install.
- Aplikasi benar-benar terbuka.
- UI muncul.
- Tidak crash.
- Login dapat diuji.
- Fitur dapat digunakan.

Build sukses saja tidak cukup.

## 13.3 Pemeriksaan Chrome

Jalankan Chrome menggunakan perintah debug yang sesuai.

Pastikan:
- UI tampil.
- Tidak ada white screen.
- Login dan session dapat diuji.
- Supabase dapat diakses.
- Tidak ada error JavaScript kritis.
- Fitur utama dapat digunakan.

## 13.4 Pengujian Supabase

Gunakan akun User dan Owner berbeda.

Verifikasi:
- Insert.
- Select.
- Update.
- Delete jika diizinkan.
- RLS.
- Storage.
- Realtime.
- Relasi transaksi.
- Akses yang seharusnya ditolak.

Jangan menganggap test mock repository sebagai bukti integrasi Supabase live.

---

# 14. ATURAN PEMBARUAN PROGRESS TRACKER DAN WORKSPACE

Bagian ini wajib dipatuhi pada setiap sesi Claude Code.

## 14.1 Setelah membaca dokumen

Periksa:
- Kondisi terbaru repository.
- Git status dan diff.
- Issue yang belum selesai.
- Hasil pengujian terakhir.
- Perubahan yang belum dicatat.

## 14.2 Setelah menemukan masalah baru

Tambahkan ke dokumen ini dengan format:

```text
## ISSUE-YYYYMMDD-XX — Judul masalah

Status:
Prioritas:
Tanggal:
Platform:
Bukti:
Gejala:
Akar penyebab:
File terkait:
Rencana perbaikan:
Hasil perbaikan:
Hasil pengujian:
Pekerjaan tersisa:
```

Jangan mengarang akar penyebab. Jika belum diketahui, tulis `BELUM DIKETAHUI — MENUNGGU DIAGNOSIS`.

## 14.3 Setelah melakukan perbaikan

Perbarui:
- Status issue.
- File yang berubah.
- Penjelasan perubahan.
- Hasil test.
- Bukti perilaku aktual.
- Risiko atau dampak.
- Pekerjaan berikutnya.

## 14.4 Sinkronisasi wajib

Setelah ada progres penting, sinkronkan:
- `MotoCare_Audit_dan_Perbaikan.md`
- `WORKSPACE.md`
- `context/05_PROJECT_PROGRESS_TRACKER.md`

Ketiganya tidak boleh saling bertentangan.

Jangan menghapus riwayat progres yang masih relevan. Tambahkan entri baru dan tandai status lama sebagai sudah diperbarui bila perlu.

## 14.5 Status pekerjaan

Gunakan:
- `BELUM DIKERJAKAN`
- `SEDANG DIKERJAKAN`
- `TERKENDALA`
- `SIAP DIUJI`
- `SEDANG DIUJI`
- `SELESAI`
- `DITUNDA`

`SELESAI` hanya boleh digunakan apabila ada bukti implementasi dan pengujian yang sesuai.

---

# 15. DEFINITION OF DONE — TARGET AKHIR

MotoCare baru dapat dinyatakan selesai apabila:

1. Aplikasi berhasil berjalan di Android Emulator.
2. Aplikasi berhasil berjalan di Chrome sesuai target platform.
3. Login, registrasi, logout, dan session bekerja.
4. User dan Owner dapat menggunakan mode masing-masing.
5. Supabase menjadi sumber data online untuk transaksi bersama.
6. Dashboard menampilkan data yang benar.
7. Cari Bengkel, GPS, dan peta berfungsi.
8. Fitur kendaraan, perawatan, dan pengingat berfungsi.
9. Laporan kerusakan dan chat berjalan.
10. Booking dan estimasi dapat digunakan.
11. Pengelolaan pekerjaan, stok, dan sparepart berjalan.
12. Laporan hasil perbaikan dan invoice dapat dilihat.
13. Storage dan Realtime berjalan sesuai izin.
14. RLS mencegah akses yang tidak sah.
15. Pengujian dua akun nyata berhasil.
16. `flutter analyze` tidak memiliki error kritis.
17. `flutter test` lulus.
18. Tidak ada regression pada fitur lama.
19. Dokumentasi audit, workspace, dan tracker konsisten.
20. Semua klaim selesai memiliki bukti.

**Penting:** Jangan membuat Release APK/AAB sebelum pemilik proyek memberikan persetujuan eksplisit.

---

# 16. CATATAN SESI TERBARU — 11 DESEMBER 2026

## Bukti terbaru

- Screenshot dashboard User menunjukkan UI berhasil tampil.
- Dashboard menampilkan error `permission denied for table workshops`, kode `42501`.
- Pesan error terlihat dua kali.
- Ringkasan perawatan menampilkan angka nol dan odometer belum tersedia.
- Pengingat menampilkan empty state.
- Riwayat perawatan menampilkan empty state.
- Output `flutter run` menunjukkan build Debug berhasil.
- ADB `force-stop` mengalami timeout.
- Output berhenti pada tahap instalasi APK.
- Peringatan Java restricted method dan Kotlin Gradle Plugin muncul.
- Belum ada bukti dari sesi terbaru bahwa aplikasi berhasil terpasang dan terbuka di emulator.

## Status saat catatan dibuat

| Area | Status |
|---|---|
| Flutter Debug build | BERHASIL |
| Android ADB | BELUM STABIL / PERLU DIAGNOSIS |
| APK Debug install | BELUM TERKONFIRMASI |
| Aplikasi Android terbuka | BELUM TERKONFIRMASI |
| Dashboard User | UI tampil, data bengkel error |
| Supabase workshops | ERROR 42501 |
| Table-level GRANT | MENUNGGU PERSETUJUAN |
| Chrome | Pernah berhasil boot, perlu regression test |
| Flutter test | Riwayat terakhir 352/352 lulus, perlu verifikasi ulang |
| Flutter analyze | Riwayat terakhir 0 error/0 warning, 32 info pre-existing, perlu verifikasi ulang |
| Pengujian dua akun | BELUM SELESAI |

**Instruksi akhir:** Gunakan dokumen ini sebagai daftar pekerjaan aktif. Kerjakan dari prioritas tertinggi, perbaiki akar masalah, lakukan pengujian, dan selalu perbarui dokumen audit, WORKSPACE, serta Project Progress Tracker. Jangan berhenti setelah membuat laporan atau rencana.