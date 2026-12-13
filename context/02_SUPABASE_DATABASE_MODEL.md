# MotoCare — Supabase Database Model

**Status:** Rancangan konseptual; wajib dicocokkan dengan audit SQLite sebelum migration.  
**Database utama:** Supabase PostgreSQL

## 1. Prinsip desain data

- Supabase PostgreSQL adalah sumber kebenaran untuk transaksi online User–Owner.
- Satu transaksi yang sama harus dapat dilihat oleh kedua pihak sesuai otorisasi.
- Gunakan foreign key, unique constraint, check constraint, dan index yang sesuai.
- Jangan membuat tabel duplikat untuk fitur yang sudah ada di SQLite.
- Pertahankan ID/data lama jika strategi migrasinya aman.
- Hindari menyimpan file gambar sebagai binary besar di tabel; gunakan Storage dan simpan path/metadata.
- Simpan waktu sebagai `timestamptz`; tampilkan sesuai zona waktu lokal.
- Gunakan soft delete hanya jika dibutuhkan oleh audit/riwayat, bukan sebagai kebiasaan tanpa alasan.

## 2. Kelompok entitas yang direncanakan

Nama di bawah adalah kandidat. Audit model lama terlebih dahulu dan gunakan nama yang konsisten dengan proyek.

### Identity dan bengkel
- `profiles`: profil aplikasi yang terkait dengan `auth.users.id`.
- `workshops`: informasi bengkel dan koordinat.
- `workshop_members`: hubungan user Auth dengan bengkel dan peran keanggotaan.

### Kendaraan
- `motorcycles`: kendaraan milik User.

### Laporan dan komunikasi
- `service_requests`: laporan kerusakan, pemilik, kendaraan, dan bengkel tujuan.
- `request_attachments`: metadata foto/lampiran laporan.
- `conversations`: konteks percakapan, misalnya bengkel atau laporan.
- `conversation_members`: anggota percakapan.
- `messages`: pesan yang disimpan permanen.

### Inventory
- `inventory_items`: sparepart per bengkel.
- `stock_transactions`: pergerakan stok masuk/keluar/penyesuaian.

### Booking dan estimasi
- `bookings`: pengajuan dan keputusan jadwal.
- `service_estimates`: header estimasi, versi, status dan total.
- `service_estimate_items`: rincian jasa/sparepart pada versi estimasi.

### Pekerjaan dan tagihan
- `repair_status_history`: jejak perubahan status.
- `repair_reports`: hasil pekerjaan final.
- `repair_report_items`: rincian jasa/sparepart yang benar-benar digunakan.
- `invoices`: invoice final yang terkait dengan hasil perbaikan.

### Notifikasi
- `notifications`: notifikasi in-app untuk penerima yang berwenang.

Jangan menambahkan `maintenance_history` sebagai tabel duplikat jika riwayat dapat dibentuk dari kendaraan, repair report, dan invoice. Pilih model yang paling konsisten setelah audit.

## 3. Relasi inti

- `profiles.id` mengacu ke `auth.users.id`.
- Satu User dapat memiliki banyak `motorcycles`.
- Satu bengkel memiliki banyak `workshop_members`.
- Satu bengkel memiliki banyak `inventory_items`.
- Satu User dapat membuat banyak `service_requests`.
- Satu `service_request` terkait satu User, satu kendaraan, dan satu bengkel tujuan.
- Satu laporan dapat memiliki banyak `request_attachments`.
- Percakapan memiliki anggota melalui `conversation_members`; pesan terkait ke percakapan dan pengirim.
- Booking terkait ke User, bengkel, kendaraan, dan laporan opsional.
- Estimasi terkait ke laporan/booking dan bengkel; item estimasi terkait ke estimasi.
- Repair report terkait ke transaksi servis yang sama; item laporan merinci pekerjaan dan sparepart.
- Invoice terkait ke repair report dan User/bengkel.
- Notifications terkait ke penerima dan entitas sumber.

## 4. Relational integrity dan business constraints

