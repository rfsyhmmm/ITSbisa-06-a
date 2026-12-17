-- ITSbisa v2 | Wave 1A: Siklus kampanye uang, pembatalan pembayaran tertunda,
-- laporan penggunaan dana bertahap (multi-report), dan ringkasan dana untuk donatur.
-- Jalankan setelah 003_money_flow_v2.sql. Aman dijalankan berulang (idempoten).

begin;

-- ---------------------------------------------------------------------------
-- 1. Daftar & detail kampanye uang: kecualikan kampanye kadaluwarsa / target
--    tercapai dari daftar publik aktif, namun tetap bisa dilihat via detail,
--    milik sendiri (p_owner_only), atau filter status selesai/cair/dilaporkan.
-- ---------------------------------------------------------------------------
create or replace function public.get_money_campaigns(
    p_search text default null,
    p_category_id uuid default null,
    p_urgent_only boolean default false,
    p_campaign_id uuid default null,
    p_owner_only boolean default false,
    p_statuses text[] default null,
    p_limit integer default 20,
    p_offset integer default 0
)
returns table (
    id uuid,
    owner_id uuid,
    owner_name text,
    category_id uuid,
    category_name text,
    title text,
    story text,
    cover_image_url text,
    is_urgent boolean,
    target_amount numeric,
    collected_amount numeric,
    deadline timestamptz,
    status text,
    created_at timestamptz,
    donor_count bigint,
    campaign_type text
)
language sql stable security definer set search_path = ''
as $$
    select c.id, c.owner_id, coalesce(nullif(btrim(p.full_name), ''), 'Penggalang ITS')::text,
           c.category_id, cat.name::text, c.title::text, c.story, c.cover_image_url,
           -- Mendesak: ditandai admin, atau kampanye aktif yang masih berjalan dengan tenggat <= 7 hari.
           (c.is_urgent or (
               c.status = 'active'
               and c.deadline > now()
               and c.collected_amount < c.target_amount
               and c.deadline <= now() + interval '7 days'
           )),
           c.target_amount, c.collected_amount, c.deadline, c.status, c.created_at,
           (select count(*) from public.donations d where d.campaign_id = c.id and d.status = 'paid'), c.campaign_type
    from public.campaigns c
    join public.categories cat on cat.id = c.category_id
    left join public.profiles p on p.id = c.owner_id
    where auth.uid() is not null and c.campaign_type = 'money'
      and (
          c.status in ('active', 'completed', 'disbursed', 'reported')
          or c.owner_id = auth.uid()
          or itsbisa_private.is_admin()
      )
      and (p_campaign_id is null or c.id = p_campaign_id)
      and (not coalesce(p_owner_only, false) or c.owner_id = auth.uid())
      and (p_statuses is null or c.status = any (p_statuses))
      and (
          not (
              p_campaign_id is null
              and not coalesce(p_owner_only, false)
              and p_statuses is not null
              and p_statuses = array['active']::text[]
          )
          or (c.deadline > now() and c.collected_amount < c.target_amount)
      )
      and (p_category_id is null or c.category_id = p_category_id)
      and (
          not coalesce(p_urgent_only, false)
          or (
              c.status = 'active'
              and c.deadline > now()
              and c.collected_amount < c.target_amount
              and (c.is_urgent or c.deadline <= now() + interval '7 days')
          )
      )
      and (
          nullif(btrim(p_search), '') is null
          or strpos(lower(c.title), lower(btrim(p_search))) > 0
          or strpos(lower(cat.name), lower(btrim(p_search))) > 0
      )
    order by
        case when coalesce(p_owner_only, false) then 0 else (case when c.status = 'active' then 0 else 1 end) end,
        case when coalesce(p_owner_only, false) then c.created_at end desc,
        case when not coalesce(p_owner_only, false) then c.deadline end asc,
        c.id
    limit greatest(1, least(coalesce(p_limit, 20), 100))
    offset greatest(0, coalesce(p_offset, 0));
$$;

-- ---------------------------------------------------------------------------
-- 2. Penutupan kampanye otomatis + kedaluwarsa transaksi pending melewati batas waktu
-- ---------------------------------------------------------------------------
create or replace function itsbisa_private.close_due_campaigns_impl()
returns integer
language plpgsql security definer set search_path = ''
as $$
declare
    closed integer := 0;
    goods_closed integer := 0;
