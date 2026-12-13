# ISSUES_SOLUTION.md

# Panduan Investigasi dan Perbaikan Login Supabase serta File Environment Flutter Web --- MotoCare

**Project:** `D:\CODE\MotoCare`\
**Platform pengujian utama:** Flutter Web (Chrome)\
**Perintah:** `flutter run -d chrome`\
**Prioritas:** Tinggi

Dokumen ini mempertahankan issue login SQLite/Supabase sebelumnya dan
menambahkan issue baru terkait file `.env` yang tidak ditemukan. Claude
Code harus membaca seluruh dokumen ini sebelum melakukan perubahan.

------------------------------------------------------------------------

# BAGIAN A --- ISSUE SEBELUMNYA: LOGIN HARUS MENGGUNAKAN SUPABASE, BUKAN DATABASE LOKAL

## A1. Gejala

Saat login menggunakan akun yang dibuat melalui **Supabase Dashboard →
Authentication → Users**, muncul:

``` text
Bad state: databaseFactory not initialized
databaseFactory is only initialized when using sqflite. When using 'sqflite_common_ffi'
You must call `databaseFactory = databaseFactoryFfi;` before using global openDatabase API
```

Pesan tersebut menunjukkan adanya pemanggilan SQLite tanpa factory yang
sesuai untuk platform. Ini belum membuktikan bahwa autentikasi Supabase
gagal. Bisa jadi login Supabase sudah berjalan, lalu aplikasi memanggil
SQLite saat membaca profil, role, session, repository, atau membuka
halaman berikutnya.

Jangan langsung menganggap akun Supabase salah. Jangan asal menambahkan
`databaseFactory = databaseFactoryFfi`: factory tersebut bukan solusi
untuk Chrome.

## A2. Tujuan

Pastikan autentikasi MotoCare menggunakan Supabase sebagai sumber
kebenaran:

-   Login, registrasi, logout, dan pemulihan sesi: Supabase Auth.
-   Profil pengguna: tabel profil di Supabase.
-   Role dan membership: divalidasi dari backend Supabase.
-   Data fitur online: repository Supabase.
-   SQLite lokal hanya dipakai oleh fitur yang memang masih
    membutuhkannya, bukan untuk memvalidasi akun online.

Akun yang dibuat melalui Supabase Dashboard harus dapat digunakan selama
akun aktif, password benar, konfigurasi Auth sesuai, serta profil dan
akses yang diwajibkan aplikasi tersedia.

## A3. Investigasi wajib

Baca `WORKSPACE.md`, `MAIN_INSTRUCTIONS.md`, dan dokumentasi proyek.
Periksa source code aktual, jangan hanya mengandalkan catatan lama.

Audit:

1.  `lib/main.dart` dan urutan inisialisasi.
2.  Inisialisasi Supabase dan konfigurasi environment.
3.  Login screen, AuthService/AuthRepository, serta error handling.
4.  Auth state listener, session restoration, logout, dan navigasi.
5.  Profile repository/service.
6.  Role, membership, dan pemilihan mode User/Owner.
7.  Semua penggunaan `DatabaseHelper`, `openDatabase()`,
    `getDatabasesPath()`, `databaseFactory`, `databaseFactoryFfi`,
    `sqfliteFfiInit()`, serta repository SQLite.
8.  Provider, controller, dependency injection, constructor, dan
    inisialisasi dashboard yang mungkin membuka SQLite.
9.  `pubspec.yaml` dan `pubspec.lock`, termasuk paket `sqflite`,
    `sqflite_common_ffi`, dan implementasi Web jika ada.

Temukan pemanggilan SQLite **pertama** yang terjadi selama atau setelah
login. Gunakan stack trace dan telusuri rantai pemanggil sampai ke
sumber kode. Tentukan apakah error terjadi sebelum login Supabase,
setelah hasil login, saat mengambil profil/membership, saat memulihkan
session, atau saat membuka halaman tujuan.

## A4. Tentukan solusi berdasarkan bukti

