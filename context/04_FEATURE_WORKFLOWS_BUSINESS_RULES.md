# MotoCare — Feature Workflows & Business Rules

Dokumen ini mendefinisikan alur bisnis lintas menu. Implementasi harus memakai Supabase sebagai sumber data online bersama User dan Owner.

## 1. Alur end-to-end utama

1. User registrasi/login.
2. User mencari dan memilih bengkel.
3. User memilih kendaraan dan mengirim laporan kerusakan beserta foto.
4. Laporan tersimpan dengan relasi ke User, kendaraan, dan bengkel.
5. Owner bengkel tujuan menerima laporan yang sama.
6. User dan Owner berkomunikasi melalui chat yang terhubung ke laporan/bengkel.
7. Owner memeriksa stok sparepart.
8. User mengajukan booking atau menyepakati jadwal.
9. Owner melakukan pemeriksaan dan mengirim estimasi.
10. User menyetujui/menolak estimasi.
11. Owner memperbaiki motor dan memperbarui status.
12. Owner membuat laporan hasil perbaikan.
13. Invoice dibuat dari hasil pekerjaan final.
14. User melihat invoice dan riwayat kendaraan.
15. Notifikasi dikirim kepada pihak yang relevan di setiap tahap.

## 2. Laporan kerusakan

Data minimum:
- ID/nomor laporan.
- `user_id`.
- `workshop_id`.
- `motorcycle_id`.
- Gejala/judul dan deskripsi.
- Status.
- Timestamp.
- Path lampiran.
- Catatan komunikasi.

Aturan:
- User hanya membuat laporan untuk dirinya.
- Bengkel tujuan harus valid/aktif sesuai aturan.
- Owner hanya melihat laporan bengkel yang menjadi kewenangannya.
- Foto disimpan di Storage private.
- Laporan tidak boleh menjadi salinan terpisah pada akun Owner; kedua pihak mengacu record yang sama.

## 3. Chat

- Conversation memiliki anggota yang tervalidasi.
- Pesan terkait `conversation_id` dan pengirim.
- Simpan pesan di PostgreSQL.
- Realtime menyampaikan pesan baru.
- Lampiran berada di private Storage.
- Reconnect harus mengambil ulang pesan yang terlewat.
- Jangan mengizinkan user menambahkan dirinya ke percakapan yang tidak berhak.

## 4. Ketersediaan sparepart dan stok

- Inventory dimiliki bengkel.
- User hanya melihat informasi yang memang dipublikasikan bengkel.
- Owner/anggota dengan permission yang sesuai mengelola stok.
- Perubahan stok harus tercatat pada stock transaction.
- Pemakaian sparepart pada repair report harus mengurangi stok secara konsisten.
- Cegah pengurangan ganda saat request diulang.
- Jangan mengizinkan stok negatif kecuali ada aturan bisnis eksplisit.

## 5. Booking

Status yang disarankan:
- `pending`
- `accepted`
- `rejected`
- `reschedule_requested`
- `cancelled`
- `completed`

Alur:
- User mengajukan tanggal/waktu.
- Owner menerima, menolak, atau mengusulkan waktu baru.
- User merespons usulan.
- Sistem memvalidasi slot dan kapasitas bengkel.
- Semua perubahan status tersimpan dan menghasilkan notifikasi yang relevan.

## 6. Estimasi dan persetujuan

Estimasi memiliki versi dan item:
- Jasa.
- Sparepart.
- Kuantitas.
- Harga satuan.
- Subtotal/total.
- Catatan.

Aturan:
- Owner membuat dan mengirim estimasi.
- User menyetujui/menolak.
- Setelah approved, perubahan harga/item harus membuat versi baru.
- Versi lama dipertahankan untuk audit.
- Pekerjaan yang memerlukan persetujuan tidak boleh berjalan sebelum persetujuan valid, kecuali ada aturan darurat yang secara eksplisit disetujui produk.

