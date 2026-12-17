-- 012: Katalog lencana bertingkat (F17), seperti pencapaian Steam.
--
-- Tidak membuat tabel, kolom, atau fungsi baru. Hanya menambah baris ke
-- public.badges memakai jenis metrik yang sudah ada (money_count,
-- goods_count, total_count), lalu memberikan lencana yang sudah memenuhi
-- syarat kepada donatur lama. Donasi berikutnya ditangani trigger lencana
-- yang sudah ada (itsbisa_private.refresh_user_badges).
--
-- Aman dijalankan berulang: lencana yang slug-nya sudah ada, atau yang
-- jenis metrik + targetnya sudah dipakai lencana lain, dilewati.

with catalog(slug, name, description, icon_path, metric_type, threshold) as (
  values
    ('donasi-dana-pertama', 'Hello, World!',
     'Donasi dana pertama Anda berhasil dibayar.',
     'assets/images/badge_first_money_donation.png', 'money_count', 1),
    ('donatur-rutin', 'Combo x3',
     'Selesaikan 3 donasi dana yang berhasil dibayar.', null, 'money_count', 3),
    ('penyokong-setia', 'Sultan',
     'Selesaikan 10 donasi dana yang berhasil dibayar.', null, 'money_count', 10),
    ('pilar-kebaikan', 'Infinite Money Glitch',
     'Selesaikan 25 donasi dana yang berhasil dibayar.', null, 'money_count', 25),
    ('donasi-barang-pertama', 'Pakeeet!',
     'Donasi barang pertama Anda diterima penggalang.',
     null, 'goods_count', 1),
    ('berbagi-barang', 'Inventory Penuh',
     'Selesaikan 3 donasi barang hingga diterima penggalang.',
     null, 'goods_count', 3),
    ('gudang-kebaikan', 'Gacha Lootbox',
     'Selesaikan 10 donasi barang hingga diterima penggalang.',
     null, 'goods_count', 10),
    ('donasi-5-kali', 'Full Party',
     'Selesaikan 5 donasi dana atau barang secara total.',
     null, 'total_count', 5),
    ('sahabat-kampus', 'Main Character',
     'Selesaikan 15 donasi dana atau barang secara total.',
     null, 'total_count', 15),
    ('pahlawan-its', 'Certified Orang Baik',
     'Selesaikan 30 donasi dana atau barang secara total.',
     null, 'total_count', 30),
    ('legenda-itsbisa', 'LOH YA BOLEH WONG DIDONASIKAN KOK',
     'Selesaikan 50 donasi dana atau barang secara total.',
     null, 'total_count', 50)
)
insert into public.badges
  (slug, name, description, icon_path, metric_type, threshold, is_active)
select c.slug, c.name, c.description, c.icon_path, c.metric_type,
       c.threshold, true
from catalog c
where not exists (
  select 1 from public.badges b
  where b.slug = c.slug
     or (b.metric_type = c.metric_type and b.threshold = c.threshold)
);

-- Samakan nama dan deskripsi lencana katalog yang sudah ada
-- (misalnya donasi-dana-pertama dari migration 006).
update public.badges b
set name = c.name, description = c.description
from (values
  ('donasi-dana-pertama', 'Hello, World!', 'Donasi dana pertama Anda berhasil dibayar.'),
  ('donatur-rutin', 'Combo x3', 'Selesaikan 3 donasi dana yang berhasil dibayar.'),
  ('penyokong-setia', 'Sultan', 'Selesaikan 10 donasi dana yang berhasil dibayar.'),
  ('pilar-kebaikan', 'Infinite Money Glitch', 'Selesaikan 25 donasi dana yang berhasil dibayar.'),
  ('donasi-barang-pertama', 'Pakeeet!', 'Donasi barang pertama Anda diterima penggalang.'),
  ('berbagi-barang', 'Inventory Penuh', 'Selesaikan 3 donasi barang hingga diterima penggalang.'),
  ('gudang-kebaikan', 'Gacha Lootbox', 'Selesaikan 10 donasi barang hingga diterima penggalang.'),
  ('donasi-5-kali', 'Full Party', 'Selesaikan 5 donasi dana atau barang secara total.'),
  ('sahabat-kampus', 'Main Character', 'Selesaikan 15 donasi dana atau barang secara total.'),
  ('pahlawan-its', 'Certified Orang Baik', 'Selesaikan 30 donasi dana atau barang secara total.'),
  ('legenda-itsbisa', 'LOH YA BOLEH WONG DIDONASIKAN KOK', 'Selesaikan 50 donasi dana atau barang secara total.')
) as c(slug, name, description)
where b.slug = c.slug;

-- Berikan lencana yang sudah memenuhi syarat kepada donatur lama.
with money as (
  select donor_id as user_id, count(*) as n
  from public.donations
  where status = 'paid' and donor_id is not null
  group by donor_id
), goods as (
  select donor_id as user_id, count(*) as n
  from public.goods_donations
  where status = 'received' and donor_id is not null
  group by donor_id
), totals as (
  select coalesce(m.user_id, g.user_id) as user_id,
         coalesce(m.n, 0) as money_n,
         coalesce(g.n, 0) as goods_n
  from money m
  full join goods g on g.user_id = m.user_id
)
insert into public.user_badges (user_id, badge_id, awarded_at)
select t.user_id, b.id, now()
from totals t
join public.badges b on b.is_active
where case b.metric_type
        when 'money_count' then t.money_n
        when 'goods_count' then t.goods_n
        when 'total_count' then t.money_n + t.goods_n
        else 0
      end >= b.threshold
on conflict (user_id, badge_id) do nothing;

-- Ringkasan
select metric_type, threshold, name, is_active
from public.badges
order by metric_type, threshold;
