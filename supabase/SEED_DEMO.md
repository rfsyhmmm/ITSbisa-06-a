# Seeder interaktif ITSbisa

## Cara paling mudah

Klik dua kali **seed-demo.bat** di folder proyek, atau jalankan dari terminal:

```powershell
python tool/seed_demo.py
```

Program akan membuka menu dan tetap terbuka setelah selesai/gagal. Pilih **0** untuk keluar.

## Urutan penggunaan

1. Pilih **1** untuk melihat tujuh akun dan 14 kampanye yang akan dibuat. Preview belum menulis apa pun.
2. Tekan Enter untuk kembali ke menu, lalu pilih **2**.
3. URL proyek sudah diisi. Tekan Enter untuk mempertahankannya.
4. Masukkan **secret key atau legacy service_role key** dari proyek uji di Supabase Dashboard > Settings/API Keys. Key dan password disembunyikan saat diketik. Key ini berbeda dari password akun admin dan publishable/anon key. Jangan kirim key ke chat atau Git.
5. Masukkan password bersama yang sudah ditentukan untuk akun anggota. Tidak perlu mengisi environment lewat PowerShell jika memakai menu ini.
6. Pilih **3** untuk menguji akses Admin API dan tabel kampanye. Jika gagal, pesan tetap terlihat dan Anda bisa kembali ke menu 2.
7. Pilih **4** untuk membuat akun/kampanye sambil mempertahankan password akun lama, atau **5** untuk menyamakan password seluruh tujuh akun anggota dengan password input. Opsi 5 juga mengonfirmasi email akun anggota untuk pengujian.
8. Periksa URL tujuan. Ketik **JALANKAN** untuk mulai. Input lain membatalkan proses.
9. Tunggu langkah [1/4] sampai [4/4] dan pesan SELESAI. Tekan Enter untuk kembali ke menu. Refresh Home/Donasi/Kampanye Saya di Flutter.

Key dan password hanya berada di memori selama program berjalan. Tidak disimpan ke file. Penutupan terminal membuang konfigurasi tersebut. Jika ingin ganti nilainya, gunakan menu 2; Enter mempertahankan nilai sebelumnya.

## Isi data demo

- Akun anggota: 5026241009, 5026241086, 5026241102, 5026241116, 5026241124, 5026241174, 5026241199, semuanya memakai domain @student.its.ac.id.
- 14 kampanye dana berlabel [DEMO], dua per anggota: 12 aktif, satu pending review, satu draf.
- Lima kategori, target dan tenggat beragam, serta dokumen PDF simulasi.
- Saldo awal nol; tidak membuat pembayaran berhasil palsu. Sampul memakai tampilan default aplikasi.
- Role dan rekening lama tidak ditimpa. Akun admin terpisah tidak diubah.

## Jika gagal

- **401/403:** periksa secret/service_role key dan proyek tujuan. Password login aplikasi tidak memberi hak Admin API.
- **404/schema belum tersedia:** pastikan migrasi 003 dan bucket campaign-documents tersedia.
- **Internet putus:** program kembali ke menu. Jalankan lagi setelah koneksi pulih.
- **Profil akun tidak terbentuk:** periksa trigger create_profile pada database sebelum mengulang.

UUID kampanye stabil. Menjalankan ulang tidak menggandakan kampanye, dan status/saldo kampanye non-draf yang sudah ada dipertahankan. Operasi akun, database dan Storage bukan satu transaksi global: jika gagal, sebagian data dapat sudah dibuat; retry melanjutkan data draf tersebut. Tidak ada penghapusan massal otomatis.

Seeder menggunakan akses pengelola dan menetapkan status demo secara langsung. Data ini bukan bukti bahwa alur persetujuan admin atau verifikasi kepemilikan email sudah diuji. Gunakan pada proyek pengujian.

## Mode perintah langsung (opsional)

Menu adalah perilaku default. Otomatisasi tetap tersedia:

```powershell
python tool/seed_demo.py --preview
# Memerlukan SUPABASE_URL, ITSBISA_SECRET_KEY, ITSBISA_SEED_PASSWORD di environment:
python tool/seed_demo.py --apply
python tool/seed_demo.py --apply --reset-passwords
```

Tes offline:

```powershell
python -m unittest discover -s tool -p test_seed_demo.py
```
