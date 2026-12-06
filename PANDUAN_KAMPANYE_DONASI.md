# Penerapan dan pengujian alur kampanye & donasi ITSbisa (Supabase v2)

Acuan: dokumen perancangan ITSbisa halaman 14–18 dan 27–33, Figma halaman `ITSBisa_sandbox_codex w13`. Pembayaran memakai Midtrans Sandbox; pencairan berupa simulasi manual admin. Kampanye barang tidak memakai pembayaran maupun pencairan.

## 0. Gambaran alur akhir

### Urutan penerapan backend (sekali per proyek Supabase)

| # | Langkah | Di mana | Bagian |
|---|---|---|---|
| 1 | Backup, pastikan struktur aktif = dump schema v2 | Dashboard → Database → Backups | §1 |
| 2 | Jalankan `supabase/migrations/003_money_flow_v2.sql` (bukan 002) | SQL Editor | §1 |
| 3 | Jalankan `supabase/verify_money_backend.sql`, semua `ready` = true | SQL Editor | §1 |
| 4 | Jalankan `supabase/migrations/004_realtime_page_updates.sql` | SQL Editor | §1 |
| 5 | Deploy 3 Edge Function, Verify JWT nonaktif | Edge Functions | §2 |
| 6 | Isi secret `MIDTRANS_SERVER_KEY`, `MIDTRANS_IS_PRODUCTION=false` | Edge Functions → Secrets | §2 |
| 7 | Isi Payment Notification URL | Dashboard Midtrans Sandbox | §3 |
| 8 | Aktifkan `pg_cron`, jadwalkan `close_due_campaigns()` | Extensions + SQL Editor | §3 |
| 9 | Jadikan satu akun sebagai admin | SQL Editor | §3 |

Proyek: `qiapjprevekcaedrvqfk` (sama dengan `lib/main.dart`). Untuk proyek v2 ini **jangan menjalankan 002 dan jangan `supabase db push`**.

### Alur pembayaran donasi dana (Proses B)

```
Aplikasi ──create-donation──▶ RPC create_money_donation (validasi + request_id)
                              └─▶ Midtrans Snap: token + redirect_url ─▶ disimpan di payment_transactions
Aplikasi ──buka redirect_url──▶ Donatur membayar di Midtrans
Midtrans ──midtrans-notification──▶ cek signature + status resmi Core API
                                    └─▶ RPC apply_payment_notification (idempoten per order_id)
                                        settlement → donasi paid, saldo kampanye bertambah, notifikasi
Aplikasi ──sync-donation-status──▶ rekonsiliasi manual ("Cek Status Pembayaran", detail donasi)
Realtime (004) ──▶ halaman yang terbuka memuat data terbaru otomatis
```

| Edge Function | Pemanggil | Tugas |
|---|---|---|
| `create-donation` | Aplikasi (`DonationService.createDonation`) | Membuat donasi pending dengan `request_id` (aman diulang), meminta Snap ke Midtrans |
| `midtrans-notification` | Server Midtrans | Verifikasi signature, ambil status resmi, terapkan ke database |
| `sync-donation-status` | Aplikasi (cek status, pemulihan checkout) | Menanyakan status ke Midtrans untuk donasi pending milik pengguna, atau milik kampanye untuk pemilik/admin |

### Alur kampanye barang (Proses A, F15)

```
Penggalang: Ajukan → Bantuan Barang → Informasi Kampanye → Kebutuhan Barang → Tinjau → Kirim
Admin:      Verifikasi Kampanye → Tinjau (melihat kebutuhan barang) → Setujui
Donatur:    Tawarkan Barang (status offered)                         [halaman Thoriq]
Penggalang: Kelola Kampanye → Tinjau Tawaran → Terima + jadwal (accepted)
            → Tandai Diterima + foto bukti (received) → progres kebutuhan bertambah
```

Perubahan status tawaran hanya lewat RPC: `review_goods_donation`, `schedule_goods_handover`, `confirm_goods_receipt`.

## 1. Database

Gunakan proyek Supabase yang sama dengan `lib/main.dart`. Buat backup sebelum penerapan dan periksa apakah struktur aktif masih sesuai dump v2.

Di Dashboard proyek → **SQL Editor → New query**, salin **seluruh** isi `supabase/migrations/003_money_flow_v2.sql`, kemudian Run. File 003 berdiri sendiri di atas skema v2 dan telah diuji dapat dijalankan ulang.

