# MotoCare — Product, UI/UX & Experience Specification

**Status:** Dokumen rancangan utama  
**Produk:** MotoCare — Platform layanan perawatan dan perbaikan sepeda motor  
**Platform:** Flutter / Android  
**Backend:** Supabase

## 1. Visi produk

MotoCare menghubungkan pemilik sepeda motor (**User**) dengan pemilik/pengelola bengkel (**Owner**) dalam satu aplikasi. User dapat menemukan bengkel, melaporkan kerusakan, berkomunikasi, memesan servis, menyetujui estimasi, memantau perbaikan, serta mengakses invoice dan riwayat. Owner mengelola profil bengkel, laporan pelanggan, komunikasi, sparepart, jadwal, estimasi, pekerjaan, dan invoice.

MotoCare bukan dua aplikasi terpisah. Satu aplikasi Flutter menyediakan pengalaman berbeda sesuai role, dengan data bersama di Supabase dan pembatasan akses yang benar.

## 2. Role dan tujuan pengguna

### 2.1 User — pemilik motor
Tujuan utama:
- Menemukan bengkel yang sesuai dan dekat.
- Menjelaskan kerusakan dengan teks dan foto.
- Mendapat tanggapan bengkel melalui chat.
- Mengetahui ketersediaan sparepart.
- Mengajukan jadwal servis.
- Mengetahui dan menyetujui estimasi biaya.
- Memantau progres perbaikan.
- Melihat laporan, invoice, dan riwayat kendaraan.

### 2.2 Owner — pemilik/pengelola bengkel
Tujuan utama:
- Menampilkan informasi bengkel yang akurat.
- Menerima dan menanggapi laporan kerusakan.
- Berkomunikasi dengan User.
- Mengelola sparepart dan stok.
- Mengatur booking.
- Membuat estimasi dan memperoleh persetujuan.
- Memperbarui progres pekerjaan.
- Menerbitkan laporan hasil perbaikan dan invoice.

## 3. Navigasi dan halaman

### 3.1 Alur awal aplikasi
1. Native/Flutter splash sesuai kebutuhan platform.
2. MotoCare app splash/loading screen.
3. Inisialisasi dependency dan pemeriksaan session.
4. Arahkan ke login/register, onboarding/complete profile, atau homepage sesuai role.

Splash Screen menampilkan:
- Logo dan nama MotoCare.
- Tagline: **“Solusi Mudah untuk Perawatan dan Perbaikan Motor Anda.”**
- Indikator loading sederhana.
- Tidak menggunakan delay buatan yang panjang.
- Tidak boleh menampilkan halaman login sebentar lalu berpindah ke dashboard (navigation flicker).

### 3.2 Homepage User
Teks pengantar:
> “Temukan bengkel, konsultasikan kerusakan, dan pantau servis motor Anda dalam satu aplikasi.”

Menu yang direncanakan:
- Cari Bengkel.
- Laporan Kerusakan.
- Chat Bengkel.
- Booking Servis.
- Kendaraan Saya.
- Riwayat Perawatan.
- Notifikasi.
- Profil.

### 3.3 Homepage Owner
Teks pengantar:
> “Kelola pelanggan, laporan kerusakan, jadwal servis, sparepart, dan pekerjaan bengkel melalui MotoCare.”

Menu yang direncanakan:
- Dashboard Bengkel.
- Laporan Masuk.
- Chat Pelanggan.
- Booking Servis.
- Inventory/Sparepart.
- Estimasi Biaya.
- Status Perbaikan.
- Laporan Hasil Servis.
- Invoice.
- Profil Bengkel.
- Notifikasi.

Menu harus benar-benar terhubung ke fungsi dan role. Jangan menampilkan menu Owner kepada User atau sebaliknya.

## 4. Alur utama User–Owner

1. User membuka detail bengkel.
2. User mengirim laporan kerusakan dan foto atau membuat booking.
3. Laporan tersimpan dengan relasi ke User, kendaraan, dan bengkel tujuan.
4. Owner bengkel yang berwenang melihat laporan yang sama.
5. User dan Owner berkomunikasi melalui percakapan terkait.
6. Owner memeriksa ketersediaan sparepart.
7. Owner membuat estimasi.
8. User menyetujui/menolak estimasi.
9. Owner memperbarui status perbaikan.
10. Owner membuat laporan hasil perbaikan dan invoice.
11. User melihat hasil dan riwayat servis.

## 5. Daftar layar

### Umum
- Splash/loading.
- Login.
- Registrasi.
- Lupa/reset password.
- Penyelesaian profil.
- Pemilihan role bila alur produk memerlukannya dan aman.
- Detail akun/pengaturan.

### User
- Homepage User.
- Daftar/peta bengkel.
- Detail bengkel.
- Daftar kendaraan dan form kendaraan.
- Form laporan kerusakan.
- Detail laporan.
- Daftar chat dan ruang chat.
- Daftar booking dan detail booking.
- Detail estimasi dan persetujuan.
- Tracking perbaikan.
- Laporan hasil perbaikan.
- Invoice.
- Riwayat perawatan.
- Pusat notifikasi.
- Profil User.

### Owner
- Homepage/Dashboard Owner.
- Profil dan pengaturan bengkel.
- Laporan masuk dan detail laporan.
- Daftar chat dan ruang chat.
- Inventory dan detail sparepart.
- Booking masuk dan kalender/jadwal.
- Form estimasi dan riwayat revisi.
- Update status pekerjaan.
- Form laporan hasil perbaikan.
- Invoice.
- Pusat notifikasi.

## 6. Status dan feedback UI

Semua halaman data harus menyediakan:
- Initial loading.
- Empty state dengan penjelasan dan aksi yang relevan.
- Error state dengan pesan yang dapat dipahami dan tombol retry.
- Success feedback setelah aksi berhasil.
- Offline/no-connection state bila operasi memerlukan koneksi.
- Form validation dan pencegahan double-submit.

## 7. Prinsip desain

- Pertahankan identitas visual MotoCare yang sudah ada kecuali ada alasan desain yang jelas.
- Gunakan bahasa Indonesia yang konsisten.
- Desain responsif untuk ukuran layar Android berbeda.
- Perhatikan SafeArea, keyboard overflow, kontras, ukuran tap target, dan aksesibilitas dasar.
- Konsisten pada format tanggal dan Rupiah Indonesia.
- Hindari placeholder tombol yang tidak berfungsi.
- Jangan menyatakan fitur tersedia jika baru berupa mockup.

## 8. Batas ruang lingkup saat ini

Termasuk: 14 fitur inti, Splash Screen, deskripsi homepage per role, dan migrasi data offline ke Supabase.

Belum termasuk kecuali disetujui kemudian:
- Payment gateway/pembayaran online otomatis.
- Rating dan ulasan.
- AI diagnosis.
- Push notification production jika provider dan konfigurasi belum disiapkan.

Invoice digital tetap termasuk. Pencatatan pembayaran manual tunai/QRIS dapat dirancang jika sudah disepakati, tetapi bukan payment gateway.

## 9. Kriteria penerimaan UI/UX

- Splash memeriksa session tanpa flicker.
- Homepage dan navigasi berbeda sesuai role.
- User dan Owner dapat menyelesaikan alur utama tanpa jalan buntu.
- Setiap layar memiliki loading, empty, error, dan success state yang sesuai.
- Semua aksi UI terhubung ke use case/repository, bukan data dummy.
