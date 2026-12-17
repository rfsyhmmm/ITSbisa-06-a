-- ITSbisa | F18 Notifikasi (Ailsa) — jalankan SETELAH 012_badge_catalog.sql
--
-- Isi migration:
--   1. Kolom is_read & created_at pada public.notifications (jika belum ada).
--   2. RLS: pengguna hanya bisa membaca, menandai dibaca, dan menghapus
--      notifikasi miliknya sendiri.
--   3. Trigger notifikasi otomatis:
--      a. Pemilik kampanye: ada tawaran donasi barang baru.
--      b. Donatur: mendapat lencana baru.
--      c. Donatur: pemilik kampanye memposting kabar terbaru.
--      (Notifikasi "donasi dana masuk" untuk pemilik kampanye sudah dibuat
--       di apply_payment_notification pada migration 003, type 'donation_received'.)
--   4. Tabel notifications ditambahkan ke publikasi supabase_realtime.
--
-- Aman dijalankan berulang (idempoten).

begin;

-- ---------------------------------------------------------------------------
-- 1. Kolom tambahan
-- ---------------------------------------------------------------------------
alter table public.notifications
    add column if not exists is_read boolean not null default false;

alter table public.notifications
    add column if not exists created_at timestamptz not null default now();

create index if not exists notifications_user_created_idx
    on public.notifications (user_id, created_at desc);

create index if not exists notifications_user_unread_idx
    on public.notifications (user_id)
    where is_read = false;

-- ---------------------------------------------------------------------------
-- 2. RLS: hanya pemilik notifikasi
-- ---------------------------------------------------------------------------
alter table public.notifications enable row level security;

drop policy if exists notifications_select_own on public.notifications;
create policy notifications_select_own on public.notifications
    for select to authenticated
    using (user_id = auth.uid());

drop policy if exists notifications_update_own on public.notifications;
create policy notifications_update_own on public.notifications
    for update to authenticated
    using (user_id = auth.uid())
    with check (user_id = auth.uid());

drop policy if exists notifications_delete_own on public.notifications;
create policy notifications_delete_own on public.notifications
    for delete to authenticated
    using (user_id = auth.uid());

-- Pengguna hanya boleh mengubah status baca, bukan isi notifikasi.
revoke update on public.notifications from authenticated;
grant select, delete on public.notifications to authenticated;
grant update (is_read) on public.notifications to authenticated;

-- ---------------------------------------------------------------------------
-- 3a. Tawaran donasi barang baru -> pemilik kampanye
-- ---------------------------------------------------------------------------
create schema if not exists itsbisa_private;

create or replace function itsbisa_private.notify_goods_offer_created()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
    v_owner_id uuid;
    v_title text;
begin
    select c.owner_id, c.title
    into v_owner_id, v_title
    from public.campaigns c
    where c.id = new.campaign_id;

    if v_owner_id is not null and v_owner_id is distinct from new.donor_id then
        insert into public.notifications (user_id, type, title, message, reference_id)
        values (
            v_owner_id,
            'goods_offer',
            'Ada donasi barang baru',
            'Seseorang menawarkan ' || coalesce(new.quantity::text || ' ', '')
                || coalesce(new.unit || ' ', '') || '"' || coalesce(new.item_name, 'barang')
                || '" untuk kampanye "' || coalesce(v_title, '-') || '". Segera tinjau tawarannya.',
            new.id
        );
    end if;
    return new;
exception when others then
    -- Notifikasi tidak boleh menggagalkan donasi barang.
    raise warning 'notify_goods_offer_created: %', sqlerrm;
    return new;
end;
$$;

drop trigger if exists trg_notify_goods_offer_created on public.goods_donations;
create trigger trg_notify_goods_offer_created
    after insert on public.goods_donations
    for each row execute function itsbisa_private.notify_goods_offer_created();

-- ---------------------------------------------------------------------------
-- 3b. Lencana baru -> donatur
-- ---------------------------------------------------------------------------
create or replace function itsbisa_private.notify_badge_awarded()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
    v_name text;
begin
    select b.name into v_name from public.badges b where b.id = new.badge_id;

    insert into public.notifications (user_id, type, title, message, reference_id)
    values (
        new.user_id,
        'badge_awarded',
        'Lencana baru diperoleh',
        'Selamat! Anda mendapatkan lencana "' || coalesce(v_name, 'baru') || '". Lihat koleksinya di Profil.',
        new.badge_id
    );
    return new;
exception when others then
    raise warning 'notify_badge_awarded: %', sqlerrm;
    return new;
end;
$$;

drop trigger if exists trg_notify_badge_awarded on public.user_badges;
create trigger trg_notify_badge_awarded
    after insert on public.user_badges
    for each row execute function itsbisa_private.notify_badge_awarded();

-- ---------------------------------------------------------------------------
-- 3c. Kabar terbaru kampanye -> semua donatur kampanye tersebut
-- ---------------------------------------------------------------------------
create or replace function itsbisa_private.notify_campaign_update_published()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
    v_owner_id uuid;
    v_title text;
begin
    if coalesce(new.is_published, true) = false then
        return new;
    end if;

    select c.owner_id, c.title
    into v_owner_id, v_title
    from public.campaigns c
    where c.id = new.campaign_id;

    insert into public.notifications (user_id, type, title, message, reference_id)
    select donor_id,
           'campaign_update',
           'Kabar terbaru kampanye',
           'Kampanye "' || coalesce(v_title, '-') || '" membagikan kabar terbaru: '
               || coalesce(new.title, ''),
           new.campaign_id
    from (
        select d.donor_id
        from public.donations d
        where d.campaign_id = new.campaign_id
          and d.status = 'paid'
          and d.donor_id is not null
        union
        select g.donor_id
        from public.goods_donations g
        where g.campaign_id = new.campaign_id
          and g.status in ('accepted', 'received')
          and g.donor_id is not null
    ) donors
    where donor_id is distinct from v_owner_id;

    return new;
exception when others then
    raise warning 'notify_campaign_update_published: %', sqlerrm;
    return new;
end;
$$;

drop trigger if exists trg_notify_campaign_update_published on public.campaign_updates;
create trigger trg_notify_campaign_update_published
    after insert on public.campaign_updates
    for each row execute function itsbisa_private.notify_campaign_update_published();

revoke all on function itsbisa_private.notify_goods_offer_created() from public;
revoke all on function itsbisa_private.notify_badge_awarded() from public;
revoke all on function itsbisa_private.notify_campaign_update_published() from public;

-- ---------------------------------------------------------------------------
-- 4. Realtime
-- ---------------------------------------------------------------------------
do $$
begin
    if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
       and not exists (
           select 1 from pg_publication
           where pubname = 'supabase_realtime' and puballtables
       )
       and not exists (
           select 1 from pg_publication_tables
           where pubname = 'supabase_realtime'
             and schemaname = 'public'
             and tablename = 'notifications'
       ) then
        alter publication supabase_realtime add table public.notifications;
    end if;
end;
$$;

commit;

notify pgrst, 'reload schema';