Migrasi menambah RPC khusus uang `get_money_campaigns` dan `create_money_donation`, redirect pembayaran, idempotensi checkout, pemeriksaan pencairan/laporan, serta policy empat bucket. Tabel barang, fungsi serah terima, dan trigger lencana tetap dipertahankan. `close_due_campaigns()` menjadi satu pintu penutupan kampanye v2. Jika nama/tipe objek aktif berbeda, hentikan dan periksa perbedaannya; jangan menghapus tabel untuk memaksa migrasi lolos.

Bucket yang diharapkan:

| Bucket | Akses | Batas per berkas | Dipakai untuk |
|---|---|---|---|
| campaign-covers | Publik | 5 MB, JPG/PNG/WebP | Sampul kampanye dana & barang |
| campaign-documents | Privat | 10 MB, JPG/PNG/PDF | Dokumen pendukung, consent |
| report-evidence | Publik | 5 MB, JPG/PNG/WebP | Bukti laporan dana |
| transfer-proofs | Privat | 5 MB, JPG/PNG/PDF | Bukti transfer pencairan |
| itsbisa-goods-offers | Privat | JPG/PNG/WebP | Foto tawaran donatur (`donor_id/goods_donation_id/…`) |
| itsbisa-goods-handovers | Privat | JPG/PNG/WebP | Bukti penerimaan oleh penggalang (`campaign_id/goods_donation_id/…`) |
| itsbisa-goods-distributions | Privat | JPG/PNG/WebP | Bukti penyaluran barang (F16) |

Jika bucket sudah ada, periksa pengaturannya karena migrasi tidak menimpa bucket yang ada. Bukti terpublikasi dilindungi dari penghapusan oleh cleanup aplikasi.

Setelah migrasi selesai, jalankan `supabase/verify_money_backend.sql` di SQL Editor. Semua nilai `ready` dan `admin_ready` harus true. UPDATE role admin saja tidak mengatasi fungsi/kolom yang hilang. Bila objek sudah terverifikasi namun API masih memakai schema cache lama, jalankan `notify pgrst, 'reload schema';` lalu muat ulang aplikasi. Uji pemanggilan daftar dan riwayat melalui aplikasi dengan sesi login; SQL Editor saja tidak membuktikan grant/RLS sesi pengguna benar.

### Pembaruan halaman melalui Realtime

Setelah backend dana v2 siap, jalankan seluruh `supabase/migrations/004_realtime_page_updates.sql` melalui SQL Editor. File ini menambahkan tabel terkait ke publication `supabase_realtime` dan dapat dijalankan ulang. Periksa hasilnya melalui Database → Publications → supabase_realtime. Policy RLS dan grant yang sudah ada menentukan data yang diterima pengguna.

Aplikasi berlangganan perubahan hanya selama halaman terlihat. Event yang datang berdekatan digabung selama 500 milidetik sebelum membaca data terbaru. Halaman juga mengambil data ketika kembali dari halaman lain atau aplikasi kembali aktif. Data yang sudah ada tetap terlihat selama refresh. Cek Status Pembayaran menjalankan rekonsiliasi ke Midtrans jika pembayaran masih tertunda.

Untuk verifikasi, biarkan halaman diam selama satu menit dan pastikan daftar tetap terlihat. Ubah data terkait dari akun lain atau selesaikan pembayaran Sandbox, lalu pastikan halaman aktif berubah. Uji juga kembali dari background. Sebelum publication diterapkan, pengambilan data saat navigasi, resume, serta refresh manual tetap dapat digunakan.

Pada aplikasi, backend yang belum siap menampilkan pesan konfigurasi tanpa tombol Coba lagi. Gangguan jaringan tetap menyediakan Coba lagi. Tampilan kosong hanya digunakan setelah permintaan berhasil tanpa hasil. Halaman Tinjau Pengajuan menjelaskan tahap berikutnya; status menunggu verifikasi baru berlaku setelah server mengonfirmasi pengiriman.

## 2. Edge Functions

### Lewat Dashboard

Jalankan dari folder proyek untuk membuat file tunggal siap tempel (Deno diperlukan):

```powershell
deno bundle --external npm:@supabase/supabase-js@2 supabase/functions/create-donation/index.ts -o build/supabase-dashboard/create-donation.js
deno bundle --external npm:@supabase/supabase-js@2 supabase/functions/sync-donation-status/index.ts -o build/supabase-dashboard/sync-donation-status.js
deno bundle --external npm:@supabase/supabase-js@2 supabase/functions/midtrans-notification/index.ts -o build/supabase-dashboard/midtrans-notification.js
```