Rancang constraints agar:
- ID referensi valid dan foreign key tidak orphan.
- Email/identitas unik dikelola oleh Supabase Auth, bukan duplikasi tanpa kebutuhan.
- Nomor laporan dan invoice unik.
- Kuantitas stok tidak negatif.
- Harga/kuantitas/total tidak bernilai tidak masuk akal.
- Estimasi yang sudah disetujui tidak diedit diam-diam; revisi membuat versi baru.
- Booking tidak melanggar aturan kapasitas/slot yang dipilih.
- Pesan hanya dapat dibuat anggota percakapan.
- Transaksi stok dan finalisasi pekerjaan konsisten serta idempotent untuk mencegah pengurangan ganda.

Gunakan transaksi database atau fungsi backend untuk operasi multi-tabel yang harus atomik.

## 5. Status yang disarankan

Booking:
- `pending`
- `accepted`
- `rejected`
- `reschedule_requested`
- `cancelled`
- `completed`

Estimasi:
- `draft`
- `sent`
- `approved`
- `rejected`
- `revision_requested`
- `superseded`

Status servis:
- `report_received`
- `inspection`
- `awaiting_approval`
- `in_progress`
- `completed`
- Status tambahan hanya jika kebutuhan bisnis jelas.

Gunakan enum PostgreSQL atau text dengan CHECK constraint secara konsisten. Dokumentasikan pilihan dan strategi perubahan status.

## 6. Storage buckets

Periksa bucket yang sudah ada sebelum membuat:
- `avatars` — private.
- `workshop-images` — private.
- `damage-reports` — private.
- `repair-evidence` — private.
- `chat-attachments` — private.

Simpan path dan metadata di tabel yang sesuai. Storage policies harus membatasi akses berdasarkan pemilik, bengkel, laporan, dan anggota percakapan. Jangan menjadikan bucket publik hanya untuk memudahkan tampilan.

## 7. Realtime

Tabel kandidat:
- `messages`
- `bookings`
- `service_estimates`
- `service_requests`
- `repair_status_history`
- `notifications`

Aktifkan hanya tabel yang diperlukan pada publication yang benar. RLS dan SELECT privileges harus mendukung Realtime tanpa membuka data pihak lain. Realtime adalah mekanisme pengiriman perubahan, bukan pengganti penyimpanan PostgreSQL. Aplikasi harus refetch setelah reconnect.

Pilih Postgres Changes atau Broadcast sesuai kebutuhan. Dokumentasikan alasan, batasan, dan pengujian.

## 8. Index dan performa

Pertimbangkan index untuk:
- Foreign key yang sering difilter.
- `workshop_id`, `user_id`, `motorcycle_id`.
- Status dan waktu booking.
- Waktu laporan dan notifikasi.
- `conversation_id` dan timestamp pesan.
- Item inventory per bengkel.
- Nomor laporan/invoice unik.

Jangan menambahkan index secara membabi buta. Gunakan query yang benar-benar dipakai aplikasi.

## 9. Migrasi SQLite

Sebelum migration:
1. Inventarisasi tabel/kolom/relasi/versi SQLite.
2. Backup file database.
3. Buat mapping tipe data, ID, timestamp, status, dan foreign key.
4. Tentukan cara menghubungkan profil lama dengan `auth.users`.
5. Jangan migrasikan password plaintext ke tabel aplikasi atau membuat akun Auth palsu.
6. Buat skrip import yang dapat diverifikasi dan aman diulang.
7. Hitung record sumber/tujuan dan verifikasi sampel relasi.
8. Jangan hapus SQLite sampai migrasi tervalidasi dan rollback tersedia.

Akun lama mungkin memerlukan proses aktivasi/reset password karena password Auth tidak boleh dipindahkan sembarangan.

## 10. Migration governance

- Simpan SQL migration bernomor di repository.
- Jangan mengubah schema produksi secara manual tanpa merekam migration.
- Migration harus dapat ditinjau sebelum dijalankan.
- Hindari operasi destructive.
- Buat backup dan rencana rollback.
- Catat setiap perubahan schema dan alasan bisnisnya.

## 11. Kriteria penerimaan database

- Tidak ada transaksi inti online yang hanya tersimpan lokal.
- User dan Owner mengacu pada record laporan/booking/estimasi/perbaikan yang sama.
- Foreign key dan constraints menjaga integritas.
- RLS melindungi seluruh data privat.
- Migrasi mempertahankan data yang dapat dipetakan.
- Storage dan Realtime berfungsi dengan hak akses yang benar.