## 7. Status perbaikan

Status utama:
1. Laporan masuk.
2. Pemeriksaan.
3. Menunggu persetujuan.
4. Proses perbaikan.
5. Selesai.

Setiap perubahan mencatat:
- Status lama/baru.
- Waktu.
- Pelaku.
- Catatan.

Status tidak boleh diubah oleh pihak yang tidak berwenang. User melihat timeline; Owner mengubah status transaksi bengkelnya.

## 8. Laporan hasil perbaikan dan invoice

Repair report mencatat:
- Hasil pemeriksaan.
- Pekerjaan yang dilakukan.
- Sparepart yang digunakan.
- Biaya jasa.
- Total akhir.
- Catatan/foto.
- Waktu selesai.

Invoice:
- Dibuat dari repair report final.
- Nomor unik.
- Rincian biaya.
- Format Rupiah.
- Dapat ditampilkan dan diekspor ke PDF jika tersedia.

Pembayaran online otomatis tidak termasuk tahap ini. Pencatatan pembayaran tunai/QRIS di bengkel dapat dilakukan jika disetujui sebagai ruang lingkup. Jangan membuat payment gateway tanpa persetujuan.

## 9. Riwayat perawatan

- Riwayat ditautkan ke kendaraan dan transaksi final.
- User dapat melihat servis lintas bengkel yang terjadi melalui MotoCare.
- Owner hanya melihat transaksi bengkel sendiri.
- Jangan membuat duplikasi riwayat yang menyebabkan data berbeda dari repair report/invoice.

## 10. Notifikasi

Jenis event:
- `service_request_created`
- `new_message`
- `booking_updated`
- `estimate_sent`
- `estimate_decision`
- `repair_status_changed`
- `repair_report_published`
- `invoice_issued`
- `payment_recorded` bila pencatatan pembayaran digunakan.

Notifikasi in-app disimpan di database. Push notification background adalah integrasi terpisah dan belum boleh diklaim selesai tanpa konfigurasi dan pengujian.

## 11. Homepage dan Splash Screen

Splash tagline:
> “Solusi Mudah untuk Perawatan dan Perbaikan Motor Anda.”

Homepage User:
> “Temukan bengkel, konsultasikan kerusakan, dan pantau servis motor Anda dalam satu aplikasi.”

Homepage Owner:
> “Kelola pelanggan, laporan kerusakan, jadwal servis, sparepart, dan pekerjaan bengkel melalui MotoCare.”

Homepage harus menampilkan data ringkas yang benar-benar berasal dari backend, misalnya jumlah laporan/booking yang relevan. Jangan menampilkan angka dummy seolah data nyata.

## 12. Lokasi dan bengkel

- Profil bengkel menyimpan koordinat.
- User memberikan izin lokasi secara eksplisit.
- Pencarian jarak harus memakai koordinat yang valid.
- Sediakan fallback pencarian area/alamat jika lokasi ditolak.
- Jangan mengarang jarak, jam operasional, atau status aktif.

## 13. Error, retry, dan offline

- Operasi online harus menunjukkan status koneksi.
- Jangan menganggap operasi berhasil sebelum server mengonfirmasi.
- Untuk request yang dapat diulang, gunakan idempotency atau strategi anti-duplikasi.
- Setelah reconnect, sinkronkan ulang data.
- Jika cache lokal dipakai, tandai sumber data dan status sinkronisasi dengan jelas.
- Konflik data harus diselesaikan dengan aturan eksplisit, bukan overwrite diam-diam.

## 14. Kriteria penerimaan fitur

Setiap fitur baru dianggap selesai hanya jika:
- UI tersedia.
- Data disimpan/dibaca dari Supabase.
- RLS dan validasi backend diterapkan.
- Relasi dengan transaksi terkait benar.
- Loading/error/empty state ada.
- Diuji dengan User dan Owner berbeda.
- Tidak ada data dummy yang menyamar sebagai data produksi.
