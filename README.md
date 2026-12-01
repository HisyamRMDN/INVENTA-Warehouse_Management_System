# Inventa — Warehouse Management System

Aplikasi manajemen gudang berbasis **Flutter** dan **Supabase** untuk pencatatan stok, stock opname, mutasi barang masuk/keluar, restock, serta riwayat transaksi dengan dukungan antrean offline.

![Mockup Inventa](assets/images/mock_up.png)

---

## Fitur Utama

- **Autentikasi & Role-Based Access Control (RBAC)**: Login dengan username/password melalui Supabase Auth.
- **Beranda (`HomePage`)**: Ringkasan kondisi stok dan akses cepat ke halaman utama.
- **Katalog Barang (`ItemsPage`)**: Daftar barang, pencarian, filter kategori, detail barang, label barcode, dan impor CSV.
- **Stock Opname & Mutasi (`FormPage`)**:
  - Pencatatan **Stock Opname**, **Barang Masuk (`IN`)**, dan **Barang Keluar (`OUT`)**.
  - Validasi stok tersedia saat barang keluar (termasuk stok yang sudah masuk antrean).
  - **Mode Batch (Antrean Scan)** dengan persistensi lokal agar antrean tetap aman saat berpindah tab.
  - **Offline Queue (`OfflineQueueService`)**: Menyimpan transaksi secara lokal saat koneksi terputus dan menyinkronkannya kembali saat online.
- **Restock (`RestockPage`)**: Pengelolaan pengisian ulang stok barang.
- **Riwayat Mutasi (`HistoryPage`)**: Daftar riwayat transaksi lengkap dengan filter, pencarian, dan ringkasan metadata (channel, referensi, operator).
- **Navigasi & UI**: Floating dock navigation dengan transisi `FadeThroughTransition` (`animations`) dan design tokens terpadu (`AppTokens`).

---

## Struktur Proyek

```text
lib/
├── main.dart
├── core/                  # Konfigurasi Supabase, helper format, matematika stok, RBAC
├── models/                # Model data WMS
├── services/              # OfflineQueueService (SharedPreferences)
├── theme/                 # AppTokens (warna semantik, radius, tipografi)
├── widgets/               # Komponen UI, scanner barcode, impor CSV, floating dock
└── Pages/
    ├── login_page.dart
    ├── main_page.dart
    ├── home_page.dart
    ├── items_page.dart
    ├── form_page.dart
    ├── restock_page.dart
    ├── history_page.dart
    └── category_page.dart
```

---

## Menjalankan Proyek

1. **Install dependencies**
   ```bash
   flutter pub get
   ```

2. **Jalankan aplikasi**
   ```bash
   flutter run
   ```
   Untuk web (Edge/Chrome):
   ```bash
   flutter run -d edge
   ```

3. **Analisis & Pengujian**
   ```bash
   flutter analyze
   flutter test
   ```