Ketiga file di `build/supabase-dashboard/` dibuat dari source dan tidak perlu di-commit. Untuk setiap nama fungsi di atas, buka **Edge Functions → Deploy a new function → Via Editor**, tempel file JavaScript yang sesuai ke `index.ts`, gunakan nama fungsi persis, lalu deploy. Nonaktifkan **Verify JWT** untuk ketiganya: dua fungsi aplikasi memeriksa JWT melalui `auth.getUser()`, webhook memeriksa signature dan API status Midtrans.

### Lewat CLI (alternatif)

```powershell
npx supabase functions deploy create-donation --project-ref qiapjprevekcaedrvqfk --no-verify-jwt
npx supabase functions deploy sync-donation-status --project-ref qiapjprevekcaedrvqfk --no-verify-jwt
npx supabase functions deploy midtrans-notification --project-ref qiapjprevekcaedrvqfk --no-verify-jwt
```

### Secrets

Di **Edge Functions → Secrets**, isi:

- `MIDTRANS_SERVER_KEY`: Server Key **sandbox**, dari dashboard Midtrans.
- `MIDTRANS_IS_PRODUCTION`: `false`.
- Bila kunci bawaan environment tidak tersedia: `ITSBISA_PUBLISHABLE_KEY` dan `ITSBISA_SECRET_KEY` dari pengaturan API proyek Supabase. Kunci secret/service role hanya untuk Edge Functions.

Jangan menaruh secret atau password di Flutter, SQL, commit, atau chat.

## 3. Midtrans, penutupan otomatis, dan admin

Di Midtrans Sandbox → pengaturan Payment Notification URL, gunakan:

`https://qiapjprevekcaedrvqfk.supabase.co/functions/v1/midtrans-notification`

Aktifkan extension `pg_cron` di Supabase, lalu jalankan terpisah di SQL Editor:

```sql
select cron.schedule('itsbisa-close-campaigns', '*/15 * * * *', $$select public.close_due_campaigns();$$);
select jobid, jobname, schedule, command from cron.job;
```

Pastikan hanya satu job penutupan yang aktif. Nama job yang sama memperbarui jadwal tersebut; periksa juga job lama dengan nama lain. `close_due_campaigns()` menutup kampanye dana (target/tenggat) dan kampanye barang (tenggat). Untuk uji tanpa menunggu cron: `select public.close_due_campaigns();`.

Pilih akun terdaftar sebagai admin melalui SQL Editor (ganti email contoh):

```sql
update public.profiles set role='admin'
where id=(select id from auth.users where email='admin-anda@student.its.ac.id');
```

## 4. Perilaku dan pemulihan pembayaran

- Transaksi baru hanya pada kampanye `money` aktif sebelum tenggat. Nominal Rp5.000–Rp100.000.000 tanpa desimal.
- Checkout memakai UUID `request_id`. Retry mempertahankan pesanan dan payload yang sama, termasuk setelah aplikasi dibuka ulang melalui **Riwayat → Detail → Pulihkan Checkout**.
- Timeout pembuatan Snap bersifat ambigu: pesanan dipertahankan dan tidak otomatis ditandai gagal. Jika Midtrans menerima pesanan tetapi respons token hilang, pemulihan URL memerlukan pemeriksaan pengelola di Midtrans; jangan membuat pesanan pengganti atau membersihkan claim tanpa memastikan pesanan lama tidak bisa dibayar.
- Waktu kedaluwarsa lokal hanya menonaktifkan lanjut bayar. Status resmi diambil server; HTTP 404 Core API dapat terjadi sebelum pengguna memilih metode pembayaran dan tidak berarti transaksi gagal.
- Pencairan diblokir selama ada pembayaran tertunda, termasuk checkout yang belum dapat direkonsiliasi. Periksa setiap `order_id` di Midtrans; jangan memaksa status kedaluwarsa hanya berdasarkan jam lokal.
- Settlement duplikat tidak menggandakan saldo. Pembayaran lama yang berhasil setelah kampanye ditutup tetap dihitung. Saldo diperiksa lagi saat konfirmasi pencairan.
- Refund parsial, status tak dikenal, atau refund setelah dana dicairkan menandai `payment_transactions.needs_review`. Saldo tidak otomatis dikurangi secara penuh. Pengelola harus memeriksa payload dan riwayat Midtrans sebelum memperbaiki data; pencairan baru diblokir selama tanda pemeriksaan belum diselesaikan. UI pengelolaan refund belum termasuk cakupan ini.
- Draf yang tertinggal dapat dibatalkan melalui Kampanye Saya → Kelola → Batalkan Draf. Data pengajuan yang sudah terkirim tidak dibersihkan karena respons jaringan hilang.
- Publikasi laporan hanya setelah pencairan, maksimal enam gambar, sekali per kampanye. Ringkasan menggunakan nominal transfer aktual.

