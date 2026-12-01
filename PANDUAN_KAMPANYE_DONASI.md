# Penerapan dan pengujian alur dana ITSbisa (Supabase v2)

Branch: `experimental/kampanye-donasi`. Acuan: dokumen perancangan ITSbisa halaman 14–18 dan 27–33. Pembayaran memakai Midtrans Sandbox; pencairan berupa simulasi manual admin.

## 1. Database yang sudah ada

### Pembaruan halaman melalui Realtime

Setelah backend dana v2 siap, jalankan seluruh `supabase/migrations/004_realtime_page_updates.sql` melalui SQL Editor. File ini menambahkan tabel terkait ke publication `supabase_realtime` dan dapat dijalankan ulang. Periksa hasilnya melalui Database → Publications → supabase_realtime. Policy RLS dan grant yang sudah ada menentukan data yang diterima pengguna.

Aplikasi berlangganan perubahan hanya selama halaman terlihat. Event yang datang berdekatan digabung selama 500 milidetik sebelum membaca data terbaru. Halaman juga mengambil data ketika kembali dari halaman lain atau aplikasi kembali aktif. Data yang sudah ada tetap terlihat selama refresh. Cek Status Pembayaran menjalankan rekonsiliasi ke Midtrans jika pembayaran masih tertunda.

Untuk verifikasi, biarkan halaman diam selama satu menit dan pastikan daftar tetap terlihat. Ubah data terkait dari akun lain atau selesaikan pembayaran Sandbox, lalu pastikan halaman aktif berubah. Uji juga kembali dari background. Pengiriman event langsung memerlukan publication yang sudah aktif. Sebelum publication diterapkan, pengambilan data saat navigasi, resume, serta refresh manual tetap dapat digunakan.

Gunakan proyek Supabase yang sama dengan `lib/main.dart`. Buat backup sebelum penerapan dan periksa apakah struktur aktif masih sesuai dump v2.

Di Dashboard proyek → **SQL Editor → New query**, salin **seluruh** isi `supabase/migrations/003_money_flow_v2.sql`, kemudian Run. Untuk proyek v2 ini **jangan menjalankan 002 dan jangan menjalankan `supabase db push`**, karena 002 merupakan migrasi eksperimental lama. File 003 berdiri sendiri di atas skema v2 dan telah diuji dapat dijalankan ulang.

Migrasi menambah RPC khusus uang `get_money_campaigns` dan `create_money_donation`, redirect pembayaran, idempotensi checkout, pemeriksaan pencairan/laporan, serta policy empat bucket. Tabel barang, fungsi serah terima, dan trigger lencana tetap dipertahankan. `close_due_campaigns()` menjadi satu pintu penutupan kampanye v2. Jika nama/tipe objek aktif berbeda, hentikan dan periksa perbedaannya; jangan menghapus tabel untuk memaksa migrasi lolos.

Bucket yang diharapkan:

| Bucket | Akses | Batas per berkas |
|---|---|---|
| campaign-covers | Publik | 5 MB, JPG/PNG/WebP |
| campaign-documents | Privat | 10 MB, JPG/PNG/PDF |
| report-evidence | Publik | 5 MB, JPG/PNG/WebP |
| transfer-proofs | Privat | 5 MB, JPG/PNG/PDF |

Jika bucket sudah ada, periksa pengaturannya karena migrasi tidak menimpa bucket yang ada. Bukti terpublikasi dilindungi dari penghapusan oleh cleanup aplikasi.

Setelah migrasi selesai, jalankan `supabase/verify_money_backend.sql` di SQL Editor. Semua nilai `ready` dan `admin_ready` harus true. UPDATE role admin saja tidak mengatasi fungsi/kolom yang hilang. Bila objek sudah terverifikasi namun API masih memakai schema cache lama, jalankan `notify pgrst, 'reload schema';` lalu muat ulang aplikasi. Uji pemanggilan daftar dan riwayat melalui aplikasi dengan sesi login; SQL Editor saja tidak membuktikan grant/RLS sesi pengguna benar.

Pada aplikasi, backend yang belum siap menampilkan pesan konfigurasi tanpa tombol Coba lagi. Gangguan jaringan tetap menyediakan Coba lagi. Tampilan kosong hanya digunakan setelah permintaan berhasil tanpa hasil. Halaman Tinjau Pengajuan menjelaskan tahap berikutnya; status menunggu verifikasi baru berlaku setelah server mengonfirmasi pengiriman.

## 2. Edge Functions melalui Dashboard

Jalankan dari folder proyek untuk membuat file tunggal siap tempel (Deno diperlukan):