begin
    with done as (
        update public.campaigns set status = 'completed'
        where campaign_type = 'money' and status = 'active'
          and (deadline <= now() or collected_amount >= target_amount)
        returning id, owner_id, title
    ), notices as (
        insert into public.notifications (user_id, type, title, message, reference_id)
        select owner_id, 'campaign_completed', 'Kampanye selesai', title, id from done
    ) select count(*) into closed from done;

    -- Preserve the v2 goods deadline behavior.
    update public.campaigns set status = 'completed'
    where campaign_type = 'goods' and status = 'active' and deadline <= now();
    get diagnostics goods_closed = row_count;

    -- Kedaluwarsakan otomatis transaksi pending yang melewati expiry_time.
    -- Kunci dengan urutan c -> d -> p (skip locked) agar selaras dengan apply_payment_notification.
    with due_payments as (
        select p.id as payment_id, d.id as donation_id, d.donor_id, c.id as campaign_id, c.title as campaign_title
        from public.campaigns c
        join public.donations d on d.campaign_id = c.id
        join public.payment_transactions p on p.donation_id = d.id
        where p.status = 'pending'
          and p.expiry_time is not null
          and p.expiry_time <= now()
        for update of c, d, p skip locked
    ), expired_tx as (
        update public.payment_transactions p
        set status = 'expire',
            raw_payload = coalesce(p.raw_payload, '{}'::jsonb) || jsonb_build_object(
                'transaction_status', 'expire',
                'reason', 'auto_expired_by_schedule',
                'received_at', now()
            )
        from due_payments dp
        where p.id = dp.payment_id and p.status = 'pending'
        returning dp.donation_id, dp.donor_id, dp.campaign_id, dp.campaign_title
    ), expired_don as (
        update public.donations d
        set status = 'expired'
        from expired_tx et
        where d.id = et.donation_id and d.status = 'pending'
        returning et.donor_id, et.campaign_id, et.campaign_title
    )
    insert into public.notifications (user_id, type, title, message, reference_id)
    select ed.donor_id, 'payment_failed', 'Pembayaran kedaluwarsa',
           'Batas waktu pembayaran donasi untuk "' || ed.campaign_title || '" telah berakhir.',
           ed.campaign_id
    from expired_don ed;

    return closed + goods_closed;
end;
$$;

-- ---------------------------------------------------------------------------
-- 3. Pembatalan lokal untuk transaksi pending yang belum tercatat di Midtrans
--    Hanya dapat dipanggil oleh service_role (Edge Function).
-- ---------------------------------------------------------------------------
create or replace function public.cancel_pending_donation_local(
    p_order_id text,
    p_reason text default null
)
returns text
language plpgsql security definer set search_path = ''
as $$
declare
    pay public.payment_transactions%rowtype;
    don public.donations%rowtype;
    camp public.campaigns%rowtype;
begin
    if nullif(btrim(p_order_id), '') is null then
        return 'unknown_order';
    end if;

    select c.* into camp
    from public.campaigns c
    join public.donations d on d.campaign_id = c.id
    join public.payment_transactions p on p.donation_id = d.id
    where p.order_id = p_order_id
    for update of c;
    if not found then
        return 'unknown_order';
    end if;

    select d.* into don
    from public.donations d
    join public.payment_transactions p on p.donation_id = d.id
    where p.order_id = p_order_id
    for update of d;
    if not found then
        return 'unknown_order';
    end if;

    select * into pay
    from public.payment_transactions
    where order_id = p_order_id
    for update;
    if not found then
        return 'unknown_order';
    end if;

    if pay.status <> 'pending' or don.status <> 'pending' then
        return 'no_change';
    end if;

    update public.payment_transactions
    set status = 'cancel',
        raw_payload = jsonb_build_object(
            'order_id', p_order_id,
            'transaction_status', 'cancel',
            'reason', coalesce(nullif(btrim(p_reason), ''), 'cancelled_before_midtrans'),
            'received_at', now()
        )
    where id = pay.id;

    update public.donations
    set status = 'failed'
    where id = don.id and status = 'pending';

    insert into public.notifications (user_id, type, title, message, reference_id)
    values (
        don.donor_id,
        'payment_failed',
        'Pembayaran dibatalkan',
        'Transaksi donasi untuk "' || camp.title || '" telah dibatalkan.',
        camp.id
    );

    return 'cancel';
end;
$$;

-- ---------------------------------------------------------------------------
-- 4. Laporan penggunaan dana bertahap (multi-report)
-- ---------------------------------------------------------------------------
alter table public.fund_usage_reports
    drop constraint if exists fund_usage_reports_campaign_id_key;

create index if not exists fund_usage_reports_campaign_id_idx
    on public.fund_usage_reports (campaign_id, created_at desc);

create or replace function public.submit_fund_report(
    p_campaign_id uuid,
    p_description text,
    p_total_used numeric,
    p_evidence_paths text[]
)
returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
    camp public.campaigns%rowtype;
    disb public.disbursements%rowtype;
    v_already_reported numeric;
    new_report_id uuid;
    evidence_path text;