## 5. Pengujian sebelum merge

```powershell
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --debug --no-pub
deno check supabase/functions/create-donation/index.ts supabase/functions/sync-donation-status/index.ts supabase/functions/midtrans-notification/index.ts
deno test --allow-env supabase/functions/payment_test.ts
```

Uji SQL terisolasi dengan tabel, constraint, policy, dan trigger dari dump v2:

```powershell
npm.cmd install --prefix .cache/sql-validation --no-save --package-lock=false @electric-sql/pglite
node tool/test_v2_migration.mjs 'C:\lokasi\dump-postgres-202611211733-v2.sql'
```

Harness memakai PostgreSQL WASM dengan stub layanan Auth dan Storage; ini menguji logika SQL/RLS, bukan layanan Storage HTTP, jaringan Midtrans, scheduler aktual, atau konkurensi antar koneksi.

Siapkan tiga akun ITS terverifikasi untuk uji Android (dana):

1. Penggalang mengisi nama/rekening, mengajukan kampanye diri sendiri dan atas nama orang lain dengan consent.
2. Admin mencoba penolakan beralasan dan persetujuan. Hanya kampanye disetujui muncul dalam daftar dana.
3. Donatur membayar melalui simulator Midtrans, kembali ke aplikasi, lalu memeriksa status dan saldo. Uji juga pending, lanjut bayar, pembatalan, dan kedaluwarsa.
4. Uji penutupan karena target dan tenggat; kampanye selesai menolak transaksi baru tetapi tetap menerima konfirmasi pembayaran lama.
5. Penggalang meminta pencairan, admin meminta perbaikan, penggalang mengubah rekening dan kirim ulang, admin mengunggah bukti simulasi.
6. Penggalang menerbitkan laporan dan donatur melihat bukti pada detail. Coba akses halaman pemilik/admin dari akun lain dan pastikan ditolak.

Uji barang ada di §7. Catat hasil sebenarnya di PR. Jangan nyatakan siap merge sebelum backend diterapkan dan uji Android/Midtrans lengkap lulus. Akun dan password uji tidak boleh dicantumkan dalam bukti pengujian.

## 6. Pemulihan penerapan

Jika penerapan gagal, transaksi SQL mengembalikan perubahan secara atomik. Jika backend sudah berhasil diterapkan tetapi aplikasi bermasalah, jalankan kembali versi aplikasi sebelumnya dan hentikan sementara job baru bila perlu. Jangan menghapus kolom, transaksi, bukti, atau tabel barang untuk rollback; migrasi ini bersifat tambahan. Bila Edge Function bermasalah, deploy kembali versi fungsi sebelumnya dan periksa transaksi pending sebelum mencoba pembayaran baru.

## 7. Donasi barang, sisi pemilik (F15)

Tidak ada migrasi baru: tabel, constraint, policy, dan RPC barang sudah ada di schema v2. Aplikasi memakai yang sudah ada.

| Tabel / RPC | Dipakai untuk | Aturan penting dari database |
|---|---|---|
| `campaigns` (`campaign_type='goods'`) | Kampanye barang | `target_amount` wajib NULL, `collected_amount` 0, tidak bisa `disbursed` |
| `campaign_goods_needs` | Kebutuhan (nama, jumlah, satuan, keterangan) | Hanya bisa diisi saat kampanye masih draf; `submit_campaign` menolak tanpa minimal satu kebutuhan |
| `goods_donations` | Tawaran donatur | Status `offered → accepted/rejected → received` (atau `cancelled`); ditolak wajib alasan |
| `goods_handovers` | Jadwal & penerimaan | `received_at` wajib disertai foto bukti |
| `review_goods_donation` | Terima/tolak tawaran | Hanya status `offered`; terima wajib ada minimal satu foto tawaran; tolak wajib alasan |
| `schedule_goods_handover` | Lokasi + waktu serah terima | Hanya status `accepted`; jadwal harus di masa depan |
| `confirm_goods_receipt` | "Tandai diterima" + path foto bukti | Hanya status `accepted` yang sudah dijadwalkan; foto wajib; menambah progres kebutuhan |