### Pilihan A --- SQLite tidak diperlukan untuk login Web

Jika login, profil, session, role, dan data yang diperlukan sudah
tersedia melalui Supabase:

-   Pisahkan autentikasi dari inisialisasi database lokal.
-   Hilangkan pemanggilan SQLite yang tidak diperlukan dari alur login
    Web.
-   Pastikan profil dan membership dibaca dari Supabase.
-   Periksa constructor/provider yang membuka SQLite secara otomatis.
-   Jangan menghapus SQLite dari aplikasi secara keseluruhan.

Prioritaskan pendekatan ini jika MotoCare memang menggunakan Supabase
sebagai backend online.

### Pilihan B --- Fitur tertentu memang membutuhkan SQLite di Chrome

Jika audit membuktikan SQLite masih diperlukan di Web:

-   Evaluasi `sqflite_common_ffi_web`.
-   Gunakan `databaseFactoryFfiWeb` untuk Web, bukan
    `databaseFactoryFfi`.
-   Jalankan setup resmi paket dan pastikan aset Web yang diperlukan
    tersedia.
-   Inisialisasi factory sebelum pemanggilan `openDatabase()` pertama.
-   Periksa batasan penyimpanan dan koneksi paket Web.
-   Jangan mengubah perilaku SQLite Android tanpa alasan dan pengujian.

Jangan menambahkan paket Web hanya untuk menutupi pemanggilan SQLite
yang seharusnya tidak terjadi saat login online.

## A5. Alur login yang diharapkan

``` text
Email dan password
       |
       v
   Supabase Auth
       |
   Kredensial valid?
     /       \
   Tidak      Ya
    |          |
Tampilkan   Ambil session
 error         |
               v
       Ambil profil dari
          Supabase
               |
               v
       Validasi role dan
       membership backend
               |
               v
     Satu halaman Splash
      + Mode Selection
               |
               v
      Dashboard sesuai
       akses pengguna
```

Ketentuan:

-   Jangan menggunakan tabel `users` lokal sebagai sumber kebenaran
    login online.
-   Jangan menentukan role hanya dari metadata client.
-   Login berhasil tidak otomatis berarti profil atau membership
    tersedia.
-   Jika profil/membership tidak ditemukan, tampilkan penanganan yang
    jelas; jangan membuat data palsu atau memberi akses otomatis.
-   Pertahankan satu halaman gabungan Splash Screen + Mode Selection.

## A6. Periksa konfigurasi Supabase

-   Pastikan URL dan anon/publishable key berasal dari environment yang
    benar.
-   Pastikan Supabase client diinisialisasi sebelum digunakan.
-   Pastikan login menggunakan `signInWithPassword` atau implementasi
    resmi yang sesuai.
-   Periksa Redirect URL bila alur yang digunakan membutuhkannya.
-   Pastikan akun aktif dan kredensial sesuai.
-   Periksa apakah profil serta membership yang diwajibkan aplikasi
    tersedia.
-   Jika pengambilan profil gagal, periksa izin tabel dan RLS.

**Keamanan:** jangan pernah memasukkan `service_role` key ke Flutter.
Jangan menonaktifkan RLS, menggunakan `GRANT ALL`, atau mengubah
privilege, policy, schema, Storage, maupun konfigurasi keamanan remote
tanpa proposal dan persetujuan pemilik proyek.

------------------------------------------------------------------------

# BAGIAN B --- ISSUE BARU: FILE `.env` TIDAK DITEMUKAN SAAT `flutter run -d chrome`

## B1. Gejala terbaru

Perintah:

``` powershell
PS D:\CODE\MotoCare> flutter run -d chrome
```

Menghasilkan:

``` text
Flutter failed to copy D:\CODE\MotoCare\.env to D:\CODE\MotoCare\build\flutter_assets\.env due to source location error. The file or directory could not be found.

PathNotFoundException: Cannot open file, path = 'D:\CODE\MotoCare\.env' (OS Error: The system cannot find the file specified, errno = 2)

Error detected in pubspec.yaml:
No file or variants found for asset: .env.

Failed to compile application.
```

