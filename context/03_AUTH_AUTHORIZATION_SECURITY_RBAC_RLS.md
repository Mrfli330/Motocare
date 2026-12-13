# MotoCare — Authentication, Authorization, RBAC, RLS & Security

**Tujuan:** memastikan identitas, role, akses data, file, dan transaksi User–Owner terlindungi.  
**Platform:** Flutter + Supabase Auth/PostgreSQL/Storage/Realtime

## 1. Istilah dan pemisahan tanggung jawab

- **Authentication (AuthN):** memastikan siapa yang sedang login.
- **Authorization (AuthZ):** menentukan tindakan/data yang boleh diakses.
- **RBAC:** akses berdasarkan role, misalnya User atau Owner.
- **RLS:** kebijakan PostgreSQL yang membatasi baris data yang dapat dibaca/diubah.
- **Storage policies:** membatasi operasi file di `storage.objects`.
- **Session management:** menjaga sesi login dan logout secara aman.

Menyembunyikan tombol di UI bukan mekanisme keamanan. Semua otorisasi harus ditegakkan di backend.

## 2. Authentication dengan Supabase Auth

- Gunakan Supabase Auth untuk registrasi, login, logout, refresh session, dan reset password.
- Gunakan `auth.users.id` sebagai identitas akun.
- Simpan profil aplikasi di tabel `profiles` dengan relasi ke `auth.users`.
- Jangan menyimpan password plaintext atau membuat sistem password kedua.
- Jangan mempercayai email/role dari input client sebagai bukti otorisasi.
- Tangani email verification sesuai konfigurasi project.
- Tangani session expired, refresh failure, offline, dan logout.
- Jangan log access token, refresh token, password, atau secret.

### Akun lama SQLite
Audit cara login lama. Jangan memindahkan password plaintext ke PostgreSQL. Jika password lama tidak dapat dipindahkan ke Supabase Auth secara aman, rancang aktivasi ulang/reset password dan jelaskan dampaknya sebelum mengubah alur pengguna.

## 3. Role dan membership

Role aplikasi yang disepakati:
- `user`: pemilik motor.
- `owner`: pemilik/pengelola bengkel.

Jika satu akun dapat memiliki lebih dari satu role atau mengelola beberapa bengkel, modelkan membership secara eksplisit. Jangan mengasumsikan satu Owner hanya memiliki satu bengkel tanpa memeriksa kebutuhan dan data lama.

Rancangan:
- `profiles`: identitas dan data profil.
- `workshops`: data bengkel.
- `workshop_members`: relasi profile dengan bengkel, role/permission keanggotaan, status aktif.

Jangan izinkan user menaikkan role menjadi Owner melalui update profil biasa. Pembuatan/penetapan membership Owner harus melalui alur yang tervalidasi dan tidak dapat dipalsukan oleh client.

## 4. Matriks akses tingkat produk

| Resource | User | Owner |
|---|---|---|
| Profil pribadi | Baca/ubah milik sendiri | Baca/ubah milik sendiri |
| Kendaraan | Milik sendiri | Hanya bila dibutuhkan untuk transaksi bengkel yang berwenang |
| Profil bengkel | Baca yang tersedia | Kelola bengkel yang menjadi anggota berwenang |
| Laporan kerusakan | Buat dan baca laporan sendiri | Baca/tanggapi laporan yang ditujukan ke bengkel sendiri |
| Chat | Percakapan yang diikuti | Percakapan yang diikuti |
| Inventory | Baca ketersediaan yang dipublikasikan | Kelola inventory bengkel sendiri |
| Booking | Buat dan baca booking sendiri | Kelola booking bengkel sendiri |
| Estimasi | Baca dan setujui/tolak estimasi sendiri | Buat/kelola estimasi bengkel sendiri |
| Status perbaikan | Baca transaksi sendiri | Perbarui transaksi bengkel sendiri |
| Repair report/invoice | Baca milik sendiri | Buat/baca transaksi bengkel sendiri |
| Notifikasi | Milik sendiri | Milik sendiri |

Tabel ini adalah matriks konseptual. Setiap policy harus disesuaikan dengan schema final dan aturan bisnis.

## 5. Prinsip RLS

Aktifkan RLS pada semua tabel yang dapat diakses client. Untuk setiap tabel tentukan:
- SELECT: siapa dapat membaca baris.
- INSERT: siapa dapat membuat baris dan bagaimana kepemilikan divalidasi.
- UPDATE: siapa dapat mengubah baris dan kolom apa yang boleh berubah.
- DELETE: apakah penghapusan diperbolehkan atau harus memakai soft delete.

Jangan menggunakan policy global seperti `USING (true)` atau `WITH CHECK (true)` untuk data privat.