begin
    if not itsbisa_private.is_verified_user() then
        raise exception 'Akun ITS aktif dan terverifikasi diperlukan';
    end if;

    select * into camp from public.campaigns
    where id = p_campaign_id and owner_id = auth.uid() for update;
    if not found or camp.status not in ('disbursed', 'reported') or camp.campaign_type <> 'money' then
        raise exception 'Laporan hanya dapat dibuat setelah dana dicairkan';
    end if;

    if nullif(btrim(p_description), '') is null or p_total_used is null or p_total_used <= 0 then
        raise exception 'Isi keterangan dan total dana yang digunakan';
    end if;

    if p_evidence_paths is null or cardinality(p_evidence_paths) not between 1 and 6 then
        raise exception 'Tambahkan minimal satu bukti';
    end if;

    select * into disb from public.disbursements
    where campaign_id = camp.id and status = 'paid'
    for share;
    if not found then
        raise exception 'Dana belum dicairkan';
    end if;

    v_already_reported := coalesce(
        (select sum(r.total_used) from public.fund_usage_reports r where r.campaign_id = camp.id),
        0
    );
    if v_already_reported >= disb.amount then
        raise exception 'Seluruh dana pencairan sudah dilaporkan';
    end if;
    if p_total_used > (disb.amount - v_already_reported) then
        raise exception 'Total laporan melebihi sisa dana yang belum dilaporkan';
    end if;

    foreach evidence_path in array p_evidence_paths loop
        if evidence_path is null or not exists (
            select 1 from storage.objects
            where bucket_id = 'report-evidence' and name = evidence_path
              and (storage.foldername(name))[1] = auth.uid()::text
              and (storage.foldername(name))[2] = camp.id::text
        ) then
            raise exception 'Bukti laporan tidak valid';
        end if;
    end loop;

    insert into public.fund_usage_reports (campaign_id, description, total_used)
    values (camp.id, btrim(p_description), p_total_used)
    returning id into new_report_id;

    foreach evidence_path in array p_evidence_paths loop
        if nullif(btrim(evidence_path), '') is not null then
            insert into public.report_evidence (report_id, file_path)
            values (new_report_id, btrim(evidence_path))
            on conflict do nothing;
        end if;
    end loop;

    update public.campaigns set status = 'reported'
    where id = camp.id and status = 'disbursed';

    -- Beri tahu donatur bahwa laporan sudah terbit.
    insert into public.notifications (user_id, type, title, message, reference_id)
    select distinct d.donor_id, 'report_published', 'Laporan penggunaan dana',
           'Laporan kampanye "' || camp.title || '" sudah dipublikasikan.', camp.id
    from public.donations d
    where d.campaign_id = camp.id and d.status = 'paid';

    return new_report_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- 5. Ringkasan alokasi & pelaporan dana untuk donatur (tanpa data rekening)
-- ---------------------------------------------------------------------------
create or replace function public.get_campaign_fund_summary(p_campaign_id uuid)
returns table (
    campaign_id uuid,
    campaign_status text,
    collected_amount numeric,
    disbursed_amount numeric,
    disbursed_at timestamptz,
    total_reported numeric,
    remaining_unreported numeric,
    report_count bigint
)
language sql stable security definer set search_path = ''
as $$
    select
        c.id as campaign_id,
        c.status::text as campaign_status,
        c.collected_amount,
        coalesce(d.amount, 0::numeric) as disbursed_amount,
        d.processed_at as disbursed_at,
        coalesce(rep.total_reported, 0::numeric) as total_reported,
        greatest(0::numeric, coalesce(d.amount, 0::numeric) - coalesce(rep.total_reported, 0::numeric)) as remaining_unreported,
        coalesce(rep.report_count, 0::bigint) as report_count
    from public.campaigns c
    left join lateral (
        select disb.amount, disb.processed_at
        from public.disbursements disb
        where disb.campaign_id = c.id and disb.status = 'paid'
        order by disb.processed_at desc nulls last
        limit 1
    ) d on true
    left join lateral (
        select
            coalesce(sum(r.total_used), 0::numeric) as total_reported,
            count(r.id) as report_count
        from public.fund_usage_reports r
        where r.campaign_id = c.id
    ) rep on true
    where auth.uid() is not null
      and c.id = p_campaign_id
      and c.campaign_type = 'money'
      and (
          c.status in ('active', 'completed', 'disbursed', 'reported')
          or c.owner_id = auth.uid()
          or itsbisa_private.is_admin()
      );
$$;

-- ---------------------------------------------------------------------------
-- 6. Hak akses fungsi eksplisit
-- ---------------------------------------------------------------------------
revoke all on function
    public.get_money_campaigns(text, uuid, boolean, uuid, boolean, text[], integer, integer),
    itsbisa_private.close_due_campaigns_impl(),
    public.cancel_pending_donation_local(text, text),
    public.submit_fund_report(uuid, text, numeric, text[]),
    public.get_campaign_fund_summary(uuid)
from public, anon, authenticated;

grant execute on function
    public.get_money_campaigns(text, uuid, boolean, uuid, boolean, text[], integer, integer),
    public.submit_fund_report(uuid, text, numeric, text[]),
    public.get_campaign_fund_summary(uuid)
to authenticated;

grant execute on function
    public.cancel_pending_donation_local(text, text)
to service_role;

notify pgrst, 'reload schema';
commit;