Informasi tambahan dari pemilik proyek:

-   Claude Code sebelumnya membuat/menyalin file `.env.local` menjadi
    file bernama `.env`.
-   Flutter mengeluhkan file `.env` tidak ditemukan di root proyek.
-   Konfigurasi saat ini tampaknya mengharapkan asset bernama `.env`,
    bukan `.env.local`.
-   Tujuan pengguna adalah agar saat menjalankan Chrome, aplikasi
    membaca konfigurasi environment dari `.env` yang benar.

## B2. Kemungkinan penyebab yang harus diperiksa

Jangan langsung membuat file kosong. Periksa bukti di filesystem dan
konfigurasi:

1.  Apakah `D:\CODE\MotoCare\.env.local` benar-benar ada?
2.  Apakah `D:\CODE\MotoCare\.env` ada?
3.  Apakah file sebenarnya bernama `.env.local.txt` atau `.env.txt`
    karena ekstensi tersembunyi Windows?
4.  Apakah Claude Code menyalin file ke folder yang salah?
5.  Apakah file `.env` terhapus, dipindah, atau diabaikan oleh Git?
6.  Apakah `pubspec.yaml` mendeklarasikan `.env` sebagai asset?
7.  Apakah kode menggunakan `dotenv.load(fileName: '.env')`,
    `dotenv.load(fileName: '.env.local')`, atau nama lain?
8.  Apakah nama file yang dideklarasikan di `pubspec.yaml` sama persis
    dengan nama file yang dimuat di kode?
9.  Apakah perintah copy sebelumnya gagal atau hanya membuat file di
    lokasi berbeda?
10. Apakah ada script/build task yang menghapus `.env` saat
    `flutter clean` atau sebelum `flutter run`?

Periksa juga status Git dan `.gitignore` agar file rahasia tidak ikut
ter-commit.

## B3. Solusi yang diharapkan

Untuk konfigurasi saat ini, jika source `.env.local` tersedia dan memang
berisi konfigurasi yang benar, buat salinan di root proyek dengan nama
tepat:

``` text
D:\CODE\MotoCare\.env
```

Artinya:

-   `.env.local` tetap dipertahankan.
-   `.env` dibuat sebagai salinan dari `.env.local`.
-   Jangan rename atau menghapus `.env.local`.
-   Jangan membuat `.env` kosong.
-   Jangan mengarang nilai environment.
-   Jangan menimpa `.env` yang sudah ada tanpa membandingkan isinya dan
    membuat backup bila perlu.
-   Pastikan file benar-benar berada di root proyek, sejajar dengan
    `pubspec.yaml`.

Contoh perintah PowerShell setelah memverifikasi file sumber:

``` powershell
Set-Location D:\CODE\MotoCare
Test-Path .env.local
Test-Path .env
Copy-Item .env.local .env
Test-Path .env
```

Jalankan `Copy-Item` hanya jika `.env.local` terbukti ada dan `.env`
belum ada atau pemilik proyek menyetujui penggantian setelah isi
diperiksa. Jangan tampilkan nilai rahasia `.env` di output terminal,
laporan, chat, atau dokumentasi.

## B4. Sinkronkan nama asset dan nama file yang dibaca

Periksa `pubspec.yaml`. Jika aplikasi memang menggunakan `.env`,
deklarasi asset harus sesuai, misalnya:

``` yaml
flutter:
  assets:
    - .env
```

Periksa kode inisialisasi dotenv. Jika konfigurasi yang dimaksud adalah
`.env`, kode harus memuat nama yang sama, misalnya:

``` dart
await dotenv.load(fileName: '.env');
```

Jangan mengubah salah satu nama secara terpisah. `pubspec.yaml`, file
fisik, dan `dotenv.load()` harus konsisten.

Perhatikan indentasi YAML. Jangan membuat dua blok `flutter:` atau dua
deklarasi `assets:` yang saling bertentangan. Gabungkan dengan deklarasi
asset yang sudah ada.

