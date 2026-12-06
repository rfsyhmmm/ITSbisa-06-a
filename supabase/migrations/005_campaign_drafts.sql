-- Draf isian form pengajuan kampanye (simpan otomatis, F05).
-- Tabel baru; tidak mengubah tabel campaigns maupun RPC yang sudah ada.
-- Aman dijalankan berulang. Satu draf per pengguna untuk tiap jenis kampanye.
begin;

create table if not exists public.campaign_drafts (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null default auth.uid()
    references public.profiles(id) on delete cascade,
  campaign_type text not null default 'money'
    check (campaign_type in ('money', 'goods')),
  payload jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  unique (owner_id, campaign_type)
);

alter table public.campaign_drafts enable row level security;

grant select, insert, update, delete on public.campaign_drafts to authenticated;

drop policy if exists campaign_drafts_select on public.campaign_drafts;
create policy campaign_drafts_select on public.campaign_drafts
for select to authenticated using (owner_id = (select auth.uid()));

drop policy if exists campaign_drafts_insert on public.campaign_drafts;
create policy campaign_drafts_insert on public.campaign_drafts
for insert to authenticated with check (owner_id = (select auth.uid()));

drop policy if exists campaign_drafts_update on public.campaign_drafts;
create policy campaign_drafts_update on public.campaign_drafts
for update to authenticated
using (owner_id = (select auth.uid()))
with check (owner_id = (select auth.uid()));

drop policy if exists campaign_drafts_delete on public.campaign_drafts;
create policy campaign_drafts_delete on public.campaign_drafts
for delete to authenticated using (owner_id = (select auth.uid()));

commit;