```powershell
deno bundle --external npm:@supabase/supabase-js@2 supabase/functions/create-donation/index.ts -o build/supabase-dashboard/create-donation.js
deno bundle --external npm:@supabase/supabase-js@2 supabase/functions/sync-donation-status/index.ts -o build/supabase-dashboard/sync-donation-status.js
deno bundle --external npm:@supabase/supabase-js@2 supabase/functions/midtrans-notification/index.ts -o build/supabase-dashboard/midtrans-notification.js
```

Ketiga file di `build/supabase-dashboard/` dibuat dari source dan tidak perlu di-commit. Untuk setiap nama fungsi di atas, buka **Edge Functions → Deploy a new function → Via Editor**, tempel file JavaScript yang sesuai ke `index.ts`, gunakan nama fungsi persis, lalu deploy. Nonaktifkan **Verify JWT** untuk ketiganya: dua fungsi aplikasi memeriksa JWT melalui `auth.getUser()`, webhook memeriksa signature dan API status Midtrans.

Di **Edge Functions → Secrets**, isi:

- `MIDTRANS_SERVER_KEY`: Server Key **sandbox**, dari dashboard Midtrans.
- `MIDTRANS_IS_PRODUCTION`: `false`.
- Bila kunci bawaan environment tidak tersedia: `ITSBISA_PUBLISHABLE_KEY` dan `ITSBISA_SECRET_KEY` dari pengaturan API proyek Supabase. Kunci secret/service role hanya untuk Edge Functions.

Jangan menaruh secret atau password di Flutter, SQL, commit, atau chat.

Alternatif jika CLI sudah login:

```powershell
npx supabase functions deploy create-donation --project-ref qiapjprevekcaedrvqfk --no-verify-jwt
npx supabase functions deploy sync-donation-status --project-ref qiapjprevekcaedrvqfk --no-verify-jwt
npx supabase functions deploy midtrans-notification --project-ref qiapjprevekcaedrvqfk --no-verify-jwt
```

## 3. Midtrans dan penutupan otomatis

Di Midtrans Sandbox → pengaturan Payment Notification URL, gunakan:

`https://qiapjprevekcaedrvqfk.supabase.co/functions/v1/midtrans-notification`

Aktifkan extension `pg_cron` di Supabase, lalu jalankan terpisah di SQL Editor:

```sql
select cron.schedule('itsbisa-close-campaigns', '*/15 * * * *', $$select public.close_due_campaigns();$$);
select jobid, jobname, schedule, command from cron.job;
```

Pastikan hanya satu job penutupan yang aktif. Nama job yang sama memperbarui jadwal tersebut; periksa juga job lama dengan nama lain. Untuk uji tenggat tanpa menunggu cron: `select public.close_due_campaigns();`.

Pilih akun terdaftar sebagai admin melalui SQL Editor (ganti email contoh):

```sql
update public.profiles set role='admin'
where id=(select id from auth.users where email='admin-anda@student.its.ac.id');
```

## 4. Perilaku dan pemulihan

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

Siapkan tiga akun ITS terverifikasi untuk uji Android:

1. Penggalang mengisi nama/rekening, mengajukan kampanye diri sendiri dan atas nama orang lain dengan consent.
2. Admin mencoba penolakan beralasan dan persetujuan. Hanya kampanye disetujui muncul dalam daftar dana.
3. Donatur membayar melalui simulator Midtrans, kembali ke aplikasi, lalu memeriksa status dan saldo. Uji juga pending, lanjut bayar, pembatalan, dan kedaluwarsa.
4. Uji penutupan karena target dan tenggat; kampanye selesai menolak transaksi baru tetapi tetap menerima konfirmasi pembayaran lama.
5. Penggalang meminta pencairan, admin meminta perbaikan, penggalang mengubah rekening dan kirim ulang, admin mengunggah bukti simulasi.
6. Penggalang menerbitkan laporan dan donatur melihat bukti pada detail. Coba akses halaman pemilik/admin dari akun lain dan pastikan ditolak.

Catat hasil sebenarnya di PR. Jangan nyatakan siap merge sebelum backend diterapkan dan uji Android/Midtrans lengkap lulus. Akun dan password uji tidak boleh dicantumkan dalam bukti pengujian.

## 6. Pemulihan penerapan

Jika penerapan gagal, transaksi SQL mengembalikan perubahan secara atomik. Jika backend sudah berhasil diterapkan tetapi aplikasi bermasalah, jalankan kembali versi aplikasi sebelumnya dan hentikan sementara job baru bila perlu. Jangan menghapus kolom, transaksi, bukti, atau tabel barang untuk rollback; migrasi ini bersifat tambahan. Bila Edge Function bermasalah, deploy kembali versi fungsi sebelumnya dan periksa transaksi pending sebelum mencoba pembayaran baru.

Fitur susulan: donasi barang, koleksi lencana, CRUD kabar, UI notifikasi, profil lengkap, serta pengelolaan pengguna/kategori dan statistik admin.