### Contoh aturan konseptual
- Profile hanya dapat diubah oleh pemilik profile, dengan kolom role dilindungi.
- User hanya dapat membuat laporan dengan `user_id` miliknya dan bengkel tujuan yang valid.
- Owner hanya dapat membaca laporan jika memiliki membership aktif pada `workshop_id` terkait.
- Pesan hanya dapat dibaca/dibuat oleh anggota conversation.
- Booking hanya dapat diubah oleh User pemilik atau Owner bengkel sesuai transisi status yang diizinkan.
- Estimasi hanya dapat dibuat Owner yang berwenang; persetujuan hanya oleh User pemilik transaksi.
- Stok hanya dapat diubah oleh Owner/anggota dengan permission inventory.
- Invoice final tidak boleh diubah bebas oleh client.

Policy harus menggunakan relasi dan membership aktual, bukan sekadar nilai `user_id`/`workshop_id` yang dikirim client tanpa validasi.

## 6. Keamanan Storage

Semua bucket berikut direncanakan private:
- `avatars`
- `workshop-images`
- `damage-reports`
- `repair-evidence`
- `chat-attachments`

Aturan:
- Pemilik dapat mengelola file profilnya.
- Anggota bengkel yang berwenang dapat mengelola foto bengkel.
- User pemilik laporan dan Owner bengkel tujuan dapat mengakses foto kerusakan.
- Pihak yang berwenang pada transaksi dapat mengakses bukti perbaikan.
- Hanya anggota percakapan dapat mengakses lampiran chat.
- Validasi bucket, path, MIME, ukuran, dan relasi record.
- Gunakan signed URL berumur terbatas bila diperlukan.
- Jangan membuka bucket publik untuk menyelesaikan masalah gambar yang tidak tampil.

## 7. Realtime security

- Realtime hanya untuk tabel yang diperlukan.
- Pastikan RLS dan SELECT privileges melindungi data.
- Pesan harus tetap disimpan di PostgreSQL.
- User hanya menerima pesan dari conversation membership-nya.
- Owner hanya menerima aktivitas bengkel yang menjadi kewenangannya.
- Jangan mengirim payload privat ke channel publik.
- Uji dua akun berbeda dan percobaan akses lintas akun.

## 8. Validasi bisnis dan anti-tampering

Validasi di backend untuk:
- User pemilik kendaraan/laporan.
- Owner membership bengkel.
- Booking dan transisi status.
- Versi estimasi dan persetujuan.
- Harga, jumlah, subtotal, total invoice.
- Ketersediaan dan pengurangan stok.
- Nomor laporan dan invoice.
- Keanggotaan conversation.
- Penerima notifikasi.

Operasi multi-tabel yang harus konsisten sebaiknya menggunakan transaksi database atau fungsi backend tepercaya. Jangan mempercayai total harga yang dihitung UI sebagai nilai final.

## 9. Secrets dan konfigurasi

- Flutter hanya menggunakan Supabase URL dan publishable/anon key.
- Jangan pernah menaruh `service_role` key, database password, SMTP password, atau secret backend di aplikasi.
- Simpan credential lokal di file environment yang diabaikan Git.
- Sediakan `.env.example` tanpa secret.
- Jangan menulis token atau credential ke log.
- Jika secret pernah terunggah ke repository, rotasi credential terkait.

## 10. Keamanan aplikasi dan data lama

Jangan:
- Menghapus Android Keystore alias/device key.
- Menghapus recovery code atau data pemulihan.
- Menghapus session/data pengguna untuk memperbaiki integrasi.
- Menjalankan clear-data/uninstall sebagai langkah migrasi.
- Mengganti package name/signing tanpa persetujuan.
- Mereset database tanpa backup dan persetujuan.

Pertahankan mekanisme device security/recovery lama sampai audit membuktikan perubahan aman dan pengganti sudah diuji.

## 11. Pengujian keamanan minimum

Dengan akun User A, User B, Owner Bengkel A, dan Owner Bengkel B:
- User A tidak dapat membaca profil privat User B.
- User A tidak dapat membaca laporan User B.
- Owner A tidak dapat membaca laporan Bengkel B.
- User tidak dapat mengubah role sendiri menjadi Owner.
- User tidak dapat mengubah stok.
- Owner tidak dapat menyetujui estimasi atas nama User.
- Anggota non-conversation tidak dapat membaca chat.
- URL file private tidak dapat diakses tanpa otorisasi/signed URL yang valid.
- Percobaan mengubah `user_id` atau `workshop_id` di request ditolak.

## 12. Kriteria penerimaan

Keamanan dianggap belum selesai jika hanya UI yang membatasi menu. RLS, Storage policies, backend validation, dan pengujian lintas akun harus benar-benar dilakukan dan hasilnya didokumentasikan.
