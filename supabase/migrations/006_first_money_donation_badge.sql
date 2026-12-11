-- Katalog dan pemberian lencana untuk donasi dana pertama.
-- Jalankan di atas skema v2 yang sudah memiliki trigger lencana donatur.
-- Jalankan sebagai satu pernyataan untuk melihat ringkasan hasil.
with existing_badge as (
  select id
  from public.badges
  where slug = 'donasi-dana-pertama'
    or (metric_type = 'money_count' and threshold = 1)
  order by (slug = 'donasi-dana-pertama') desc, is_active desc, created_at, id
  limit 1
), updated_badge as (
  update public.badges b
  set name = 'Donasi Dana Pertama',
      description = 'Selesaikan donasi dana pertama Anda.',
      icon_path = 'assets/images/badge_first_money_donation.png',
      metric_type = 'money_count',
      threshold = 1,
      is_active = true
  from existing_badge e
  where b.id = e.id
  returning b.id
), inserted_badge as (
  insert into public.badges
    (slug, name, description, icon_path, metric_type, threshold, is_active)
  select 'donasi-dana-pertama', 'Donasi Dana Pertama',
         'Selesaikan donasi dana pertama Anda.',
         'assets/images/badge_first_money_donation.png', 'money_count', 1, true
  where not exists (select 1 from updated_badge)
  returning id
), badge as (
  select id from updated_badge
  union all
  select id from inserted_badge
), eligible_donors as (
  select donor_id, coalesce(min(paid_at), now()) as awarded_at
  from public.donations
  where status = 'paid' and donor_id is not null
  group by donor_id
), awarded_badges as (
  insert into public.user_badges (user_id, badge_id, awarded_at)
  select eligible_donors.donor_id, badge.id, eligible_donors.awarded_at
  from eligible_donors cross join badge
  on conflict (user_id, badge_id) do nothing
  returning user_id
)
select 'Donasi Dana Pertama' as lencana,
       (select count(*) from badge) as lencana_aktif,
       (select count(*) from eligible_donors) as donatur_memenuhi_syarat,
       (select count(*) from awarded_badges) as lencana_baru;