Jika proyek sebenarnya ingin menggunakan `.env.local` secara langsung,
semua referensi harus diselaraskan secara konsisten. Namun, berdasarkan
kebutuhan pemilik proyek saat ini, target runtime yang diminta adalah
file `.env` hasil salinan `.env.local`.

## B5. Keamanan environment

-   `.env` dan `.env.local` harus masuk `.gitignore` jika berisi nilai
    rahasia atau konfigurasi lokal.
-   Sediakan `.env.example` tanpa nilai rahasia agar struktur variabel
    tetap terdokumentasi.
-   Jangan pernah memasukkan Supabase `service_role` key ke aplikasi
    Flutter, file asset Web, atau variabel yang dikirim ke browser.
-   Supabase URL dan anon/publishable key dapat digunakan di client
    sesuai desain Supabase, tetapi akses data tetap wajib dilindungi
    RLS.
-   Ingat: asset `.env` pada Flutter Web akan tersedia bagi browser
    setelah dibangun. Jangan menaruh password database, service-role
    key, secret API server, atau kredensial privat di dalamnya.
-   Jangan mencetak seluruh isi `.env` saat debugging. Cukup periksa
    nama variabel dan apakah nilainya tersedia, dengan nilai disamarkan.
-   Jangan mengunggah `.env` ke Git, Library, screenshot, log, atau
    laporan.

## B6. Penanganan jika `.env.local` tidak ditemukan

Jika `.env.local` tidak ada:

1.  Jangan membuat `.env` kosong.
2.  Cari file environment yang memang digunakan proyek, misalnya
    `.env.example`, file konfigurasi lokal, atau dokumentasi setup.
3.  Jangan menyalin `.env.example` menjadi `.env` lalu menganggap
    konfigurasi sudah valid.
4.  Laporkan nama file yang ditemukan tanpa menampilkan isinya.
5.  Minta pemilik proyek menyediakan atau memulihkan file environment
    yang benar.
6.  Jangan mengarang Supabase URL atau key.

## B7. Verifikasi setelah perbaikan

Setelah file dan konfigurasi diselaraskan:

``` powershell
Set-Location D:\CODE\MotoCare
Test-Path .env
flutter pub get
flutter clean
flutter pub get
flutter run -d chrome
```

Catatan: `flutter clean` menghapus hasil build, bukan file `.env` di
root proyek. Pastikan `.env` tetap ada setelah clean sebelum menjalankan
Flutter.

Verifikasi: - `Test-Path .env` menghasilkan `True`. - File `.env` berada
sejajar dengan `pubspec.yaml`. - `pubspec.yaml` mendeklarasikan `.env`
satu kali dengan indentasi benar. - Kode dotenv membaca `.env`, bukan
nama lain yang tidak sesuai. - Flutter berhasil memasukkan asset
`.env`. - Tidak ada nilai rahasia yang dicetak ke terminal. - Aplikasi
Chrome berhasil melewati inisialisasi environment dan membuka halaman
login.

------------------------------------------------------------------------

# BAGIAN C --- PENGUJIAN TERPADU DAN KRITERIA SELESAI

## C1. Urutan kerja yang disarankan

1.  Baca `WORKSPACE.md`, `MAIN_INSTRUCTIONS.md`, dokumentasi terkait,
    dan file issue ini.
2.  Periksa keberadaan `.env.local`, `.env`, serta konfigurasi
    `pubspec.yaml` dan dotenv. Jangan tampilkan isi rahasia.
3.  Perbaiki file environment terlebih dahulu agar aplikasi dapat
    dikompilasi.
4.  Jalankan Chrome dan pastikan konfigurasi Supabase berhasil
    diinisialisasi.
5.  Lanjutkan investigasi error `databaseFactory not initialized`.
6.  Pastikan login, session, profil, role, dan membership memakai
    Supabase.
