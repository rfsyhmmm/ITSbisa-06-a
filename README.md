# ITSbisa

**ITSbisa** adalah aplikasi donasi untuk civitas akademika Institut Teknologi Sepuluh Nopember (ITS). Melalui aplikasi ini, warga ITS dapat menggalang dan menyalurkan bantuan, baik berupa **dana** maupun **barang**, kepada mahasiswa yang sedang membutuhkan, dengan proses yang terbuka dari pengajuan kampanye hingga laporan penggunaan bantuan.

Nama ITSbisa berasal dari kata "ITS" yang menunjukkan lingkungan kampus, dan "bisa" yang menjadi ajakan bahwa setiap warga ITS bisa ikut membantu sesamanya, sekecil apa pun bantuannya.

Proyek ini dikembangkan oleh **Kelompok A6** untuk mata kuliah **Teknologi Berkembang**, Departemen Sistem Informasi ITS, Tahun Ajaran 2026/2027.

---

## Daftar Isi

- [Fitur Utama](#fitur-utama)
- [Teknologi](#teknologi)
- [Struktur Proyek](#struktur-proyek)
- [Menjalankan Aplikasi](#menjalankan-aplikasi)
- [Backend Supabase](#backend-supabase)
- [Data Demo](#data-demo)
- [Pengujian](#pengujian)
- [Alur Kontribusi](#alur-kontribusi)
- [Dokumen Terkait](#dokumen-terkait)
- [Tim Pengembang](#tim-pengembang)

---

## Fitur Utama

Pengguna mendaftar dengan **email ITS**. Satu akun dapat berperan sebagai donatur sekaligus pemilik kampanye, sedangkan admin adalah pengelola yang mengawasi jalannya aplikasi.

### Donatur

- **Menelusuri kampanye** di halaman Home (Kampanye Mendesak dan Kampanye Aktif) serta halaman Donasi dengan pencarian dan filter status, jenis bantuan, dan kategori.
- **Donasi dana** melalui Midtrans Snap (sandbox), dengan pilihan donasi anonim, pengecekan status pembayaran, melanjutkan pembayaran yang tertunda, dan membatalkan pembayaran.
- **Donasi barang** dengan menawarkan barang sesuai kebutuhan kampanye, lengkap dengan jumlah, kondisi, dan foto barang.
- **Riwayat** donasi dana dan tawaran barang beserta statusnya.
- **Laporan transparansi**: melihat laporan penggunaan dana dan penyaluran barang dari kampanye yang didukung.
- **Lencana bertingkat** yang diperoleh otomatis berdasarkan jumlah donasi, lengkap dengan progres menuju lencana berikutnya.
- **Berbagi kampanye** ke orang lain dari halaman detail kampanye.

### Pemilik Kampanye (Penerima atau Penggalang Dana)

- **Mengajukan kampanye** bantuan dana atau bantuan barang, lengkap dengan dokumen pendukung. Isian formulir disimpan otomatis sebagai draf.
- **Kelola kampanye dana**: memantau dana terkumpul, memposting kabar terbaru, mengajukan pencairan dana, dan mengunggah laporan penggunaan dana.
- **Kelola tawaran barang**: menerima, menolak, atau menerima sebagian tawaran, menjadwalkan serah terima, menandai barang diterima, lalu mencatat penyaluran dan laporan barang.

### Admin

- **Memverifikasi pengajuan kampanye** sebelum tampil di daftar publik (setujui, tolak, atau minta perbaikan).
- **Meninjau dan memproses pengajuan pencairan dana** kampanye (simulasi manual), termasuk meminta perbaikan bila data belum sesuai.

### Fitur Umum

- **Notifikasi** untuk donasi masuk, pembayaran berhasil atau gagal, tawaran barang baru, status tawaran, lencana baru, kabar terbaru kampanye, dan pencairan dana. Notifikasi dapat difilter, ditandai dibaca, dihapus, dan diklik untuk membuka halaman terkait.
- **Pembaruan data secara langsung** melalui Supabase Realtime, sehingga halaman yang sedang terbuka ikut diperbarui ketika data berubah.
- **Penutupan kampanye otomatis** ketika target tercapai atau tenggat berakhir.

---

## Teknologi

| Bagian | Teknologi |
|---|---|
| Aplikasi | [Flutter](https://flutter.dev) (Dart SDK ^3.13) untuk Android dan Web |
| Backend | [Supabase](https://supabase.com): Auth, PostgreSQL dengan Row Level Security, Storage, Realtime, dan Edge Functions (Deno) |
| Pembayaran | [Midtrans](https://midtrans.com) Snap, mode sandbox |
| Desain | Figma ([ITSBisa](https://www.figma.com/design/FssnwtlX909JctcQ1QVUOm/ITSBisa)) |

Paket Flutter utama: `supabase_flutter`, `google_fonts`, `intl`, `uuid`, `url_launcher`, `file_picker`, dan `flutter_svg`.

---

## Struktur Proyek

```
ITSbisa-06-a/
├── lib/
│   ├── main.dart          # Inisialisasi Supabase lalu menjalankan MyApp
│   ├── app.dart           # Tema, rute awal, dan daftar rute
│   ├── models/            # Bentuk data (Campaign, Donation, Goods, Badge, NotificationItem, ...)
│   ├── services/          # Akses data ke Supabase (kueri, RPC, Storage, Edge Functions)
│   ├── screens/           # Halaman per modul: auth, splash, home, donasi, campaign,
│   │                      # barang, riwayat, profil, notifikasi, admin, main_shell
│   ├── widgets/           # Komponen tampilan yang dipakai ulang
│   ├── routes/            # Rute bernama dan navigasi antartab
│   ├── theme/             # Warna (AppColors) dan tema aplikasi
│   └── utils/             # Format Rupiah/tanggal dan konversi data
├── supabase/
│   ├── migrations/        # Skrip SQL database (002 sampai 013)
│   ├── functions/         # Edge Functions pembayaran Midtrans
│   ├── SEED_DEMO.md       # Panduan pengisian data demo
│   └── verify_money_backend.sql
├── test/                  # Tes widget dan logika Flutter
├── tool/                  # Seeder data demo dan tes migration
├── assets/images/         # Logo, ikon, dan gambar dari Figma
├── android/  web/         # Konfigurasi platform
├── DESIGN.md              # Panduan tampilan (warna, komponen)
└── PANDUAN_KAMPANYE_DONASI.md  # Panduan penerapan backend dan pengujian
```

Alur kode mengikuti satu arah: halaman di `screens/` memanggil `services/`, service mengambil data dari Supabase dan mengubahnya menjadi objek pada `models/`, lalu halaman menampilkannya dengan komponen dari `widgets/`.

---

## Menjalankan Aplikasi

### Prasyarat

- [Flutter SDK](https://docs.flutter.dev/get-started/install) dengan Dart ^3.13
- Git
- Chrome (untuk menjalankan versi Web) atau emulator/perangkat Android

### Langkah

```bash
git clone https://github.com/rfsyhmmm/ITSbisa-06-a.git
cd ITSbisa-06-a
git checkout develop
flutter pub get
```

Jalankan aplikasi:

```bash
# Web (Chrome)
flutter run -d chrome

# Web, dapat dibuka di beberapa jendela/browser sekaligus (berguna untuk menguji beberapa akun)
flutter run -d web-server --web-port 8080

# Android (emulator atau perangkat yang terhubung)
flutter run
```

Aplikasi sudah terhubung ke proyek Supabase kelompok melalui URL dan *publishable key* di `lib/main.dart`. Kunci ini memang aman berada di aplikasi karena seluruh akses data dibatasi oleh Row Level Security di database. Jangan pernah menaruh *secret key*, *service role key*, atau Server Key Midtrans di kode Flutter.

---

## Backend Supabase

Seluruh perubahan database disimpan sebagai skrip SQL di `supabase/migrations/` dan dijalankan berurutan melalui **SQL Editor** di Dashboard Supabase. Panduan lengkap penerapan backend, termasuk Edge Functions, Midtrans, `pg_cron`, dan pengaturan admin, ada di [`PANDUAN_KAMPANYE_DONASI.md`](PANDUAN_KAMPANYE_DONASI.md).

> Untuk proyek Supabase v2 ini, **jangan menjalankan `002`** dan **jangan memakai `supabase db push`**. Mulai dari `003`.

| Migration | Isi |
|---|---|
| `003_money_flow_v2.sql` | Alur kampanye dan donasi dana: daftar dan detail kampanye, pembayaran, saldo, notifikasi |
| `004_realtime_page_updates.sql` | Publikasi Realtime untuk pembaruan halaman otomatis |
| `005_campaign_drafts.sql` | Draf isian formulir pengajuan kampanye (simpan otomatis) |
| `006_first_money_donation_badge.sql` | Lencana untuk donasi dana pertama |
| `007_lifecycle_reports_payments.sql` | Siklus kampanye dana, pembatalan pembayaran, laporan penggunaan dana bertahap |
| `008_goods_integrity.sql` | Batas kuota kebutuhan barang dan penjagaan status kampanye barang |
| `009_p1_realtime_and_draft_cleanup.sql` | Realtime untuk semua tabel dan pembersihan draf saat pengajuan |
| `010_goods_partial_approval.sql` | Penerimaan sebagian tawaran barang sesuai sisa kuota |
| `011_goods_auto_reject.sql` | Penolakan otomatis sisa tawaran barang saat kuota atau tenggat terpenuhi |
| `012_badge_catalog.sql` | Katalog lencana bertingkat |
| `013_notifications.sql` | Status baca, hapus notifikasi, dan notifikasi tawaran barang, lencana baru, serta kabar terbaru |

**Edge Functions** (`supabase/functions/`):

| Fungsi | Tugas |
|---|---|
| `create-donation` | Membuat donasi dan meminta token pembayaran Midtrans Snap |
| `midtrans-notification` | Menerima notifikasi pembayaran dari Midtrans, memverifikasi signature, lalu memperbarui status donasi |
| `sync-donation-status` | Mengecek ulang status pembayaran ke Midtrans |
| `cancel-donation` | Membatalkan donasi yang masih menunggu pembayaran |

Secret yang diperlukan di **Edge Functions → Secrets**: `MIDTRANS_SERVER_KEY` (Server Key sandbox) dan `MIDTRANS_IS_PRODUCTION=false`.

---

## Data Demo

Untuk mengisi proyek Supabase uji dengan akun dan kampanye contoh, klik dua kali `seed-demo.bat` atau jalankan:

```bash
python tool/seed_demo.py
```

Seeder membuat tujuh akun anggota dan 14 kampanye dana berlabel **[DEMO]**. Panduan lengkap ada di [`supabase/SEED_DEMO.md`](supabase/SEED_DEMO.md). Seeder membutuhkan *secret key* Supabase yang dimasukkan saat program berjalan; jangan simpan key tersebut di file atau commit.

---

## Pengujian

```bash
flutter analyze
flutter test
```

Tes widget berada di folder `test/` (antara lain halaman lencana, notifikasi, profil, kartu kampanye, alur donasi dana, dan integritas donasi barang). Tes migration dan seeder berada di folder `tool/`.

Skenario pengujian manual per alur (kampanye, donasi dana, donasi barang, admin) tersedia di [`PANDUAN_KAMPANYE_DONASI.md`](PANDUAN_KAMPANYE_DONASI.md).

---

## Alur Kontribusi

1. Ambil kode terbaru dari `develop`:
   ```bash
   git checkout develop
   git pull
   ```
2. Buat branch baru sesuai jenis perubahan, misalnya `feature/nama-fitur`, `fix/nama-perbaikan`, atau `docs/nama-dokumen`.
3. Pastikan `flutter analyze` dan `flutter test` lulus sebelum commit.
4. Push branch, lalu buat Pull Request ke **`develop`**. Jika ada migration baru, tuliskan di deskripsi PR agar dijalankan di Supabase sebelum merge.
5. Gunakan pesan commit yang jelas, misalnya `feat(F18): halaman notifikasi` atau `fix: tampilan kartu kampanye`.

---

## Dokumen Terkait

- [`DESIGN.md`](DESIGN.md): panduan warna, tipografi, dan komponen agar tampilan sesuai Figma
- [`PANDUAN_KAMPANYE_DONASI.md`](PANDUAN_KAMPANYE_DONASI.md): penerapan backend, alur pembayaran, dan skenario pengujian
- [`supabase/SEED_DEMO.md`](supabase/SEED_DEMO.md): pengisian data demo

---

## Tim Pengembang

Kelompok A6, Teknologi Berkembang, Sistem Informasi ITS 2026/2027.

| Nama | NRP | GitHub |
|---|---|---|
| Adiiba Putri Hanifah | 5026241009 | [@putriadiiba-crypto](https://github.com/putriadiiba-crypto) |
| Rafsyah Fachri Isfansyah | 5026241086 | [@rfsyhmmm](https://github.com/rfsyhmmm) |
| Laurentius Lafrellio Soewandi | 5026241102 | [@lafrellephm](https://github.com/lafrellephm) |
| Ailsa Des Daneela | 5026241116 | [@ailsaddaneela](https://github.com/ailsaddaneela) |
| Muhammad Trinanda Thoriq | 5026241124 | [@MuhammadTrinandaThoriq](https://github.com/MuhammadTrinandaThoriq) |
| Muhammad Faqih Maulana | 5026241174 | [@stadsa](https://github.com/stadsa) |
| Satya Azka Aqilla | 5026241199 | [@SatyaAzka](https://github.com/SatyaAzka) |
