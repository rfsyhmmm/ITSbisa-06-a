-- ITSbisa | Wave 1 P1: Publikasi Supabase Realtime (#9/#20) & pembersihan draf
-- form secara atomik saat pengajuan kampanye (#5).
--
-- Aman dijalankan berulang (idempoten).

begin;

-- ---------------------------------------------------------------------------
-- 1. Tambahkan semua tabel publik ITSbisa ke publikasi supabase_realtime
--    (idempoten, melewati tabel yang belum ada pada lingkungan lama).
--    RLS dan hak SELECT yang ada tetap membatasi event untuk tiap pengguna.
-- ---------------------------------------------------------------------------
do $$
declare
    v_table_name text;
begin
    if not exists (
        select 1
        from pg_publication
        where pubname = 'supabase_realtime'
    ) then
        create publication supabase_realtime;
    end if;

    if exists (
        select 1
        from pg_publication
        where pubname = 'supabase_realtime'
          and puballtables
    ) then
        return;
    end if;

    foreach v_table_name in array array[
        'campaigns',
        'donations',
        'profiles',
        'disbursements',
        'campaign_updates',
        'fund_usage_reports',
        'campaign_reviews',
        'campaign_beneficiaries',
        'campaign_documents',
        'campaign_drafts',
        'campaign_goods_needs',
        'goods_donations',
        'goods_handovers',
        'goods_distributions',
        'goods_distribution_items',
        'goods_delivery_reports',
        'user_badges'
    ] loop
        if exists (
            select 1
            from information_schema.tables t
            where t.table_schema = 'public'
              and t.table_name = v_table_name
              and t.table_type = 'BASE TABLE'
        ) and not exists (
            select 1
            from pg_publication_tables p
            where p.pubname = 'supabase_realtime'
              and p.schemaname = 'public'
              and p.tablename = v_table_name
        ) then
            execute format(
                'alter publication supabase_realtime add table public.%I',
                v_table_name
            );
        end if;
    end loop;
end
$$;

-- ---------------------------------------------------------------------------
-- 2. Pengajuan kampanye: pertahankan seluruh validasi + hapus draf form
--    (public.campaign_drafts) secara atomik dalam transaksi yang sama (#5).
-- ---------------------------------------------------------------------------
create or replace function public.submit_campaign(p_campaign_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_campaign public.campaigns%rowtype;
    v_profile public.profiles%rowtype;
    v_is_self boolean;
begin
    if not itsbisa_private.is_verified_user() then
        raise exception 'Akun ITS aktif dan terverifikasi diperlukan';
    end if;

    select c.*
    into v_campaign
    from public.campaigns c
    where c.id = p_campaign_id
      and c.owner_id = auth.uid()
      and c.status = 'draft'
    for update;

    if not found then
        raise exception 'Draf kampanye tidak ditemukan atau bukan milik Anda';
    end if;

    if v_campaign.deadline <= now() then
        raise exception 'Tenggat kampanye harus di masa depan';
    end if;

    if not exists (
        select 1
        from public.categories cat
        where cat.id = v_campaign.category_id
          and cat.is_active
    ) then
        raise exception 'Kategori kampanye tidak aktif atau tidak ditemukan';
    end if;

    if v_campaign.campaign_type = 'money' then
        select p.*
        into v_profile
        from public.profiles p
        where p.id = v_campaign.owner_id;

        if not found
           or v_profile.payout_method is null
           or nullif(btrim(v_profile.payout_method::text), '') is null
           or nullif(btrim(v_profile.bank_name), '') is null
           or nullif(btrim(v_profile.account_number), '') is null
           or nullif(btrim(v_profile.account_holder), '') is null then
            raise exception 'Lengkapi rekening pencairan di profil terlebih dahulu';
        end if;
    elsif v_campaign.campaign_type = 'goods' then
        if not exists (
            select 1
            from public.campaign_goods_needs n
            where n.campaign_id = p_campaign_id
        ) then
            raise exception 'Tambahkan minimal satu kebutuhan barang sebelum mengajukan kampanye';
        end if;
    else
        raise exception 'Jenis kampanye tidak valid';
    end if;

    select b.is_self
    into v_is_self
    from public.campaign_beneficiaries b
    where b.campaign_id = p_campaign_id
    limit 1;

    if not found then
        raise exception 'Data penerima manfaat wajib dilengkapi sebelum mengajukan kampanye';
    end if;

    if not exists (
        select 1
        from public.campaign_documents d
        where d.campaign_id = p_campaign_id
    ) then
        raise exception 'Unggah minimal satu dokumen pendukung sebelum mengajukan kampanye';
    end if;

    if not coalesce(v_is_self, false) and not exists (
        select 1
        from public.campaign_documents d
        where d.campaign_id = p_campaign_id
          and d.document_type = 'consent'
    ) then
        raise exception 'Surat persetujuan penerima manfaat wajib diunggah jika bukan untuk diri sendiri';
    end if;

    update public.campaigns
    set status = 'pending_review'
    where id = p_campaign_id;

    if to_regclass('public.campaign_drafts') is not null then
        delete from public.campaign_drafts
        where owner_id = v_campaign.owner_id
          and campaign_type = v_campaign.campaign_type;
    end if;

    return p_campaign_id;
end;
$$;

revoke all on function public.submit_campaign(uuid) from public, anon, authenticated;
grant execute on function public.submit_campaign(uuid) to authenticated;

notify pgrst, 'reload schema';

commit;