7.  Uji alur login dengan akun yang dibuat melalui Supabase Dashboard.
8.  Uji Android Emulator untuk memastikan SQLite native tidak rusak.
9.  Jalankan analisis dan test suite.
10. Perbarui dokumentasi proyek.

## C2. Perintah pengujian

``` powershell
Set-Location D:\CODE\MotoCare
Test-Path .env
flutter pub get
flutter analyze
flutter test
flutter run -d chrome
```

Jika perlu membersihkan build:

``` powershell
flutter clean
flutter pub get
Test-Path .env
flutter run -d chrome
```

Jangan menjalankan `flutter build apk --release` atau membuat AAB.

## C3. Kriteria selesai

Issue environment dinyatakan selesai hanya jika: - File `.env`
benar-benar ada di root proyek. - File dibuat dari sumber konfigurasi
yang benar, bukan file kosong atau nilai rekaan. - Asset declaration dan
dotenv loader konsisten. - `flutter run -d chrome` tidak lagi gagal
karena asset `.env` hilang. - Tidak ada secret server-side yang
terekspos ke Flutter Web.

Issue login dinyatakan selesai hanya jika: - Login memakai Supabase
Auth. - Profil, role, dan membership dibaca/divalidasi dari backend. -
Tidak ada ketergantungan SQLite lokal yang tidak perlu pada alur login
Web. - Error `databaseFactory not initialized` tidak muncul. - Session
restoration dan navigasi berhasil. - Android Emulator diuji dan SQLite
native tetap berfungsi.

## C4. Laporan akhir Claude Code

Laporkan secara terpisah:

**Issue environment** 1. File environment apa yang ditemukan (nama dan
lokasi saja). 2. Apakah `.env` dibuat dari `.env.local`. 3. Apakah
`.env` sebelumnya sudah ada dan apakah ada backup. 4. Perubahan pada
`pubspec.yaml` dan kode dotenv. 5. Hasil `flutter run -d chrome`.

**Issue login** 1. Akar penyebab pemanggilan SQLite. 2. File/fungsi yang
diperbaiki. 3. Bukti bahwa autentikasi memakai Supabase. 4. Hasil
pengambilan profil, role, dan membership. 5. Hasil session restoration.
6. Hasil uji Android Emulator.

**Kualitas** 1. Hasil `flutter analyze`. 2. Jumlah test lulus/gagal. 3.
Masalah yang belum terselesaikan.

Jangan menulis nilai `.env`, token, password, anon key, atau kredensial
apa pun dalam laporan.

------------------------------------------------------------------------

# BAGIAN D --- BATASAN DAN INSTRUKSI KERJA

-   Jangan menghapus SQLite, backup, model, atau migrasi yang masih
    diperlukan.
-   Jangan mengubah fitur yang tidak terkait.
-   Jangan mengubah schema, RLS, policy, privilege, Storage, atau fungsi
    Supabase tanpa persetujuan.
-   Jangan menggunakan `GRANT ALL` atau menonaktifkan RLS.
-   Jangan memasukkan `service_role` key ke aplikasi Flutter.
-   Jangan membuat akun/data dummy untuk menyamarkan masalah.
-   Jangan melewati validasi role dan membership.
-   Jangan menghapus `.env.local`.
-   Jangan menghapus atau menimpa `.env` yang sudah ada tanpa memeriksa
    dan mengamankan salinannya.
-   Jangan mencetak isi file environment.
-   Jangan membuat Release APK/AAB.
-   Jangan menandai issue selesai sebelum pengujian benar-benar
    dilakukan.

**Instruksi utama:** lakukan investigasi dan perbaikan langsung
berdasarkan source code dan kondisi filesystem aktual. Pertahankan
seluruh solusi dan batasan dari issue login sebelumnya. Perbaiki issue
`.env` yang baru tanpa menghilangkan atau mengganti issue
`databaseFactory`/Supabase login. Jika file sumber environment tidak
tersedia atau perubahan Supabase remote diperlukan, berhenti pada bagian
tersebut dan minta informasi/persetujuan yang diperlukan.