Kampanye barang tidak termasuk `get_money_campaigns`, jadi aplikasi membacanya langsung dari tabel `campaigns` untuk Kampanye Saya, detail pemilik, dan antrean admin (`CampaignService.fetchGoodsCampaigns`). Rekening tidak diwajibkan untuk kampanye barang.

File yang terlibat:

| File | Isi |
|---|---|
| `lib/screens/barang/goods_owner_pages.dart` | S03.04 Kebutuhan Barang, Kelola Kampanye barang + Tawaran Masuk (S03.09/S06.05), Tinjau Tawaran (S06.06), Konfirmasi Penerimaan (S06.08), `GoodsNeedsList` untuk admin |
| `lib/models/goods.dart` | Model kebutuhan, tawaran, jadwal |
| `lib/services/goods_service.dart` | Baca kebutuhan/tawaran, panggil tiga RPC, unggah bukti |
| `lib/services/campaign_service.dart` | `CampaignDraft` tipe barang + kebutuhan, `fetchGoodsCampaigns`, simpan kebutuhan saat pengajuan |
| `lib/services/admin_service.dart` | Antrean admin ikut menampilkan kampanye barang |
| `create_campaign_type_page.dart`, `submit_campaign_page.dart`, `submit_review_page.dart`, `my_campaigns_page.dart`, `campaign_detail_page.dart`, `admin_review_page.dart` | Mengaktifkan Bantuan Barang dan mengarahkan kampanye barang ke Kelola Barang |

### Uji akhir (kriteria selesai)

1. **Pemilik**: Ajukan → Pilih Bantuan Barang → isi informasi, penerima, dokumen → Kebutuhan Barang (contoh: Buku bacaan, 50, buku; Tas kuliah, 15, tas) → Tinjau → Kirim. Kampanye Saya menampilkan *Bantuan Barang · Menunggu Verifikasi*.
2. **Admin**: Dashboard → Verifikasi Kampanye → kampanye barang muncul → Tinjau menampilkan daftar kebutuhan → Setujui.
3. **Tawaran**: dari akun donatur lain melalui halaman Tawarkan Barang (Thoriq). Selama halaman itu belum jadi, tawaran uji dapat dibuat di SQL Editor (melewati RLS, hanya untuk proyek uji):

   ```sql
   insert into public.goods_donations (campaign_id, need_id, donor_id, item_name, item_condition, quantity, unit, message, status)
   select n.campaign_id, n.id,
          (select id from auth.users where email = 'donatur-uji@student.its.ac.id'),
          n.item_name, 'Layak pakai', 5, n.unit, 'Tawaran uji', 'offered'
   from public.campaign_goods_needs n
   join public.campaigns c on c.id = n.campaign_id
   where c.title = 'JUDUL KAMPANYE BARANG ANDA' and c.status = 'active'
   limit 1
   returning id;

   -- Menerima tawaran mewajibkan minimal satu foto. Isi <ID_TAWARAN> dari hasil di atas.
   insert into public.goods_donation_photos (goods_donation_id, file_path)
   values ('<ID_TAWARAN>', 'uji/foto-contoh.jpg');
   ```

   Foto contoh ini tidak punya berkas di Storage, jadi halaman Tinjau menampilkan "1 foto dilampirkan" tanpa gambar. Itu wajar untuk uji.

4. **Pemilik**: Kampanye Saya → Kelola Kampanye → Tawaran barang masuk → **Tinjau Tawaran** → Terima + lokasi + jadwal → Simpan. Status menjadi *Dijadwalkan*.
5. **Pemilik**: **Tandai Diterima** → lampirkan foto → Konfirmasi. Status menjadi *Diterima*, progres kebutuhan bertambah (misalnya Buku bacaan 5/50).
6. Uji juga **Tolak** dengan alasan, dan pastikan tawaran tidak menambah progres sebelum diterima.

Di luar cakupan F15 sisi pemilik: form tawaran donatur (Thoriq), penyaluran dan laporan barang (Lafrel), kabar terbaru, notifikasi, lencana.
